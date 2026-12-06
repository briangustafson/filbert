package com.example.filbert

import android.content.ContentValues
import android.content.Intent
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        // Opens this app's page in Android's settings, e.g. to allow storage
        // after a refusal (m2-design §5.5). See lib/core/platform/app_settings.dart.
        MethodChannel(messenger, "filbert/app_settings")
            .setMethodCallHandler { call, result ->
                if (call.method == "open") {
                    val intent = Intent(
                        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        Uri.fromParts("package", packageName, null),
                    ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    startActivity(intent)
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }

        // Saves an export into the camera's folder, so it shows in the photo
        // timeline like a photo the camera took (m2-design §5.5). See
        // lib/features/export/data/gallery_saver.dart.
        MethodChannel(messenger, "filbert/gallery")
            .setMethodCallHandler { call, result ->
                if (call.method != "saveToCamera") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val path = call.argument<String>("path")
                val name = call.argument<String>("name")
                if (path == null || name == null) {
                    result.error("failed", "path and name are required", null)
                    return@setMethodCallHandler
                }
                Thread {
                    val error: Pair<String, String?>? = try {
                        saveToCamera(File(path), name)
                        null
                    } catch (e: SecurityException) {
                        "permission" to e.message
                    } catch (e: IOException) {
                        val full = e.message?.let {
                            it.contains("ENOSPC") || it.contains("No space")
                        } == true
                        (if (full) "no_space" else "failed") to e.message
                    } catch (e: Exception) {
                        "failed" to e.message
                    }
                    runOnUiThread {
                        if (error == null) result.success(null)
                        else result.error(error.first, error.second, null)
                    }
                }.start()
            }
    }

    private fun saveToCamera(source: File, name: String) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val resolver = contentResolver
            val values = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, name)
                put(MediaStore.MediaColumns.MIME_TYPE, "image/jpeg")
                put(
                    MediaStore.MediaColumns.RELATIVE_PATH,
                    "${Environment.DIRECTORY_DCIM}/Camera",
                )
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }
            val collection =
                MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
            // A taken name gets a number added by MediaStore.
            val uri = resolver.insert(collection, values)
                ?: throw IOException("Could not create the photo")
            try {
                val out = resolver.openOutputStream(uri)
                    ?: throw IOException("Could not write the photo")
                out.use { o -> source.inputStream().use { it.copyTo(o) } }
                // Done: the photo appears, its date read from its EXIF.
                resolver.update(
                    uri,
                    ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) },
                    null,
                    null,
                )
            } catch (e: Exception) {
                resolver.delete(uri, null, null)
                throw e
            }
        } else {
            // Android 7–9: a file in DCIM/Camera (storage permission asked
            // for by the Dart side), then added to the media library.
            @Suppress("DEPRECATION")
            val dir = File(
                Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DCIM),
                "Camera",
            )
            if (!dir.isDirectory && !dir.mkdirs()) {
                throw IOException("Could not create $dir")
            }
            val stem = name.removeSuffix(".jpg")
            var target = File(dir, name)
            var n = 1
            while (target.exists()) target = File(dir, "$stem (${n++}).jpg")
            try {
                source.copyTo(target)
            } catch (e: Exception) {
                target.delete()
                throw e
            }
            MediaScannerConnection.scanFile(
                this,
                arrayOf(target.path),
                arrayOf("image/jpeg"),
                null,
            )
        }
    }
}
