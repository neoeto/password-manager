package com.example.password_manager

import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterFragmentActivity() {
    private var biometricKeyStoreChannel: AndroidBiometricKeyStoreChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        biometricKeyStoreChannel = AndroidBiometricKeyStoreChannel(this).apply {
            register(flutterEngine.dartExecutor.binaryMessenger)
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        biometricKeyStoreChannel?.unregister()
        biometricKeyStoreChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
