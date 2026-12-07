package com.example.password_manager

import android.content.ClipData
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Context
import android.os.Build
import android.os.PersistableBundle
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.security.MessageDigest

/**
 * Native Android MethodChannel for writing sensitive clipboard items with
 * `EXTRA_IS_SENSITIVE` metadata and clearing only if the clipboard still
 * holds the matching item.
 */
class AndroidSecureClipboardChannel(
    private val activity: FlutterFragmentActivity,
) : MethodChannel.MethodCallHandler {

    private var channel: MethodChannel? = null

    fun register(messenger: BinaryMessenger) {
        unregister()
        channel = MethodChannel(messenger, CHANNEL_NAME).apply {
            setMethodCallHandler(this@AndroidSecureClipboardChannel)
        }
    }

    fun unregister() {
        channel?.setMethodCallHandler(null)
        channel = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "write" -> handleWrite(call, result)
            "clearIfMatches" -> handleClearIfMatches(call, result)
            else -> result.notImplemented()
        }
    }

    private fun handleWrite(call: MethodCall, result: MethodChannel.Result) {
        val text = call.argument<String>("text")
        if (text == null) {
            result.error("INVALID_ARGUMENTS", "Missing clipboard text", null)
            return
        }
        val sensitive = call.argument<Boolean>("sensitive") == true

        val clipboard = activity.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
        if (clipboard == null) {
            result.error("CLIPBOARD_UNAVAILABLE", "ClipboardManager unavailable", null)
            return
        }

        try {
            val label = if (sensitive) "NeoPass Secret" else "NeoPass"
            val clip = ClipData.newPlainText(label, text)
            var markedSensitive = false

            if (sensitive && Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                val extras = PersistableBundle().apply {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        putBoolean(ClipDescription.EXTRA_IS_SENSITIVE, true)
                    } else {
                        putBoolean(LEGACY_EXTRA_IS_SENSITIVE, true)
                    }
                }
                clip.description.extras = extras
                markedSensitive = true
            }

            clipboard.setPrimaryClip(clip)

            val token = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val ts = clipboard.primaryClipDescription?.timestamp ?: 0L
                if (ts > 0L) ts.toString() else null
            } else {
                null
            }

            result.success(
                mapOf(
                    "token" to token,
                    "markedSensitive" to markedSensitive,
                    "nativeAutoClear" to false,
                ),
            )
        } catch (e: Exception) {
            result.error("CLIPBOARD_ERROR", e.message ?: "Failed to write clipboard", null)
        }
    }

    private fun handleClearIfMatches(call: MethodCall, result: MethodChannel.Result) {
        val token = call.argument<String>("token")?.takeIf { it.isNotEmpty() }
        val expectedSha256 = call.argument<String>("expectedSha256")?.takeIf { it.isNotEmpty() }

        val clipboard = activity.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
        if (clipboard == null) {
            result.success(false)
            return
        }

        try {
            if (!clipboard.hasPrimaryClip()) {
                result.success(false)
                return
            }

            val matches = if (token != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val currentTs = clipboard.primaryClipDescription?.timestamp ?: 0L
                currentTs > 0L && currentTs.toString() == token
            } else if (expectedSha256 != null) {
                val currentText = clipboard.primaryClip
                    ?.takeIf { it.itemCount > 0 }
                    ?.getItemAt(0)
                    ?.coerceToText(activity)
                    ?.toString()
                currentText != null && sha256Hex(currentText) == expectedSha256
            } else {
                false
            }

            if (!matches) {
                result.success(false)
                return
            }

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                clipboard.clearPrimaryClip()
            } else {
                clipboard.setPrimaryClip(ClipData.newPlainText("", ""))
            }
            result.success(true)
        } catch (e: Exception) {
            result.error("CLIPBOARD_ERROR", e.message ?: "Failed to clear clipboard", null)
        }
    }

    private fun sha256Hex(text: String): String {
        val digest = MessageDigest.getInstance("SHA-256").digest(text.toByteArray(Charsets.UTF_8))
        return digest.joinToString(separator = "") { byte -> "%02x".format(byte) }
    }

    companion object {
        const val CHANNEL_NAME = "com.neopass/secure_clipboard"
        private const val LEGACY_EXTRA_IS_SENSITIVE = "android.content.extra.IS_SENSITIVE"
    }
}
