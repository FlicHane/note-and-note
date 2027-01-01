package com.example.flics_thing

import android.content.Context
import android.content.ClipData
import android.content.Intent
import android.net.ConnectivityManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "note_and_note/update",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "installApk" -> {
                    val path = call.argument<String>("path")
                    if (path.isNullOrBlank()) {
                        result.error("INVALID_PATH", "APK path is missing", null)
                        return@setMethodCallHandler
                    }
                    installApk(File(path), result)
                }

                "httpProxy" -> result.success(readHttpProxy())
                else -> result.notImplemented()
            }
        }
    }

    private fun readHttpProxy(): Map<String, Any>? {
        val proxy = runCatching {
            val connectivityManager =
                getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
            connectivityManager?.defaultProxy
        }.getOrNull()
        val proxyHost = proxy?.host
        val proxyPort = proxy?.port ?: -1
        if (!proxyHost.isNullOrBlank() && proxyPort > 0) {
            return mapOf("host" to proxyHost, "port" to proxyPort)
        }

        val raw = runCatching {
            Settings.Global.getString(
                contentResolver,
                Settings.Global.HTTP_PROXY,
            )
        }.getOrNull()
        if (!raw.isNullOrBlank() && raw != "null") {
            val separator = raw.lastIndexOf(':')
            val host = if (separator > 0) raw.substring(0, separator) else raw
            val port = if (separator > 0) {
                raw.substring(separator + 1).toIntOrNull()
            } else {
                null
            }
            if (host.isNotBlank() && port != null && port > 0) {
                return mapOf("host" to host, "port" to port)
            }
        }
        return null
    }

    private fun installApk(file: File, result: MethodChannel.Result) {
        if (!file.exists() || !file.isFile) {
            result.error("MISSING_APK", "Downloaded APK does not exist", null)
            return
        }
        if (
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            !packageManager.canRequestPackageInstalls()
        ) {
            try {
                startActivity(
                    Intent(
                        Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                        Uri.parse("package:$packageName"),
                    ),
                )
                result.success("permission_required")
            } catch (error: Exception) {
                result.error("PERMISSION_SETTINGS", error.message, null)
            }
            return
        }
        try {
            val uri = FileProvider.getUriForFile(
                this,
                "$packageName.update_file_provider",
                file,
            )
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, "application/vnd.android.package-archive")
                clipData = ClipData.newRawUri("", uri)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            result.success("installer_opened")
        } catch (error: Exception) {
            result.error("INSTALLER_FAILED", error.message, null)
        }
    }
}
