package dev.ranjit.tada

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * The updater's way into Android (lib/update/): Tada's version, the one-time "Install
 * unknown apps" permission, and handing a downloaded APK to the system installer. Android
 * installs it only over a Tada signed with the same key and with a lower versionCode.
 */
object UpdateInstaller {
    private const val CHANNEL = "dev.ranjit.tada/update"

    fun register(engine: FlutterEngine, activity: Activity) {
        MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "version" -> result.success(version(activity))
                    "canInstall" -> result.success(canInstall(activity))
                    "openInstallSettings" -> result.success(openInstallSettings(activity))
                    "install" -> {
                        val path = call.argument<String>("path")
                        if (path == null) {
                            result.error("args", "no path", null)
                        } else {
                            result.success(install(activity, path))
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun version(activity: Activity): Map<String, Any?> {
        val info = activity.packageManager.getPackageInfo(activity.packageName, 0)
        val build = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            info.longVersionCode
        } else {
            @Suppress("DEPRECATION")
            info.versionCode.toLong()
        }
        return mapOf("name" to info.versionName, "build" to build)
    }

    // Android 8+ asks once per app ("Allow from this source"); Android 7 has the one global
    // "Unknown sources" switch, which is on, or Tada wouldn't be installed.
    private fun canInstall(activity: Activity): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
            activity.packageManager.canRequestPackageInstalls()

    private fun openInstallSettings(activity: Activity): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        val intent = Intent(
            Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
            Uri.parse("package:${activity.packageName}"),
        )
        return start(activity, intent)
    }

    private fun install(activity: Activity, path: String): Boolean {
        val file = File(path)
        if (!file.isFile) return false
        val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.updates", file)
        val intent = Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, "application/vnd.android.package-archive")
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        return start(activity, intent)
    }

    private fun start(activity: Activity, intent: Intent): Boolean = try {
        activity.startActivity(intent)
        true
    } catch (e: ActivityNotFoundException) {
        false
    }
}
