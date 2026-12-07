package com.example.password_manager

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Native Android MethodChannel for triggering system APK package installation
 * from verified cached packages inside `cacheDir/neopass_updates/`.
 */
class AndroidAppUpdaterChannel(
    private val activity: FlutterFragmentActivity,
) : MethodChannel.MethodCallHandler {

    private var channel: MethodChannel? = null

    fun register(messenger: BinaryMessenger) {
        unregister()
        channel = MethodChannel(messenger, CHANNEL_NAME).apply {
            setMethodCallHandler(this@AndroidAppUpdaterChannel)
        }
    }

    fun unregister() {
        channel?.setMethodCallHandler(null)
        channel = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "canRequestPackageInstalls" -> result.success(canInstallPackages())
            "openUnknownSourcesSettings" -> {
                openUnknownSourcesSettings()
                result.success(null)
            }
            "installApk" -> handleInstallApk(call, result)
            else -> result.notImplemented()
        }
    }

    private fun canInstallPackages(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            activity.packageManager.canRequestPackageInstalls()
        } else {
            true
        }
    }

    private fun openUnknownSourcesSettings() {
        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:${activity.packageName}"),
            )
        } else {
            Intent(Settings.ACTION_SECURITY_SETTINGS)
        }.apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        try {
            activity.startActivity(intent)
        } catch (_: Exception) {
            val fallback = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                data = Uri.parse("package:${activity.packageName}")
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            activity.startActivity(fallback)
        }
    }

    private fun handleInstallApk(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("path")?.trim()
        if (path.isNullOrEmpty()) {
            result.error("INVALID_ARGUMENTS", "Missing APK file path", null)
            return
        }

        if (!canInstallPackages()) {
            openUnknownSourcesSettings()
            result.error("PERMISSION_REQUIRED", "Install unknown apps permission required", null)
            return
        }

        try {
            val updatesDir = File(activity.cacheDir, UPDATES_DIR_NAME).canonicalFile
            val apkFile = File(path).canonicalFile
            val updatesPrefix = "${updatesDir.path}${File.separator}"
            if (!apkFile.path.startsWith(updatesPrefix) || !apkFile.isFile) {
                result.error("INVALID_APK_PATH", "APK file is missing or outside update cache", null)
                return
            }

            val authority = "${activity.packageName}$FILE_PROVIDER_SUFFIX"
            val contentUri = FileProvider.getUriForFile(activity, authority, apkFile)
            val installIntent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(contentUri, APK_MIME_TYPE)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            activity.startActivity(installIntent)
            result.success(null)
        } catch (e: Exception) {
            result.error("INSTALL_FAILED", e.message ?: "Failed to launch APK installer", null)
        }
    }

    companion object {
        const val CHANNEL_NAME = "com.neopass/android_app_updater"
        private const val UPDATES_DIR_NAME = "neopass_updates"
        private const val FILE_PROVIDER_SUFFIX = ".neopass.update_provider"
        private const val APK_MIME_TYPE = "application/vnd.android.package-archive"
    }
}
