package com.example.mobileapp.mobileapp

import android.content.res.AssetManager
import android.util.Log
import io.flutter.FlutterInjector
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.tensorflow.lite.DataType
import org.tensorflow.lite.Interpreter
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.Executors

internal class LiteRtTongueRuntime(private val assets: AssetManager, messenger: BinaryMessenger) {
    private val executor = Executors.newSingleThreadExecutor()
    private val channel = MethodChannel(messenger, "com.example.mobileapp/litert_runtime")
    private val quality = lazy {
        loadSingle("iqa", intArrayOf(1, 224, 224, 3), intArrayOf(1, 8))
    }
    private val encoder = lazy {
        loadSingle("encoder", intArrayOf(1, 1024, 1024, 3), intArrayOf(1, 256, 64, 64))
    }
    private val tongue = lazy {
        loadSingle("tongue", intArrayOf(1, 64, 64, 256), intArrayOf(1, 1, 256, 256))
    }
    private val decoder = lazy { load("decoder") }

    init {
        channel.setMethodCallHandler { call, result ->
            val run: (() -> Any) = when (call.method) {
                "assessQuality" -> { { assess(call) } }
                "detectTongue" -> { { detect(call) } }
                "segmentCoating" -> { { segmentCoating(call) } }
                else -> {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
            }
            executor.execute {
                try {
                    result.success(run())
                } catch (error: Exception) {
                    Log.e("BreathCareLiteRT", "${call.method} failed", error)
                    result.error("TONGUE_INFERENCE_FAILED", error.message, null)
                } catch (error: LinkageError) {
                    Log.e("BreathCareLiteRT", "LiteRT unavailable", error)
                    result.error("TONGUE_RUNTIME_UNAVAILABLE", error.message, null)
                }
            }
        }
    }

    private fun assess(call: MethodCall): FloatArray {
        val input = readImage(call, 224)
        val output = floatBuffer(8)
        quality.value.run(input, output)
        return FloatArray(8).also { output.apply { rewind() }.asFloatBuffer().get(it) }
    }

    private fun detect(call: MethodCall): FloatArray {
        val output = floatBuffer(256 * 256)
        tongue.value.run(encode(readImage(call, 1024)), output)
        return FloatArray(256 * 256).also { output.apply { rewind() }.asFloatBuffer().get(it) }
    }

    private fun encode(image: ByteBuffer): ByteBuffer {
        val spatialSize = 64 * 64
        val channels = 256
        val nchw = floatBuffer(spatialSize * channels)
        encoder.value.run(image, nchw)

        val nchwFloats = nchw.apply { rewind() }.asFloatBuffer()
        val nhwc = floatBuffer(spatialSize * channels)
        val nhwcFloats = nhwc.asFloatBuffer()
        for (pixel in 0 until spatialSize) {
            for (channel in 0 until channels) {
                nhwcFloats.put(nchwFloats.get(channel * spatialSize + pixel))
            }
        }
        return nhwc
    }

    private fun segmentCoating(call: MethodCall): Map<String, Any> {
        val width = call.argument<Int>("width") ?: error("Missing crop width")
        val height = call.argument<Int>("height") ?: error("Missing crop height")
        val coords = call.argument<FloatArray>("coords") ?: error("Missing point coordinates")
        val labels = call.argument<FloatArray>("labels") ?: error("Missing point labels")
        require(width in 1..1024 && height in 1..1024)
        require(labels.size in 3..32 && coords.size == labels.size * 2)

        val model = decoder.value
        val coordsIndex = model.getInputIndex("coords")
        val labelsIndex = model.getInputIndex("labels")
        model.resizeInput(coordsIndex, intArrayOf(1, 2, labels.size), true)
        model.resizeInput(labelsIndex, intArrayOf(1, labels.size), true)

        val input = arrayOfNulls<Any>(model.inputTensorCount)
        input[model.getInputIndex("embedding")] = encode(readImage(call, 1024))
        input[coordsIndex] = asBuffer(coords)
        input[labelsIndex] = asBuffer(labels)
        input[model.getInputIndex("mask_input")] = floatBuffer(256 * 256)
        input[model.getInputIndex("has_mask")] = floatBuffer(1)
        input[model.getInputIndex("orig_size")] = asBuffer(floatArrayOf(height.toFloat(), width.toFloat()))

        val pixelCount = width * height
        val logitsIndex = model.getOutputIndex("logits")
        val scoresIndex = model.getOutputIndex("scores")
        model.runForMultipleInputsOutputs(input, emptyMap())
        // The live buffer tracks orig_size even when LiteRT caches the Java tensor shape.
        val logitValues = model.getOutputTensor(logitsIndex).asReadOnlyBuffer().asFloatBuffer()
        val scoreValues = model.getOutputTensor(scoresIndex).asReadOnlyBuffer().asFloatBuffer()
        check(logitValues.remaining() == pixelCount * 4 && scoreValues.remaining() == 4) {
            "Unexpected MobileSAM outputs for a ${width}×${height} crop"
        }
        val masks = ByteArray(pixelCount * 3)
        for (pixel in 0 until pixelCount) {
            for (candidate in 0 until 3) {
                if (logitValues.get(pixel * 4 + candidate + 1) > 0f) {
                    masks[candidate * pixelCount + pixel] = 1
                }
            }
        }
        return mapOf("masks" to masks, "scores" to FloatArray(3) { scoreValues.get(it + 1) })
    }

    fun close() {
        channel.setMethodCallHandler(null)
        executor.execute {
            if (decoder.isInitialized()) decoder.value.close()
            if (tongue.isInitialized()) tongue.value.close()
            if (encoder.isInitialized()) encoder.value.close()
            if (quality.isInitialized()) quality.value.close()
        }
        executor.shutdown()
    }

    private fun loadSingle(model: String, inputShape: IntArray, outputShape: IntArray): Interpreter {
        val interpreter = load(model)
        try {
            val input = interpreter.getInputTensor(0)
            val output = interpreter.getOutputTensor(0)
            check(input.dataType() == DataType.FLOAT32 && input.shape().contentEquals(inputShape))
            check(output.dataType() == DataType.FLOAT32 && output.shape().contentEquals(outputShape))
            return interpreter
        } catch (error: Exception) {
            interpreter.close()
            throw error
        }
    }

    private fun load(model: String): Interpreter {
        val asset = "assets/models/litert/models/$model.tflite"
        val key = FlutterInjector.instance().flutterLoader().getLookupKeyForAsset(asset)
        val bytes = assets.open(key).use { it.readBytes() }
        val buffer = ByteBuffer.allocateDirect(bytes.size).order(ByteOrder.nativeOrder())
        buffer.put(bytes).rewind()
        return Interpreter(buffer, Interpreter.Options().setNumThreads(2))
    }

    private fun readImage(call: MethodCall, size: Int): ByteBuffer {
        val values = call.argument<FloatArray>("values") ?: error("Missing input image")
        require(values.size == size * size * 3)
        return asBuffer(values)
    }

    private fun asBuffer(values: FloatArray): ByteBuffer =
        floatBuffer(values.size).also { it.asFloatBuffer().put(values) }

    private fun floatBuffer(size: Int): ByteBuffer =
        ByteBuffer.allocateDirect(size * Float.SIZE_BYTES).order(ByteOrder.nativeOrder())
}
