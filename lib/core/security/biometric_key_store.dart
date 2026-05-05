import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// 安全存储的访问级别
enum VaultSecretScope { standard, biometricProtected }

/// 安全存储抽象层，统一管理标准存储和生物识别保护存储
abstract class VaultSecretStorage {
  Future<void> write({
    required String key,
    required String value,
    required VaultSecretScope scope,
    String? promptTitle,
  });

  Future<String?> read({
    required String key,
    required VaultSecretScope scope,
    String? promptTitle,
  });

  Future<void> delete({required String key, required VaultSecretScope scope});
}

/// 基于 FlutterSecureStorage 的安全存储实现
/// 标准级别使用系统默认加密，生物识别级别需要指纹/面容认证才能读取
class FlutterVaultSecretStorage implements VaultSecretStorage {
  const FlutterVaultSecretStorage(this._storage);

  final FlutterSecureStorage _storage;

  static const _defaultPromptTitle = 'Authenticate to access secure data';

  @visibleForTesting
  static AndroidOptions androidBiometricOptions(String promptTitle) =>
      AndroidOptions.biometric(
        enforceBiometrics: true,
        biometricPromptTitle: promptTitle,
        biometricPromptSubtitle: 'Use biometrics or device credentials',
      );

  @visibleForTesting
  static IOSOptions iosBiometricOptions() => const IOSOptions(
    accessibility: KeychainAccessibility.passcode,
    accessControlFlags: [AccessControlFlag.biometryCurrentSet],
  );

  @visibleForTesting
  static MacOsOptions macOSBiometricOptions() => const MacOsOptions(
    accessibility: KeychainAccessibility.passcode,
    accessControlFlags: [AccessControlFlag.biometryCurrentSet],
  );

  @visibleForTesting
  static WindowsOptions windowsBiometricOptions() =>
      WindowsOptions.defaultOptions;

  @override
  Future<void> write({
    required String key,
    required String value,
    required VaultSecretScope scope,
    String? promptTitle,
  }) {
    return _storage.write(
      key: key,
      value: value,
      aOptions: _androidOptions(scope, promptTitle),
      iOptions: _iosOptions(scope),
      mOptions: _macOSOptions(scope),
      wOptions: _windowsOptions(scope),
    );
  }

  @override
  Future<String?> read({
    required String key,
    required VaultSecretScope scope,
    String? promptTitle,
  }) {
    return _storage.read(
      key: key,
      aOptions: _androidOptions(scope, promptTitle),
      iOptions: _iosOptions(scope),
      mOptions: _macOSOptions(scope),
      wOptions: _windowsOptions(scope),
    );
  }

  @override
  Future<void> delete({required String key, required VaultSecretScope scope}) {
    return _storage.delete(
      key: key,
      aOptions: _androidOptions(scope, null),
      iOptions: _iosOptions(scope),
      mOptions: _macOSOptions(scope),
      wOptions: _windowsOptions(scope),
    );
  }

  AndroidOptions? _androidOptions(VaultSecretScope scope, String? promptTitle) {
    if (scope != VaultSecretScope.biometricProtected) return null;
    return androidBiometricOptions(promptTitle ?? _defaultPromptTitle);
  }

  IOSOptions? _iosOptions(VaultSecretScope scope) {
    if (scope != VaultSecretScope.biometricProtected) return null;
    return iosBiometricOptions();
  }

  MacOsOptions? _macOSOptions(VaultSecretScope scope) {
    if (scope != VaultSecretScope.biometricProtected) return null;
    return macOSBiometricOptions();
  }

  WindowsOptions? _windowsOptions(VaultSecretScope scope) {
    if (scope != VaultSecretScope.biometricProtected) return null;
    return windowsBiometricOptions();
  }
}

/// 生物识别密钥仓库：在系统安全存储中以生物识别保护级别存取 DEK
/// 开启生物识别时，DEK 明文写入安全存储；解锁时通过生物识别认证后读取
class BiometricVaultKeyStore {
  BiometricVaultKeyStore(this._storage);

  /// DEK 在安全存储中的标识
  static const protectedDekKey = 'biometric_protected_dek';

  final VaultSecretStorage _storage;

  Future<void> storeDek(Uint8List dek, {required String promptTitle}) {
    return _storage.write(
      key: protectedDekKey,
      value: base64Encode(dek),
      scope: VaultSecretScope.biometricProtected,
      promptTitle: promptTitle,
    );
  }

  Future<Uint8List?> readDek({required String promptTitle}) async {
    final encoded = await _storage.read(
      key: protectedDekKey,
      scope: VaultSecretScope.biometricProtected,
      promptTitle: promptTitle,
    );
    if (encoded == null) return null;
    return Uint8List.fromList(base64Decode(encoded));
  }

  Future<void> clear() async {
    await _storage.delete(
      key: protectedDekKey,
      scope: VaultSecretScope.biometricProtected,
    );
  }
}
