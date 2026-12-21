package com.example.mobileapp.mobileapp

import android.app.Activity
import android.content.ClipData
import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.concurrent.thread

internal class TongueImageSaver(private val activity: Activity) {
    private companion object {
        const val CREATE_PNG = 4781
    }

    private data class Export(val bytes: ByteArray, val result: MethodChannel.Result)
    private var pending: Export? = null
    private var channel: MethodChannel? = null

    fun register(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, "com.example.mobileapp/tongue_export").apply {
            setMethodCallHandler { call, result ->
                val bytes = call.arguments as? ByteArray
                when {
                    call.method != "savePng" && call.method != "sharePng" -> result.notImplemented()
                    bytes == null || bytes.isEmpty() -> result.error("invalid", "Missing PNG", null)
                    pending != null -> result.error("busy", "Picker already open", null)
                    call.method == "sharePng" -> share(Export(bytes, result))
                    else -> save(Export(bytes, result))
                }
            }
        }
    }

    private fun share(export: Export) {
        thread(name = "BreathCareShareImage") {
            val stream = runCatching {
                val folder = File(activity.cacheDir, "analysis-share")
                check(folder.isDirectory || folder.mkdirs())
                val expires = System.currentTimeMillis() - 24L * 60 * 60 * 1000
                folder.listFiles()?.filter { it.lastModified() < expires }?.forEach { it.delete() }
                val file = File.createTempFile("BreathCare_", ".png", folder)
                file.writeBytes(export.bytes)
                FileProvider.getUriForFile(activity, "${activity.packageName}.analysis_images", file)
            }
            activity.runOnUiThread {
                if (channel == null) return@runOnUiThread
                try {
                    val uri = stream.getOrThrow()
                    val send = Intent(Intent.ACTION_SEND).apply {
                        type = "image/png"
                        putExtra(Intent.EXTRA_STREAM, uri)
                        clipData = ClipData.newUri(activity.contentResolver, "BreathCare", uri)
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }
                    val title = when (CareReminderNotifications.language(activity)) {
                        "en" -> "Share image"
                        "zh" -> "分享图片"
                        "ja" -> "画像を共有"
                        "ko" -> "이미지 공유"
                        else -> "Chia sẻ ảnh"
                    }
                    activity.startActivity(Intent.createChooser(send, title))
                    export.result.success("presented")
                } catch (error: Exception) {
                    export.result.error("share", "Cannot open image chooser", null)
                }
            }
        }
    }

    private fun save(export: Export) {
        val name = "BreathCare_${System.currentTimeMillis()}.png"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            writeAsync(export) {
                val resolver = activity.contentResolver
                val values = ContentValues().apply {
                    put(MediaStore.Images.Media.DISPLAY_NAME, name)
                    put(MediaStore.Images.Media.MIME_TYPE, "image/png")
                    put(MediaStore.Images.Media.RELATIVE_PATH, "${Environment.DIRECTORY_PICTURES}/BreathCare")
                    put(MediaStore.Images.Media.IS_PENDING, 1)
                }
                val collection = MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
                val uri = checkNotNull(resolver.insert(collection, values))
                try {
                    write(uri, export.bytes)
                    values.clear()
                    values.put(MediaStore.Images.Media.IS_PENDING, 0)
                    check(resolver.update(uri, values, null, null) == 1)
                } catch (error: Exception) {
                    runCatching { resolver.delete(uri, null, null) }
                    throw error
                }
                "gallery"
            }
        } else {
            // Use the system picker on Android 7–9 without broad storage access.
            val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "image/png"
                putExtra(Intent.EXTRA_TITLE, name)
            }
            pending = export
            try {
                activity.startActivityForResult(intent, CREATE_PNG)
            } catch (error: Exception) {
                pending = null
                export.result.error("picker", "Cannot open file picker", null)
            }
        }
    }

    fun handleResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != CREATE_PNG) return false
        val export = pending ?: return false
        pending = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            export.result.success("cancelled")
        } else {
            writeAsync(export) {
                write(uri, export.bytes)
                "file"
            }
        }
        return true
    }

    private fun write(uri: Uri, bytes: ByteArray) {
        checkNotNull(activity.contentResolver.openOutputStream(uri)).use { it.write(bytes) }
    }

    private fun writeAsync(export: Export, save: () -> String) {
        thread(name = "BreathCareImageExport") {
            val outcome = runCatching { save() }
            activity.runOnUiThread {
                if (channel != null) {
                    outcome.fold(
                        onSuccess = { export.result.success(it) },
                        onFailure = { export.result.error("save", "Could not save image", null) },
                    )
                }
            }
        }
    }

    fun close() {
        channel?.setMethodCallHandler(null)
        channel = null
        pending = null
    }
}
