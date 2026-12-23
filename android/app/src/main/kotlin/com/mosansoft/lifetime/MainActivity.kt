package com.mosansoft.lifetime

import android.media.MediaScannerConnection
import android.os.Environment
import android.os.StatFs
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.embedding.android.FlutterActivity
import java.io.File

class MainActivity : FlutterActivity() {
  private val mediaChannelName = "lifetime/media_scanner"
  private val storageChannelName = "lifetime/storage"

  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)

    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, mediaChannelName)
      .setMethodCallHandler { call, result ->
        when (call.method) {
          "getMediaRoot" -> {
            try {
              val base = Environment.getExternalStorageDirectory().absolutePath
              val root = "$base/Android/media/${applicationContext.packageName}/LifeTime/Media"
              result.success(root)
            } catch (e: Exception) {
              result.error("getMediaRoot_failed", e.message, null)
            }
          }
          "scanFile" -> {
            val path = call.argument<String>("path")
            if (path == null || path.isBlank()) {
              result.error("invalid_args", "path is required", null)
              return@setMethodCallHandler
            }
            try {
              MediaScannerConnection.scanFile(
                applicationContext,
                arrayOf(path),
                null,
                null
              )
              result.success(null)
            } catch (e: Exception) {
              result.error("scanFile_failed", e.message, null)
            }
          }
          else -> result.notImplemented()
        }
      }

    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, storageChannelName)
      .setMethodCallHandler { call, result ->
        when (call.method) {
          "availableBytes" -> {
            val path = call.argument<String>("path")
            if (path.isNullOrBlank()) {
              result.error("invalid_args", "path is required", null)
              return@setMethodCallHandler
            }
            try {
              var target = File(path)
              while (!target.exists()) {
                val parent = target.parentFile ?: break
                target = parent
              }
              if (!target.exists()) {
                target = filesDir
              }
              val stat = StatFs(target.absolutePath)
              result.success(stat.availableBytes)
            } catch (e: Exception) {
              result.error("availableBytes_failed", e.message, null)
            }
          }
          else -> result.notImplemented()
        }
      }
  }
}
