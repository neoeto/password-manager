package com.example.password_manager

import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterFragmentActivity() {
    private var biometricKeyStoreChannel: AndroidBiometricKeyStoreChannel? = null
    private var appUpdaterChannel: AndroidAppUpdaterChannel? = null
    private var secureClipboardChannel: AndroidSecureClipboardChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        biometricKeyStoreChannel = AndroidBiometricKeyStoreChannel(this).apply {
            register(flutterEngine.dartExecutor.binaryMessenger)
        }
        appUpdaterChannel = AndroidAppUpdaterChannel(this).apply {
            register(flutterEngine.dartExecutor.binaryMessenger)
        }
        secureClipboardChannel = AndroidSecureClipboardChannel(this).apply {
            register(flutterEngine.dartExecutor.binaryMessenger)
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        biometricKeyStoreChannel?.unregister()
        biometricKeyStoreChannel = null
        appUpdaterChannel?.unregister()
        appUpdaterChannel = null
        secureClipboardChannel?.unregister()
        secureClipboardChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
