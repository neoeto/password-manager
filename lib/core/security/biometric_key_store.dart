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

/// 可选能力接口：标识安全存储的生物识别保护读写已在底层原生直接完成
/// 实时生物识别认证（如 Android KeyStore `BiometricPrompt` + `CryptoObject`），
/// 调用方无需再前置发起一次独立的 `local_auth` 弹窗。
abstract interface class BiometricNativeAuthStorage
    implements VaultSecretStorage {
  bool get authenticatesBiometricOperationsNatively;
}

/// 基于 FlutterSecureStorage 的安全存储实现
/// 标准级别使用系统默认加密，生物识别级别需要指纹/面容认证才能读取
class FlutterVaultSecretStorage implements VaultSecretStorage {
  const FlutterVaultSecretStorage(this._storage);

  final FlutterSecureStorage _storage;

  static const _defaultPromptTitle = 'Authenticate to access secure data';

  /// Android 生物识别保护存储的独立命名空间。
  ///
  /// 与默认标准存储（保存 `vault_db_encryption_key`）隔离 SharedPreferences、
  /// 算法配置标记、包裹密钥存储和 Android KeyStore alias，避免两套算法
  /// 共用命名空间时触发反向迁移降级或 `resetOnError` 清库。
  static const androidBiometricNamespace = 'neopass_biometric';

  @visibleForTesting
  static AndroidOptions androidStandardOptions() => const AndroidOptions(
    resetOnError: false,
  );

  @visibleForTesting
  static AndroidOptions androidBiometricOptions(String promptTitle) =>
      AndroidOptions.biometric(
        enforceBiometrics: true,
        resetOnError: false,
        biometricType: AndroidBiometricType.strongBiometricOnly,
        storageNamespace: androidBiometricNamespace,
        biometricPromptTitle: promptTitle,
        biometricPromptSubtitle: 'Use strong biometrics to unlock',
        biometricPromptNegativeButton: 'Cancel',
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

  AndroidOptions _androidOptions(VaultSecretScope scope, String? promptTitle) {
    if (scope == VaultSecretScope.biometricProtected) {
      return androidBiometricOptions(promptTitle ?? _defaultPromptTitle);
    }
    return androidStandardOptions();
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

/// 生物识别解锁所需的密钥材料：包含条目加密 DEK 与（v2 架构下的）SQLCipher 数据库密钥
class VaultUnlockMaterial {
  const VaultUnlockMaterial({required this.dek, this.dbKey});

  final Uint8List dek;
  final String? dbKey;
}

/// 生物识别密钥仓库：在系统安全存储中以生物识别保护级别存取解锁密钥材料
/// 开启生物识别时写入受平台访问控制保护的存储；解锁时通过生物识别认证后读取
class BiometricVaultKeyStore {
  BiometricVaultKeyStore(this._storage);

  /// 生物识别解锁材料在安全存储中的标识
  static const protectedDekKey = 'biometric_protected_dek';

  final VaultSecretStorage _storage;

  /// 当前安全存储是否在生物识别保护操作中由平台原生直接执行认证。
  bool get authenticatesNatively {
    final storage = _storage;
    return storage is BiometricNativeAuthStorage &&
        storage.authenticatesBiometricOperationsNatively;
  }

  Future<void> storeMaterial(
    VaultUnlockMaterial material, {
    required String promptTitle,
  }) async {
    await _purgeLegacyAndroidSharedNamespaceDek();
    final encoded = material.dbKey != null
        ? jsonEncode({
            'v': 2,
            'dek': base64Encode(material.dek),
            'dbKey': material.dbKey,
          })
        : base64Encode(material.dek);
    await _storage.write(
      key: protectedDekKey,
      value: encoded,
      scope: VaultSecretScope.biometricProtected,
      promptTitle: promptTitle,
    );
  }

  Future<VaultUnlockMaterial?> readMaterial({
    required String promptTitle,
  }) async {
    final encoded = await _storage.read(
      key: protectedDekKey,
      scope: VaultSecretScope.biometricProtected,
      promptTitle: promptTitle,
    );
    if (encoded == null) {
      await _purgeLegacyAndroidSharedNamespaceDek();
      return null;
    }
    final trimmed = encoded.trimLeft();
    if (trimmed.startsWith('{')) {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map && decoded['dek'] is String) {
        return VaultUnlockMaterial(
          dek: Uint8List.fromList(base64Decode(decoded['dek'] as String)),
          dbKey: decoded['dbKey'] as String?,
        );
      }
      return null;
    }
    return VaultUnlockMaterial(dek: Uint8List.fromList(base64Decode(encoded)));
  }

  Future<void> storeDek(Uint8List dek, {required String promptTitle}) {
    return storeMaterial(
      VaultUnlockMaterial(dek: dek),
      promptTitle: promptTitle,
    );
  }

  Future<Uint8List?> readDek({required String promptTitle}) async {
    final material = await readMaterial(promptTitle: promptTitle);
    return material?.dek;
  }

  Future<void> clear() async {
    await _storage.delete(
      key: protectedDekKey,
      scope: VaultSecretScope.biometricProtected,
    );
    await _purgeLegacyAndroidSharedNamespaceDek();
  }

  /// Android 旧版本未设置 `storageNamespace`，`biometric_protected_dek` 可能
  /// 遗留在默认 `standard` 命名空间中。在 Android 平台下清理该旧键，避免
  /// 未受生物识别保护的 DEK 残留。
  ///
  /// 仅限 Android：iOS 上 `standard` 与 `biometricProtected` 共享同一 Keychain
  /// service，按 key 删除会影响受保护条目。
  Future<void> _purgeLegacyAndroidSharedNamespaceDek() async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _storage.delete(
        key: protectedDekKey,
        scope: VaultSecretScope.standard,
      );
    } catch (_) {
      // 忽略旧键不存在或存储初始化异常
    }
  }
}
