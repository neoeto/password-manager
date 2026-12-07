import 'package:flutter/services.dart';

import 'biometric_key_store.dart';

/// Android 端基于原生 KeyStore + `BiometricPrompt` `CryptoObject` 的安全存储适配器。
///
/// - [VaultSecretScope.standard] 委托给传入的标准存储（保留旧版 v1 DB 密钥迁移与清理）。
/// - [VaultSecretScope.biometricProtected] 通过原生 `MethodChannel` 在单次生物识别弹窗中
///   直接完成硬件密钥加/解密，避免先 `local_auth` 后插件二次弹窗的问题。
class AndroidBiometricVaultSecretStorage implements BiometricNativeAuthStorage {
  AndroidBiometricVaultSecretStorage({
    required VaultSecretStorage standardStorage,
    MethodChannel? channel,
  }) : _standardStorage = standardStorage,
       _channel = channel ?? const MethodChannel(channelName);

  static const channelName = 'com.neopass/android_biometric_keystore';
  static const _defaultPromptTitle = 'Authenticate to access secure data';

  final VaultSecretStorage _standardStorage;
  final MethodChannel _channel;

  @override
  bool get authenticatesBiometricOperationsNatively => true;

  @override
  Future<void> write({
    required String key,
    required String value,
    required VaultSecretScope scope,
    String? promptTitle,
  }) {
    if (scope == VaultSecretScope.standard) {
      return _standardStorage.write(
        key: key,
        value: value,
        scope: scope,
        promptTitle: promptTitle,
      );
    }
    return _channel.invokeMethod<void>('write', <String, Object?>{
      'key': key,
      'value': value,
      'promptTitle': promptTitle ?? _defaultPromptTitle,
    });
  }

  @override
  Future<String?> read({
    required String key,
    required VaultSecretScope scope,
    String? promptTitle,
  }) {
    if (scope == VaultSecretScope.standard) {
      return _standardStorage.read(
        key: key,
        scope: scope,
        promptTitle: promptTitle,
      );
    }
    return _channel.invokeMethod<String?>('read', <String, Object?>{
      'key': key,
      'promptTitle': promptTitle ?? _defaultPromptTitle,
    });
  }

  @override
  Future<void> delete({
    required String key,
    required VaultSecretScope scope,
  }) {
    if (scope == VaultSecretScope.standard) {
      return _standardStorage.delete(key: key, scope: scope);
    }
    return _channel.invokeMethod<void>('delete', <String, Object?>{
      'key': key,
    });
  }
}
