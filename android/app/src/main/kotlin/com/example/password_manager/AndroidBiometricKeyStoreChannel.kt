package com.example.password_manager

import android.content.Context
import android.content.SharedPreferences
import android.os.Build
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyPermanentlyInvalidatedException
import android.security.keystore.KeyProperties
import android.util.Base64
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.security.InvalidAlgorithmParameterException
import java.security.InvalidKeyException
import java.security.KeyStore
import java.security.UnrecoverableKeyException
import java.util.concurrent.atomic.AtomicBoolean
import javax.crypto.AEADBadTagException
import javax.crypto.BadPaddingException
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Native Android MethodChannel backed by Android KeyStore + BiometricPrompt CryptoObject.
 *
 * Each biometric-protected write or read binds a single-use AES-256-GCM Cipher directly
 * to BiometricPrompt, performing biometric authentication and hardware key access in one
 * prompt without caching plaintext ciphers in memory.
 */
class AndroidBiometricKeyStoreChannel(
    private val activity: FlutterFragmentActivity,
) : MethodChannel.MethodCallHandler {

    private var channel: MethodChannel? = null
    private var authInProgress: Boolean = false

    fun register(messenger: BinaryMessenger) {
        unregister()
        channel = MethodChannel(messenger, CHANNEL_NAME).apply {
            setMethodCallHandler(this@AndroidBiometricKeyStoreChannel)
        }
    }

    fun unregister() {
        channel?.setMethodCallHandler(null)
        channel = null
        authInProgress = false
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "write" -> handleWrite(call, result)
            "read" -> handleRead(call, result)
            "delete" -> handleDelete(call, result)
            else -> result.notImplemented()
        }
    }

    private fun handleWrite(call: MethodCall, result: MethodChannel.Result) {
        val key = call.argument<String>("key")
        val value = call.argument<String>("value")
        if (key.isNullOrBlank() || value == null) {
            result.error("INVALID_ARGUMENTS", "Missing key or value", null)
            return
        }

        if (authInProgress) {
            result.error("BIOMETRIC_IN_PROGRESS", "Biometric authentication is already in progress", null)
            return
        }

        val reply = wrapAuthReply(result)
        if (!canAuthenticateStrongBiometrics(reply)) {
            return
        }

        val cipher = try {
            initEncryptCipherWithRecovery()
        } catch (e: InvalidAlgorithmParameterException) {
            reply.error("BIOMETRIC_UNAVAILABLE", e.message ?: "Strong biometrics unavailable", null)
            return
        } catch (e: Exception) {
            reply.error("BIOMETRIC_FAILED", e.message ?: "Failed to initialize encryption cipher", null)
            return
        }

        val promptInfo = buildPromptInfo(
            promptTitle = call.argument<String>("promptTitle"),
            promptSubtitle = call.argument<String>("promptSubtitle"),
            negativeButtonText = call.argument<String>("negativeButtonText"),
        )

        authenticateWithCrypto(
            cipher = cipher,
            promptInfo = promptInfo,
            reply = reply,
        ) { authedCipher ->
            val plainBytes = value.toByteArray(Charsets.UTF_8)
            try {
                val cipherBytes = authedCipher.doFinal(plainBytes)
                val iv = authedCipher.iv
                if (iv == null || iv.isEmpty()) {
                    reply.error("BIOMETRIC_FAILED", "Missing encryption IV", null)
                    return@authenticateWithCrypto
                }
                val encoded = "${Base64.encodeToString(iv, Base64.NO_WRAP)}:${
                    Base64.encodeToString(cipherBytes, Base64.NO_WRAP)
                }"
                if (!prefs().edit().putString(key, encoded).commit()) {
                    reply.error("BIOMETRIC_FAILED", "Failed to persist encrypted secret", null)
                    return@authenticateWithCrypto
                }
                purgeLegacyFlutterSecureStorageBiometricNamespace()
                reply.success(null)
            } catch (e: Exception) {
                reply.error("BIOMETRIC_FAILED", e.message ?: "Encryption failed", null)
            } finally {
                plainBytes.fill(0)
            }
        }
    }

    private fun handleRead(call: MethodCall, result: MethodChannel.Result) {
        val key = call.argument<String>("key")
        if (key.isNullOrBlank()) {
            result.error("INVALID_ARGUMENTS", "Missing key", null)
            return
        }

        val raw = prefs().getString(key, null)
        if (raw == null) {
            purgeLegacyFlutterSecureStorageBiometricNamespace()
            result.success(null)
            return
        }

        val parsed = decodeEncryptedPayload(raw)
        if (parsed == null) {
            prefs().edit().remove(key).commit()
            result.success(null)
            return
        }
        val (iv, cipherText) = parsed

        if (authInProgress) {
            result.error("BIOMETRIC_IN_PROGRESS", "Biometric authentication is already in progress", null)
            return
        }

        val reply = wrapAuthReply(result)
        if (!canAuthenticateStrongBiometrics(reply)) {
            return
        }

        val secretKey = try {
            loadExistingSecretKey()
        } catch (e: UnrecoverableKeyException) {
            prefs().edit().remove(key).commit()
            deleteKeyStoreKey()
            reply.error("BIOMETRIC_KEY_INVALIDATED", e.message ?: "Biometric key invalidated", null)
            return
        } catch (e: Exception) {
            reply.error("BIOMETRIC_FAILED", e.message ?: "Failed to load biometric key", null)
            return
        }

        if (secretKey == null) {
            prefs().edit().remove(key).commit()
            reply.success(null)
            return
        }

        val cipher = try {
            Cipher.getInstance(CIPHER_TRANSFORMATION).apply {
                init(
                    Cipher.DECRYPT_MODE,
                    secretKey,
                    GCMParameterSpec(GCM_TAG_LENGTH_BITS, iv),
                )
            }
        } catch (e: KeyPermanentlyInvalidatedException) {
            prefs().edit().remove(key).commit()
            deleteKeyStoreKey()
            reply.error("BIOMETRIC_KEY_INVALIDATED", e.message ?: "Biometric key invalidated", null)
            return
        } catch (e: InvalidKeyException) {
            prefs().edit().remove(key).commit()
            deleteKeyStoreKey()
            reply.error("BIOMETRIC_KEY_INVALIDATED", e.message ?: "Biometric key invalidated", null)
            return
        } catch (e: UnrecoverableKeyException) {
            prefs().edit().remove(key).commit()
            deleteKeyStoreKey()
            reply.error("BIOMETRIC_KEY_INVALIDATED", e.message ?: "Biometric key invalidated", null)
            return
        } catch (e: Exception) {
            reply.error("BIOMETRIC_FAILED", e.message ?: "Failed to initialize decryption cipher", null)
            return
        }

        val promptInfo = buildPromptInfo(
            promptTitle = call.argument<String>("promptTitle"),
            promptSubtitle = call.argument<String>("promptSubtitle"),
            negativeButtonText = call.argument<String>("negativeButtonText"),
        )

        authenticateWithCrypto(
            cipher = cipher,
            promptInfo = promptInfo,
            reply = reply,
        ) { authedCipher ->
            var plainBytes: ByteArray? = null
            try {
                plainBytes = authedCipher.doFinal(cipherText)
                val plainText = String(plainBytes, Charsets.UTF_8)
                purgeLegacyFlutterSecureStorageBiometricNamespace()
                reply.success(plainText)
            } catch (_: AEADBadTagException) {
                prefs().edit().remove(key).commit()
                reply.success(null)
            } catch (_: BadPaddingException) {
                prefs().edit().remove(key).commit()
                reply.success(null)
            } catch (e: Exception) {
                reply.error("BIOMETRIC_FAILED", e.message ?: "Decryption failed", null)
            } finally {
                plainBytes?.fill(0)
            }
        }
    }

    private fun handleDelete(call: MethodCall, result: MethodChannel.Result) {
        val key = call.argument<String>("key")
        if (key.isNullOrBlank()) {
            result.error("INVALID_ARGUMENTS", "Missing key", null)
            return
        }

        val preferences = prefs()
        preferences.edit().remove(key).commit()
        if (preferences.all.isEmpty()) {
            deleteKeyStoreKey()
        }
        purgeLegacyFlutterSecureStorageBiometricNamespace()
        result.success(null)
    }

    private fun canAuthenticateStrongBiometrics(reply: MethodChannel.Result): Boolean {
        if (activity.isFinishing || activity.isDestroyed) {
            reply.error("BIOMETRIC_UNAVAILABLE", "Activity unavailable for biometric prompt", null)
            return false
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
            reply.error("BIOMETRIC_UNAVAILABLE", "Android KeyStore biometric protection requires API 23+", null)
            return false
        }
        val status = BiometricManager.from(activity).canAuthenticate(
            BiometricManager.Authenticators.BIOMETRIC_STRONG,
        )
        if (status != BiometricManager.BIOMETRIC_SUCCESS) {
            reply.error("BIOMETRIC_UNAVAILABLE", "Strong biometrics unavailable (status=$status)", null)
            return false
        }
        return true
    }

    private fun authenticateWithCrypto(
        cipher: Cipher,
        promptInfo: BiometricPrompt.PromptInfo,
        reply: MethodChannel.Result,
        onSucceeded: (Cipher) -> Unit,
    ) {
        authInProgress = true
        val executor = ContextCompat.getMainExecutor(activity)
        val callback = object : BiometricPrompt.AuthenticationCallback() {
            override fun onAuthenticationSucceeded(authResult: BiometricPrompt.AuthenticationResult) {
                val authedCipher = authResult.cryptoObject?.cipher
                if (authedCipher == null) {
                    reply.error("BIOMETRIC_FAILED", "Authenticated cipher unavailable", null)
                    return
                }
                onSucceeded(authedCipher)
            }

            override fun onAuthenticationError(errorCode: Int, errString: CharSequence) {
                reply.error(mapPromptErrorCode(errorCode), errString.toString(), null)
            }

            override fun onAuthenticationFailed() {
                // Single unrecognized biometric attempt; keep prompt open for user retries.
            }
        }

        try {
            val prompt = BiometricPrompt(activity, executor, callback)
            prompt.authenticate(promptInfo, BiometricPrompt.CryptoObject(cipher))
        } catch (e: Exception) {
            reply.error("BIOMETRIC_FAILED", e.message ?: "Failed to display biometric prompt", null)
        }
    }

    private fun wrapAuthReply(result: MethodChannel.Result): MethodChannel.Result {
        val replied = AtomicBoolean(false)
        return object : MethodChannel.Result {
            override fun success(res: Any?) {
                if (replied.compareAndSet(false, true)) {
                    authInProgress = false
                    result.success(res)
                }
            }

            override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
                if (replied.compareAndSet(false, true)) {
                    authInProgress = false
                    result.error(errorCode, errorMessage, errorDetails)
                }
            }

            override fun notImplemented() {
                if (replied.compareAndSet(false, true)) {
                    authInProgress = false
                    result.notImplemented()
                }
            }
        }
    }

    private fun buildPromptInfo(
        promptTitle: String?,
        promptSubtitle: String?,
        negativeButtonText: String?,
    ): BiometricPrompt.PromptInfo {
        val title = promptTitle?.takeIf { it.isNotBlank() }
            ?: "Authenticate to access secure data"
        val negativeText = negativeButtonText?.takeIf { it.isNotBlank() }
            ?: activity.getString(android.R.string.cancel)

        val builder = BiometricPrompt.PromptInfo.Builder()
            .setTitle(title)
            .setNegativeButtonText(negativeText)
            .setAllowedAuthenticators(BiometricManager.Authenticators.BIOMETRIC_STRONG)

        if (!promptSubtitle.isNullOrBlank()) {
            builder.setSubtitle(promptSubtitle)
        }
        return builder.build()
    }

    private fun mapPromptErrorCode(errorCode: Int): String = when (errorCode) {
        BiometricPrompt.ERROR_USER_CANCELED,
        BiometricPrompt.ERROR_NEGATIVE_BUTTON,
        BiometricPrompt.ERROR_CANCELED,
        BiometricPrompt.ERROR_TIMEOUT,
        -> "BIOMETRIC_CANCELED"

        BiometricPrompt.ERROR_NO_BIOMETRICS,
        BiometricPrompt.ERROR_HW_NOT_PRESENT,
        BiometricPrompt.ERROR_HW_UNAVAILABLE,
        BiometricPrompt.ERROR_LOCKOUT,
        BiometricPrompt.ERROR_LOCKOUT_PERMANENT,
        BiometricPrompt.ERROR_NO_DEVICE_CREDENTIAL,
        BiometricPrompt.ERROR_SECURITY_UPDATE_REQUIRED,
        -> "BIOMETRIC_UNAVAILABLE"

        else -> "BIOMETRIC_FAILED"
    }

    private fun initEncryptCipherWithRecovery(): Cipher {
        var key = getOrCreateSecretKey(forceRecreate = false)
        val cipher = Cipher.getInstance(CIPHER_TRANSFORMATION)
        return try {
            cipher.init(Cipher.ENCRYPT_MODE, key)
            cipher
        } catch (_: KeyPermanentlyInvalidatedException) {
            deleteKeyStoreKey()
            key = getOrCreateSecretKey(forceRecreate = true)
            Cipher.getInstance(CIPHER_TRANSFORMATION).apply {
                init(Cipher.ENCRYPT_MODE, key)
            }
        } catch (_: InvalidKeyException) {
            deleteKeyStoreKey()
            key = getOrCreateSecretKey(forceRecreate = true)
            Cipher.getInstance(CIPHER_TRANSFORMATION).apply {
                init(Cipher.ENCRYPT_MODE, key)
            }
        } catch (_: UnrecoverableKeyException) {
            deleteKeyStoreKey()
            key = getOrCreateSecretKey(forceRecreate = true)
            Cipher.getInstance(CIPHER_TRANSFORMATION).apply {
                init(Cipher.ENCRYPT_MODE, key)
            }
        }
    }

    private fun getOrCreateSecretKey(forceRecreate: Boolean): SecretKey {
        if (!forceRecreate) {
            try {
                val existing = loadExistingSecretKey()
                if (existing != null) {
                    return existing
                }
            } catch (_: UnrecoverableKeyException) {
                deleteKeyStoreKey()
            }
        } else {
            deleteKeyStoreKey()
        }

        val builder = KeyGenParameterSpec.Builder(
            KEY_ALIAS,
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
        )
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .setUserAuthenticationRequired(true)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            builder.setUserAuthenticationParameters(0, KeyProperties.AUTH_BIOMETRIC_STRONG)
        } else {
            @Suppress("DEPRECATION")
            builder.setUserAuthenticationValidityDurationSeconds(-1)
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            builder.setInvalidatedByBiometricEnrollment(true)
        }

        val keyGenerator = KeyGenerator.getInstance(
            KeyProperties.KEY_ALGORITHM_AES,
            KEYSTORE_PROVIDER,
        )
        keyGenerator.init(builder.build())
        return keyGenerator.generateKey()
    }

    private fun loadExistingSecretKey(): SecretKey? {
        val keyStore = KeyStore.getInstance(KEYSTORE_PROVIDER).apply { load(null) }
        if (!keyStore.containsAlias(KEY_ALIAS)) {
            return null
        }
        return keyStore.getKey(KEY_ALIAS, null) as? SecretKey
    }

    private fun deleteKeyStoreKey() {
        try {
            val keyStore = KeyStore.getInstance(KEYSTORE_PROVIDER).apply { load(null) }
            if (keyStore.containsAlias(KEY_ALIAS)) {
                keyStore.deleteEntry(KEY_ALIAS)
            }
        } catch (_: Exception) {
            // Best-effort KeyStore cleanup
        }
    }

    private fun decodeEncryptedPayload(raw: String): Pair<ByteArray, ByteArray>? {
        val parts = raw.split(':')
        if (parts.size != 2 || parts[0].isEmpty() || parts[1].isEmpty()) {
            return null
        }
        return try {
            val iv = Base64.decode(parts[0], Base64.NO_WRAP)
            val cipherText = Base64.decode(parts[1], Base64.NO_WRAP)
            if (iv.isEmpty() || cipherText.isEmpty()) null else iv to cipherText
        } catch (_: IllegalArgumentException) {
            null
        }
    }

    private fun prefs(): SharedPreferences {
        return activity.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
    }

    /**
     * Best-effort cleanup of legacy flutter_secure_storage `neopass_biometric` artifacts
     * without invoking flutter_secure_storage initialization (which would trigger a BiometricPrompt).
     */
    private fun purgeLegacyFlutterSecureStorageBiometricNamespace() {
        val appContext = activity.applicationContext
        val legacyPrefNames = listOf(
            LEGACY_FSS_BIOMETRIC_NAMESPACE,
            "FlutterSecureKeyStorage:$LEGACY_FSS_BIOMETRIC_NAMESPACE",
            "FlutterSecureStorageConfiguration:$LEGACY_FSS_BIOMETRIC_NAMESPACE",
        )
        for (name in legacyPrefNames) {
            try {
                appContext.getSharedPreferences(name, Context.MODE_PRIVATE)
                    .edit()
                    .clear()
                    .apply()
            } catch (_: Exception) {
                // Ignore cleanup failure
            }
        }

        try {
            val keyStore = KeyStore.getInstance(KEYSTORE_PROVIDER).apply { load(null) }
            val suffix = ".$LEGACY_FSS_BIOMETRIC_NAMESPACE"
            val aliases = keyStore.aliases()
            while (aliases.hasMoreElements()) {
                val alias = aliases.nextElement()
                if (alias.endsWith(suffix)) {
                    keyStore.deleteEntry(alias)
                }
            }
        } catch (_: Exception) {
            // Ignore cleanup failure
        }
    }

    companion object {
        const val CHANNEL_NAME = "com.neopass/android_biometric_keystore"
        private const val KEYSTORE_PROVIDER = "AndroidKeyStore"
        private const val KEY_ALIAS = "neopass_biometric_vault_key_v1"
        private const val PREFS_NAME = "neopass_biometric_keystore_prefs"
        private const val CIPHER_TRANSFORMATION = "AES/GCM/NoPadding"
        private const val GCM_TAG_LENGTH_BITS = 128
        private const val LEGACY_FSS_BIOMETRIC_NAMESPACE = "neopass_biometric"
    }
}
