package com.example.mobileapp.mobileapp

import ai.onnxruntime.OnnxJavaType
import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import android.content.Intent
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.util.Log
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    companion object {
        private const val TAG = "BreathCareOnnx"
        private const val ONNX_CHANNEL = "com.example.mobileapp/onnx_runtime"
    }

    private val imageSaver = TongueImageSaver(this)
    private val sessions = mutableMapOf<String, Pair<OrtSession, String>>()
    private val onnxExecutor = Executors.newSingleThreadExecutor()
    private var onnxChannel: MethodChannel? = null
    private var tongueRuntime: LiteRtTongueRuntime? = null
    private var reminderChannel: MethodChannel? = null
    private var cameraChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        imageSaver.register(flutterEngine.dartExecutor.binaryMessenger)
        cameraChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.example.mobileapp/camera").also { channel ->
            channel.setMethodCallHandler { call, result ->
                if (call.method != "hasFlash") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val cameraId = call.argument<String>("cameraId")
                val manager = getSystemService(CameraManager::class.java)
                val hasFlash = try {
                    cameraId != null && manager.getCameraCharacteristics(cameraId)
                        .get(CameraCharacteristics.FLASH_INFO_AVAILABLE) == true
                } catch (_: Exception) {
                    false
                }
                result.success(hasFlash)
            }
        }
        CareReminderNotifications.reschedule(this)
        reminderChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.example.mobileapp/care_notifications").also { channel ->
            CareReminderNotifications.onDelivered = { channel.invokeMethod("received", null) }
            channel.setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "setLanguage" -> {
                            CareReminderNotifications.setLanguage(this, call.argument<String>("language"))
                            result.success(null)
                        }
                        "selectAccount" -> {
                            CareReminderNotifications.selectAccount(
                                this, call.argument<String>("accountId"),
                                call.argument<Boolean>("usesLegacyData") ?: false,
                            )
                            result.success(null)
                        }
                        "sync" -> {
                            CareReminderNotifications.sync(
                                this, call.argument<String>("accountId"),
                                call.argument<List<Map<String, Any?>>>("reminders") ?: emptyList(),
                            )
                            result.success(null)
                        }
                        "state" -> result.success(CareReminderNotifications.state(this))
                        "consumeOpen" -> {
                            val open = intent.getBooleanExtra("care_reminder_open", false) &&
                                CareReminderNotifications.isActiveAccount(
                                    this, intent.getStringExtra("care_reminder_account"),
                                )
                            intent.removeExtra("care_reminder_open")
                            intent.removeExtra("care_reminder_account")
                            result.success(open)
                        }
                        "markRead" -> { CareReminderNotifications.markRead(this); result.success(null) }
                        "setPreferences" -> result.success(
                            CareReminderNotifications.setPreferences(
                                this,
                                call.argument<String>("accountId"),
                                requireNotNull(call.argument<Boolean>("showNotifications")),
                                requireNotNull(call.argument<Boolean>("vibrate")),
                                requireNotNull(call.argument<List<String>>("categories"))
                            )
                        )
                        "requestPermission" -> {
                            val permissionPrefs = getSharedPreferences("care_reminder_notifications", MODE_PRIVATE)
                            val asked = permissionPrefs.getBoolean("asked_permission", false)
                            if (android.os.Build.VERSION.SDK_INT >= 33 && checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) != android.content.pm.PackageManager.PERMISSION_GRANTED && (!asked || shouldShowRequestPermissionRationale(android.Manifest.permission.POST_NOTIFICATIONS))) {
                                permissionPrefs.edit().putBoolean("asked_permission", true).apply()
                                requestPermissions(arrayOf(android.Manifest.permission.POST_NOTIFICATIONS), 900)
                            } else {
                                startActivity(android.content.Intent(android.provider.Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                                    .putExtra(android.provider.Settings.EXTRA_APP_PACKAGE, packageName))
                            }
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (error: Exception) {
                    result.error("REMINDER_ERROR", error.message, null)
                }
            }
        }
        tongueRuntime = LiteRtTongueRuntime(assets, flutterEngine.dartExecutor.binaryMessenger)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, ONNX_CHANNEL)
        onnxChannel = channel
        channel.setMethodCallHandler { call, result ->
            onnxExecutor.execute {
                try {
                    when (call.method) {
                        "ping" -> result.success(true)

                        "loadSession" -> {
                            try {
                                val assetPath = call.argument<String>("assetPath")
                                    ?: throw IllegalArgumentException("Missing assetPath")
                                val flutterLoader = FlutterInjector.instance().flutterLoader()

                                val modelBytes = try {
                                    val lookupKey = flutterLoader.getLookupKeyForAsset(assetPath)
                                    assets.open(lookupKey).use { it.readBytes() }
                                } catch (e1: Exception) {
                                    try {
                                        assets.open(assetPath).use { it.readBytes() }
                                    } catch (e2: Exception) {
                                        val clean = assetPath.removePrefix("assets/")
                                        val fallbackKey = flutterLoader.getLookupKeyForAsset(clean)
                                        assets.open(fallbackKey).use { it.readBytes() }
                                    }
                                }

                                val env = OrtEnvironment.getEnvironment()
                                val session = OrtSession.SessionOptions().use { opts ->
                                    opts.setIntraOpNumThreads(2)
                                    opts.setInterOpNumThreads(1)
                                    env.createSession(modelBytes, opts)
                                }
                                val inputName = session.inputNames.first()
                                val key = "ort_${System.nanoTime()}"
                                sessions[key] = session to inputName
                                Log.d(TAG, "Loaded session for $assetPath, input: $inputName")
                                result.success(key)
                            } catch (e: Exception) {
                                Log.e(TAG, "loadSession failed", e)
                                result.error("ONNX_LOAD_ERROR", e.message, null)
                            }
                        }

                        "runSession" -> {
                            try {
                                val sessionKey = call.argument<String>("sessionKey")
                                    ?: throw IllegalArgumentException("Missing sessionKey")
                                val valuesRaw = call.argument<Any>("values")
                                    ?: throw IllegalArgumentException("Missing values")
                                val shapeRaw = call.argument<Any>("shape")
                                    ?: throw IllegalArgumentException("Missing shape")

                                val (session, inputName) = sessions[sessionKey]
                                    ?: throw IllegalStateException("Session not found: $sessionKey")

                                val fb: FloatBuffer = when (valuesRaw) {
                                    is FloatArray -> FloatBuffer.wrap(valuesRaw)
                                    is DoubleArray -> {
                                        val buf = FloatBuffer.allocate(valuesRaw.size)
                                        for (v in valuesRaw) buf.put(v.toFloat())
                                        buf.flip()
                                        buf
                                    }
                                    is List<*> -> {
                                        val buf = FloatBuffer.allocate(valuesRaw.size)
                                        for (item in valuesRaw) {
                                            when (item) {
                                                is Number -> buf.put(item.toFloat())
                                                else -> throw IllegalArgumentException("Non-number in values: $item")
                                            }
                                        }
                                        buf.flip()
                                        buf
                                    }
                                    is ByteArray -> {
                                        ByteBuffer.wrap(valuesRaw).order(ByteOrder.nativeOrder()).asFloatBuffer()
                                    }
                                    else -> throw IllegalArgumentException("Unsupported values format: ${valuesRaw.javaClass}")
                                }

                                val shapeLong: LongArray = when (shapeRaw) {
                                    is IntArray -> LongArray(shapeRaw.size) { shapeRaw[it].toLong() }
                                    is LongArray -> shapeRaw
                                    is List<*> -> LongArray(shapeRaw.size) { (shapeRaw[it] as Number).toLong() }
                                    else -> throw IllegalArgumentException("Unsupported shape format: ${shapeRaw.javaClass}")
                                }

                                val env = OrtEnvironment.getEnvironment()

                                OnnxTensor.createTensor(env, fb, shapeLong).use { inputTensor ->
                                    session.run(mapOf(inputName to inputTensor)).use readOutputs@{ outputs ->
                                        // Preserve both TonguExpert outputs in the single-photo Flutter tensor.
                                        if (session.outputNames == setOf("coverage_percent", "color_probabilities")) {
                                            fun readHead(name: String, shape: LongArray): FloatArray {
                                                val tensor = outputs.first { it.key == name }.value as OnnxTensor
                                                require(tensor.info.type == OnnxJavaType.FLOAT &&
                                                    tensor.info.shape.contentEquals(shape)) { "Invalid output: $name" }
                                                val buffer = tensor.floatBuffer
                                                return FloatArray(buffer.remaining()).also { buffer.get(it) }
                                            }
                                            val area = readHead("coverage_percent", longArrayOf(1))
                                            val colors = readHead("color_probabilities", longArrayOf(1, 3))
                                            result.success(mapOf("values" to area + colors, "shape" to intArrayOf(1, 4)))
                                            return@readOutputs
                                        }
                                        val outEntry = outputs.iterator().next()
                                        val outValue = outEntry.value
                                        val outTensor = outValue as? OnnxTensor
                                            ?: throw IllegalStateException("Expected OnnxTensor but got ${outValue?.javaClass}")

                                        require(outTensor.info.type == OnnxJavaType.FLOAT) {
                                            "Expected float tensor, got ${outTensor.info.type}"
                                        }

                                        val buf = outTensor.floatBuffer
                                        val copy = FloatArray(buf.remaining())
                                        buf.get(copy)
                                        val outShape = outTensor.info.shape.map { it.toInt() }.toIntArray()

                                        result.success(
                                            mapOf(
                                                "values" to copy,
                                                "shape" to outShape
                                            )
                                        )
                                    }
                                }
                            } catch (e: Exception) {
                                Log.e(TAG, "runSession failed", e)
                                result.error("ONNX_RUN_ERROR", e.message, null)
                            }
                        }

                        "closeSession" -> {
                            val sessionKey = call.argument<String>("sessionKey")
                            if (sessionKey != null) {
                                sessions.remove(sessionKey)?.first?.close()
                            }
                            result.success(null)
                        }

                        else -> result.notImplemented()
                    }
                } catch (error: LinkageError) {
                    Log.e(TAG, "ONNX Runtime unavailable", error)
                    result.error("ONNX_RUNTIME_UNAVAILABLE", error.message, null)
                }
            }
        }
    }

    override fun onNewIntent(intent: android.content.Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        reminderChannel?.invokeMethod("received", null)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (!imageSaver.handleResult(requestCode, resultCode, data)) {
            super.onActivityResult(requestCode, resultCode, data)
        }
    }

    override fun onDestroy() {
        imageSaver.close()
        reminderChannel?.setMethodCallHandler(null)
        cameraChannel?.setMethodCallHandler(null)
        cameraChannel = null
        CareReminderNotifications.onDelivered = null
        tongueRuntime?.close()
        onnxChannel?.setMethodCallHandler(null)
        onnxExecutor.execute {
            for ((session, _) in sessions.values) {
                runCatching { session.close() }
            }
            sessions.clear()
        }
        onnxExecutor.shutdown()
        super.onDestroy()
    }
}
