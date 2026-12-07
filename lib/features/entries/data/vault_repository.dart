import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:sqflite_common/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../../core/security/biometric_key_store.dart';
import '../../../core/security/password_tools.dart';
import '../../../core/security/platform_secret_storage.dart';
import '../../../core/security/totp_service.dart';
import '../../../core/security/vault_error_code.dart';
import '../../../core/security/vault_reset_biometric_guard.dart';
import '../../../core/storage/vault_database.dart';
import '../../../core/storage/vault_header_store.dart';
import '../../../core/sync/lan_sync_crypto.dart';
import '../../../core/sync/lan_sync_models.dart';
import '../../../core/webdav/webdav_service.dart';
import '../domain/vault_entry.dart';

class VaultAuthException implements Exception {
  const VaultAuthException(this.code);
  final VaultErrorCode code;
  @override
  String toString() => 'VaultAuthException(${code.name})';
}

/// 保险库数据仓库：核心业务逻辑层
/// 负责保险库的创建、解锁、加密条目读写、主密码轮换、生物识别管理、备份导入导出
class VaultRepository implements LanSyncStore {
  VaultRepository({
    VaultDatabase? database,
    VaultHeaderStore? headerStore,
    VaultCryptoService? crypto,
    VaultSecretStorage? secretStorage,
    BiometricVaultKeyStore? biometricKeyStore,
    LocalAuthentication? localAuth,
    VaultResetBiometricAuthenticator? resetBiometricAuthenticator,
    LanSyncCrypto? syncCrypto,
  }) : _database =
           database ??
           VaultDatabase(
             secretStorage: secretStorage ?? createPlatformSecretStorage(),
           ),
       _headerStoreOverride = headerStore,
       _crypto = crypto ?? VaultCryptoService(),
       _biometricKeyStore =
           biometricKeyStore ??
           BiometricVaultKeyStore(
             secretStorage ?? createPlatformSecretStorage(),
           ),
       _localAuth = localAuth ?? LocalAuthentication(),
       _resetBiometricAuthenticator = resetBiometricAuthenticator,
       _syncCrypto = syncCrypto ?? LanSyncCrypto();

  final VaultDatabase _database;
  final VaultHeaderStore? _headerStoreOverride;
  final VaultCryptoService _crypto;
  final BiometricVaultKeyStore _biometricKeyStore;
  final LocalAuthentication _localAuth;
  final VaultResetBiometricAuthenticator? _resetBiometricAuthenticator;
  final LanSyncCrypto _syncCrypto;
  final _uuid = const Uuid();

  late final VaultHeaderStore _headerStore =
      _headerStoreOverride ??
      VaultHeaderStore(headerPathProvider: _database.resolveHeaderPath);

  String? _activeDbKey;

  bool get _useHeaderFlow => !_database.isInjected;

  VaultResetBiometricGuard get _resetBiometricGuard => VaultResetBiometricGuard(
    _resetBiometricAuthenticator ??
        _LocalVaultResetBiometricAuthenticator(_localAuth),
  );

  Future<bool> hasVault() async {
    if (!_useHeaderFlow) {
      final db = await _database.database;
      final rows = await db.query(
        'vault_metadata',
        where: 'key = ?',
        whereArgs: ['wrapped_dek_cipher_text'],
        limit: 1,
      );
      return rows.isNotEmpty;
    }

    if (await _headerStore.exists()) {
      return true;
    }

    // 兼容检查：尚未迁移到 vault_header.json 的旧版加密数据库
    if (!await _database.hasDatabaseFile()) {
      return false;
    }
    final legacyKey = await _database.readLegacyStoredKey();
    if (legacyKey == null || legacyKey.isEmpty) {
      return false;
    }
    final openedHere = !_database.isOpen;
    try {
      final db = openedHere
          ? await _database.openWithKey(legacyKey)
          : await _database.database;
      final rows = await db.query(
        'vault_metadata',
        where: 'key = ?',
        whereArgs: ['wrapped_dek_cipher_text'],
        limit: 1,
      );
      return rows.isNotEmpty;
    } finally {
      if (openedHere) {
        await _database.close();
      }
    }
  }

  /// 创建新保险库：生成随机 DEK 与独立 DB 密钥 → 派生 KEK → 用 KEK 分别包裹 DEK 与 DB 密钥
  /// → 打开 SQLCipher 数据库并原子写入 `vault_header.json`
  Future<Uint8List> createVault(String masterPassword) async {
    final strength = evaluatePassword(masterPassword);
    if (!strength.isAcceptable) {
      throw const VaultAuthException(VaultErrorCode.passwordTooWeak);
    }
    await _biometricKeyStore.clear();
    final dek = _crypto.randomBytes(32);
    final salt = _crypto.randomBytes(16);
    final kek = await _crypto.deriveKey(masterPassword, salt);
    final wrappedDek = await _crypto.wrapDek(dek, kek);
    final createdAt = DateTime.now().toIso8601String();

    if (_useHeaderFlow) {
      final dbKey = VaultDatabase.generateHexKey();
      final wrappedDbKey = await _crypto.wrapDbKey(dbKey, kek);
      await _database.deleteVaultFiles();
      await _database.deleteLegacyStoredKey();
      await _database.openWithKey(dbKey);
      _activeDbKey = dbKey;

      await _setMetadata({
        'schema_version': VaultHeader.currentSchemaVersion.toString(),
        'kdf': 'PBKDF2-HMAC-SHA256',
        'kdf_iterations': VaultCryptoService.kdfIterations.toString(),
        'kdf_salt': base64Encode(salt),
        'wrapped_dek_nonce': wrappedDek.nonce,
        'wrapped_dek_cipher_text': wrappedDek.cipherText,
        'wrapped_dek_mac': wrappedDek.mac,
        'created_at': createdAt,
      });
      await _writeDbSetting('biometric_enabled', 'false');
      await _writeDbSetting('auto_lock_seconds', '300');

      await _headerStore.write(
        VaultHeader(
          schemaVersion: VaultHeader.currentSchemaVersion,
          kdf: 'PBKDF2-HMAC-SHA256',
          kdfIterations: VaultCryptoService.kdfIterations,
          kdfSalt: base64Encode(salt),
          wrappedDek: wrappedDek,
          wrappedDbKey: wrappedDbKey,
          biometricEnabled: false,
          autoLockSeconds: 300,
          createdAt: createdAt,
        ),
      );
      return dek;
    }

    await _database.clearAll();
    await _setMetadata({
      'schema_version': '1',
      'kdf': 'PBKDF2-HMAC-SHA256',
      'kdf_iterations': VaultCryptoService.kdfIterations.toString(),
      'kdf_salt': base64Encode(salt),
      'wrapped_dek_nonce': wrappedDek.nonce,
      'wrapped_dek_cipher_text': wrappedDek.cipherText,
      'wrapped_dek_mac': wrappedDek.mac,
      'created_at': createdAt,
    });
    await setSetting('biometric_enabled', 'false');
    await setSetting('auto_lock_seconds', '300');
    return dek;
  }

  /// 使用主密码解锁：读取 KDF 参数 → 派生 KEK → 解包 DEK 与 DB 密钥 → 打开 SQLCipher 数据库
  /// 密码错误时 AES-GCM MAC 校验失败，抛出 incorrectPassword 异常
  Future<Uint8List> unlockWithMasterPassword(String masterPassword) async {
    if (!_useHeaderFlow) {
      final vaultMetadata = await metadata();
      if (vaultMetadata.isEmpty) {
        throw const VaultAuthException(VaultErrorCode.vaultNotFound);
      }
      final salt = base64Decode(vaultMetadata['kdf_salt']!);
      final iterations =
          int.tryParse(vaultMetadata['kdf_iterations'] ?? '') ??
          VaultCryptoService.kdfIterations;
      final kek = await _crypto.deriveKey(
        masterPassword,
        Uint8List.fromList(salt),
        iterations: iterations,
      );
      try {
        return await _crypto.unwrapDek(
          EncryptedPayload(
            nonce: vaultMetadata['wrapped_dek_nonce']!,
            cipherText: vaultMetadata['wrapped_dek_cipher_text']!,
            mac: vaultMetadata['wrapped_dek_mac']!,
          ),
          kek,
        );
      } on SecretBoxAuthenticationError {
        throw const VaultAuthException(VaultErrorCode.incorrectPassword);
      }
    }

    final header = await _headerStore.read();
    if (header != null) {
      final salt = base64Decode(header.kdfSalt);
      final kek = await _crypto.deriveKey(
        masterPassword,
        Uint8List.fromList(salt),
        iterations: header.kdfIterations,
      );
      try {
        final dek = await _crypto.unwrapDek(header.wrappedDek, kek);
        final dbKey = await _crypto.unwrapDbKey(header.wrappedDbKey, kek);
        await _database.openWithKey(dbKey);
        _activeDbKey = dbKey;
        return dek;
      } on SecretBoxAuthenticationError {
        throw const VaultAuthException(VaultErrorCode.incorrectPassword);
      }
    }

    return _unlockAndMigrateLegacyVault(masterPassword);
  }

  /// 兼容旧版 v1 保险库的一次性平滑迁移：
  /// 用旧存储密钥打开数据库 → 校验主密码解出 DEK → 生成全新随机 DB 密钥并执行 SQLCipher
  /// `PRAGMA rekey` → 写入 `vault_header.json` → 彻底删除旧版落盘密钥（含 macOS 旧文件）。
  Future<Uint8List> _unlockAndMigrateLegacyVault(String masterPassword) async {
    if (!await _database.hasDatabaseFile()) {
      throw const VaultAuthException(VaultErrorCode.vaultNotFound);
    }

    await _database.openLegacy();
    try {
      final vaultMetadata = await metadata();
      if (vaultMetadata.isEmpty ||
          vaultMetadata['kdf_salt'] == null ||
          vaultMetadata['wrapped_dek_cipher_text'] == null) {
        await _database.close();
        throw const VaultAuthException(VaultErrorCode.vaultNotFound);
      }

      final salt = base64Decode(vaultMetadata['kdf_salt']!);
      final iterations =
          int.tryParse(vaultMetadata['kdf_iterations'] ?? '') ??
          VaultCryptoService.kdfIterations;
      final kek = await _crypto.deriveKey(
        masterPassword,
        Uint8List.fromList(salt),
        iterations: iterations,
      );

      final wrappedDek = EncryptedPayload(
        nonce: vaultMetadata['wrapped_dek_nonce']!,
        cipherText: vaultMetadata['wrapped_dek_cipher_text']!,
        mac: vaultMetadata['wrapped_dek_mac']!,
      );

      final Uint8List dek;
      try {
        dek = await _crypto.unwrapDek(wrappedDek, kek);
      } on SecretBoxAuthenticationError {
        await _database.close();
        throw const VaultAuthException(VaultErrorCode.incorrectPassword);
      }

      final autoLockRaw = await _readDbSetting('auto_lock_seconds');
      final autoLockSeconds = int.tryParse(autoLockRaw ?? '') ?? 300;
      final createdAt =
          vaultMetadata['created_at'] ?? DateTime.now().toIso8601String();

      // 生成全新数据库密钥并重加密 SQLCipher，彻底作废旧密钥（包括 macOS 旧文件泄露风险）
      final newDbKey = VaultDatabase.generateHexKey();
      await _database.rekey(newDbKey);
      final wrappedDbKey = await _crypto.wrapDbKey(newDbKey, kek);

      await _headerStore.write(
        VaultHeader(
          schemaVersion: VaultHeader.currentSchemaVersion,
          kdf: vaultMetadata['kdf'] ?? 'PBKDF2-HMAC-SHA256',
          kdfIterations: iterations,
          kdfSalt: vaultMetadata['kdf_salt']!,
          wrappedDek: wrappedDek,
          wrappedDbKey: wrappedDbKey,
          biometricEnabled: false,
          autoLockSeconds: autoLockSeconds,
          createdAt: createdAt,
        ),
      );

      await _setMetadata({
        'schema_version': VaultHeader.currentSchemaVersion.toString(),
      });
      await _writeDbSetting('biometric_enabled', 'false');
      try {
        await _biometricKeyStore.clear();
      } catch (_) {}
      await _database.deleteLegacyStoredKey();

      _activeDbKey = newDbKey;
      return dek;
    } on VaultAuthException {
      rethrow;
    } catch (_) {
      await _database.close();
      rethrow;
    }
  }

  /// 修改主密码：验证旧密码 → 生成新盐 → 派生新 KEK → 重新包裹 DEK 与 DB 密钥
  /// DEK 与 DB 密钥不变，已加密的条目和 SQLCipher 数据库均无需重写
  Future<void> changeMasterPassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final strength = evaluatePassword(newPassword);
    if (!strength.isAcceptable) {
      throw const VaultAuthException(VaultErrorCode.passwordTooWeak);
    }
    final dek = await unlockWithMasterPassword(currentPassword);
    final salt = _crypto.randomBytes(16);
    final kek = await _crypto.deriveKey(newPassword, salt);
    final wrappedDek = await _crypto.wrapDek(dek, kek);
    await _setMetadata({
      'kdf_iterations': VaultCryptoService.kdfIterations.toString(),
      'kdf_salt': base64Encode(salt),
      'wrapped_dek_nonce': wrappedDek.nonce,
      'wrapped_dek_cipher_text': wrappedDek.cipherText,
      'wrapped_dek_mac': wrappedDek.mac,
    });

    if (_useHeaderFlow) {
      final dbKey = _activeDbKey ?? _database.activeDbKey;
      final existingHeader = await _headerStore.read();
      if (dbKey != null && existingHeader != null) {
        final wrappedDbKey = await _crypto.wrapDbKey(dbKey, kek);
        await _headerStore.write(
          existingHeader.copyWith(
            kdfIterations: VaultCryptoService.kdfIterations,
            kdfSalt: base64Encode(salt),
            wrappedDek: wrappedDek,
            wrappedDbKey: wrappedDbKey,
          ),
        );
      }
    }
  }

  /// 开启生物识别解锁：认证通过后将 DEK（及 v2 下的 DB 密钥）存入生物识别保护的安全存储
  /// macOS（未签名构建）与 Windows（凭据管理器无 Windows Hello/TPM 门控）
  /// 无法提供硬件/OS 级生物识别访问控制，因此禁止开启
  Future<bool> enableBiometrics(
    Uint8List dek, {
    required String localizedReason,
  }) async {
    if (!isBiometricSecurelySupported()) {
      throw const VaultAuthException(VaultErrorCode.biometricNotAvailable);
    }
    final nativeAuth = _biometricKeyStore.authenticatesNatively;
    if (!nativeAuth) {
      final canAuth =
          await _localAuth.canCheckBiometrics ||
          await _localAuth.isDeviceSupported();
      if (!canAuth) return false;
      final ok = await _authenticateWithBiometrics(
        localizedReason: localizedReason,
        unavailableCode: VaultErrorCode.biometricUnavailable,
        canceledCode: VaultErrorCode.biometricCanceled,
        defaultCode: VaultErrorCode.biometricFailed,
      );
      if (!ok) return false;
    }
    try {
      if (!nativeAuth) {
        await _biometricKeyStore.clear();
      }
      await _biometricKeyStore.storeMaterial(
        VaultUnlockMaterial(
          dek: dek,
          dbKey: _useHeaderFlow ? (_activeDbKey ?? _database.activeDbKey) : null,
        ),
        promptTitle: localizedReason,
      );
    } on PlatformException catch (err) {
      throw VaultAuthException(
        _mapProtectedStorageErrorCode(
          err,
          unavailableCode: VaultErrorCode.biometricUnavailable,
          canceledCode: VaultErrorCode.biometricCanceled,
          defaultCode: VaultErrorCode.biometricSetupIncomplete,
        ),
      );
    }
    await setSetting('biometric_enabled', 'true');
    return true;
  }

  /// 生物识别解锁：通过生物识别认证后从安全存储读取解锁密钥材料并打开 SQLCipher
  Future<Uint8List?> unlockWithBiometrics({
    required String localizedReason,
  }) async {
    if (!isBiometricSecurelySupported()) {
      await purgeUnsupportedBiometricMaterial();
      return null;
    }
    if (await setting('biometric_enabled') != 'true') return null;
    if (!_biometricKeyStore.authenticatesNatively) {
      final ok = await _authenticateWithBiometrics(
        localizedReason: localizedReason,
        unavailableCode: VaultErrorCode.biometricUnavailableUnlock,
        canceledCode: VaultErrorCode.biometricCanceledUnlock,
        defaultCode: VaultErrorCode.biometricFailedUnlock,
      );
      if (!ok) return null;
    }
    try {
      final material = await _biometricKeyStore.readMaterial(
        promptTitle: localizedReason,
      );
      if (material != null) {
        if (!_useHeaderFlow) {
          return material.dek;
        }
        if (material.dbKey != null && material.dbKey!.isNotEmpty) {
          await _database.openWithKey(material.dbKey!);
          _activeDbKey = material.dbKey;
          return material.dek;
        }
        // 兼容旧版仅存 DEK 的生物识别条目：若已升级 v2 header，需要主密码解锁一次重新启用
        if (await _hasHeaderSafely()) {
          await disableBiometrics();
          return null;
        }
        if (await _hasLegacyDatabaseSafely()) {
          await _database.openLegacy();
        }
        return material.dek;
      }
    } on PlatformException catch (err) {
      if (err.code == 'BIOMETRIC_KEY_INVALIDATED') {
        await disableBiometrics();
        throw const VaultAuthException(VaultErrorCode.biometricFailedUnlock);
      }
      throw VaultAuthException(
        _mapProtectedStorageErrorCode(
          err,
          unavailableCode: VaultErrorCode.biometricUnavailableUnlock,
          canceledCode: VaultErrorCode.biometricCanceledUnlock,
          defaultCode: VaultErrorCode.biometricFailedUnlock,
        ),
      );
    }

    await setSetting('biometric_enabled', 'false');
    return null;
  }

  Future<bool> _hasHeaderSafely() async {
    try {
      return await _headerStore.exists();
    } catch (_) {
      return false;
    }
  }

  Future<bool> _hasLegacyDatabaseSafely() async {
    try {
      return await _database.hasDatabaseFile();
    } catch (_) {
      return false;
    }
  }

  /// 锁定数据库：清除内存中的活跃数据库密钥并关闭 SQLCipher 连接
  Future<void> lock() async {
    _activeDbKey = null;
    await _database.close();
  }

  /// 在不支持 OS/硬件级生物识别保护的平台（如 macOS、Windows）上，
  /// 主动清除历史版本可能遗留在安全存储中的 DEK 材料并关闭生物识别开关。
  Future<void> purgeUnsupportedBiometricMaterial() async {
    if (isBiometricSecurelySupported()) return;
    try {
      await _biometricKeyStore.clear();
    } catch (_) {
      // 忽略遗留键不存在或平台存储不可用时的清理异常
    }
    if (await setting('biometric_enabled') == 'true') {
      await setSetting('biometric_enabled', 'false');
    }
  }

  /// 查询密码条目列表，每条记录用 DEK 实时解密敏感字段
  @override
  Future<List<VaultEntry>> entries(Uint8List dek, {String query = ''}) async {
    final db = await _database.database;
    final normalized = _normalize(query);
    final rows = await db.query(
      'encrypted_entries',
      where: normalized.isEmpty ? null : 'normalized_site_name LIKE ?',
      whereArgs: normalized.isEmpty ? null : ['%$normalized%'],
      orderBy: 'is_favorite DESC, site_name COLLATE NOCASE ASC',
    );
    return Future.wait(rows.map((row) => _entryFromRow(row, dek)));
  }

  Future<VaultEntry> entry(String id, Uint8List dek) async {
    final db = await _database.database;
    final rows = await db.query(
      'encrypted_entries',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw const VaultAuthException(VaultErrorCode.vaultNotFound);
    }
    return _entryFromRow(rows.single, dek);
  }

  /// 保存密码条目：将敏感字段 (username/password/website/notes) 用 DEK 加密后落库
  Future<void> saveEntry(
    VaultEntry entry,
    Uint8List dek, {
    bool preserveUpdatedAt = false,
  }) async {
    final db = await _database.database;
    final row = await _buildEncryptedEntryRow(
      entry,
      dek,
      preserveUpdatedAt: preserveUpdatedAt,
    );
    await db.transaction((txn) async {
      await txn.delete(
        'sync_tombstones',
        where: 'entry_id = ?',
        whereArgs: [entry.id],
      );
      await txn.insert(
        'encrypted_entries',
        row,
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
  }

  Future<void> deleteEntry(String id, {int? deletedAtMs}) async {
    final db = await _database.database;
    final timestampMs =
        deletedAtMs ?? DateTime.now().toUtc().millisecondsSinceEpoch;
    await db.transaction((txn) async {
      await txn.delete('encrypted_entries', where: 'id = ?', whereArgs: [id]);
      await txn.insert('sync_tombstones', {
        'entry_id': id,
        'deleted_at_ms': timestampMs,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  Future<Map<String, Object?>> _buildEncryptedEntryRow(
    VaultEntry entry,
    Uint8List dek, {
    required bool preserveUpdatedAt,
  }) async {
    final encrypted = await _crypto.encryptJson({
      'username': entry.username,
      'password': entry.password,
      'website': entry.website,
      'notes': entry.notes,
      if (entry.totp != null) 'totp': entry.totp!.toJson(),
    }, dek);
    final updatedAt = preserveUpdatedAt
        ? entry.updatedAt.toUtc().toIso8601String()
        : DateTime.now().toUtc().toIso8601String();
    return {
      'id': entry.id,
      'site_name': entry.siteName,
      'normalized_site_name': _normalize(entry.siteName),
      'category': entry.category,
      'is_favorite': entry.isFavorite ? 1 : 0,
      'strength_score': entry.strengthScore,
      'created_at': entry.createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt,
      'nonce': encrypted.nonce,
      'cipher_text': encrypted.cipherText,
      'mac': encrypted.mac,
    };
  }

  @override
  Future<List<SyncTombstone>> tombstones({
    Duration maxAge = const Duration(days: 90),
  }) async {
    final db = await _database.database;
    final cutoffMs = DateTime.now()
        .toUtc()
        .subtract(maxAge)
        .millisecondsSinceEpoch;
    await db.delete(
      'sync_tombstones',
      where: 'deleted_at_ms < ?',
      whereArgs: [cutoffMs],
    );
    final rows = await db.query('sync_tombstones');
    return rows
        .map(
          (row) => SyncTombstone(
            entryId: row['entry_id'] as String,
            deletedAtMs: (row['deleted_at_ms'] as num).toInt(),
          ),
        )
        .toList();
  }

  @override
  Future<List<TrustedSyncPeer>> trustedPeers() async {
    final db = await _database.database;
    final rows = await db.query(
      'sync_peers',
      orderBy: 'last_sync_at_ms DESC, trusted_at_ms DESC',
    );
    return rows.map(_peerFromRow).toList();
  }

  @override
  Future<TrustedSyncPeer?> trustedPeer(String deviceId) async {
    final db = await _database.database;
    final rows = await db.query(
      'sync_peers',
      where: 'device_id = ?',
      whereArgs: [deviceId],
      limit: 1,
    );
    return rows.isEmpty ? null : _peerFromRow(rows.single);
  }

  @override
  Future<void> saveTrustedPeer(TrustedSyncPeer peer) async {
    final db = await _database.database;
    await db.insert('sync_peers', {
      'device_id': peer.deviceId,
      'device_name': peer.deviceName,
      'platform': peer.platform,
      'public_key': peer.publicKeyBase64,
      'last_host': peer.lastHost,
      'last_port': peer.lastPort,
      'last_sync_at_ms': peer.lastSyncAtMs,
      'trusted_at_ms': peer.trustedAtMs,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<void> updatePeerLastSync(
    String deviceId,
    int lastSyncAtMs, {
    String? host,
    int? port,
  }) async {
    final db = await _database.database;
    await db.update(
      'sync_peers',
      {
        'last_sync_at_ms': lastSyncAtMs,
        'last_host': ?host,
        'last_port': ?port,
      },
      where: 'device_id = ?',
      whereArgs: [deviceId],
    );
  }

  @override
  Future<void> removeTrustedPeer(String deviceId) async {
    final db = await _database.database;
    await db.delete(
      'sync_peers',
      where: 'device_id = ?',
      whereArgs: [deviceId],
    );
  }

  @override
  Future<LanSyncIdentity> loadOrCreateSyncIdentity(
    Uint8List dek, {
    String? defaultDeviceName,
  }) async {
    final existing = await _loadEncryptedSetting('lan_sync_identity', dek);
    if (existing != null) {
      try {
        return LanSyncIdentity.fromJson(existing);
      } catch (_) {
        // Corrupted payload: regenerate below.
      }
    }
    final identity = await _syncCrypto.generateIdentity(
      deviceId: _uuid.v4(),
      deviceName: defaultDeviceName ?? defaultLanDeviceName(),
    );
    await _saveEncryptedSetting('lan_sync_identity', identity.toJson(), dek);
    return identity;
  }

  @override
  Future<void> updateLocalDeviceName(String name, Uint8List dek) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    final identity = await loadOrCreateSyncIdentity(dek);
    final updated = identity.copyWith(deviceName: trimmed);
    await _saveEncryptedSetting('lan_sync_identity', updated.toJson(), dek);
  }

  @override
  Future<void> applySyncChanges({
    required Uint8List dek,
    required List<VaultEntry> upserts,
    required List<SyncTombstone> deletions,
    required List<String> replaceIdsWithoutTombstone,
  }) async {
    final preparedRows = await Future.wait(
      upserts.map(
        (entry) => _buildEncryptedEntryRow(
          entry,
          dek,
          preserveUpdatedAt: true,
        ),
      ),
    );
    final db = await _database.database;
    await db.transaction((txn) async {
      for (final removeId in replaceIdsWithoutTombstone) {
        await txn.delete(
          'encrypted_entries',
          where: 'id = ?',
          whereArgs: [removeId],
        );
        await txn.delete(
          'sync_tombstones',
          where: 'entry_id = ?',
          whereArgs: [removeId],
        );
      }
      for (final del in deletions) {
        await txn.delete(
          'encrypted_entries',
          where: 'id = ?',
          whereArgs: [del.entryId],
        );
        await txn.insert('sync_tombstones', {
          'entry_id': del.entryId,
          'deleted_at_ms': del.deletedAtMs,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final row in preparedRows) {
        await txn.delete(
          'sync_tombstones',
          where: 'entry_id = ?',
          whereArgs: [row['id']],
        );
        await txn.insert(
          'encrypted_entries',
          row,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  TrustedSyncPeer _peerFromRow(Map<String, Object?> row) {
    return TrustedSyncPeer(
      deviceId: row['device_id'] as String,
      deviceName: row['device_name'] as String,
      platform: row['platform'] as String,
      publicKeyBase64: row['public_key'] as String,
      lastHost: row['last_host'] as String?,
      lastPort: (row['last_port'] as num?)?.toInt(),
      lastSyncAtMs: (row['last_sync_at_ms'] as num?)?.toInt() ?? 0,
      trustedAtMs: (row['trusted_at_ms'] as num).toInt(),
    );
  }

  VaultEntry newEntry({
    required String siteName,
    required String username,
    required String password,
    required String website,
    required String notes,
    required String category,
    required bool isFavorite,
    TotpConfig? totp,
  }) {
    final now = DateTime.now();
    return VaultEntry(
      id: _uuid.v4(),
      siteName: siteName,
      username: username,
      password: password,
      website: website,
      notes: notes,
      category: category,
      isFavorite: isFavorite,
      strengthScore: evaluatePassword(password).score,
      createdAt: now,
      updatedAt: now,
      totp: totp,
    );
  }

  Future<Map<String, String>> metadata() async {
    final db = await _database.database;
    final rows = await db.query('vault_metadata');
    return {
      for (final row in rows) row['key'] as String: row['value'] as String,
    };
  }

  static const _headerSettingKeys = {'biometric_enabled', 'auto_lock_seconds'};

  Future<String?> setting(String key) async {
    if (_useHeaderFlow && _headerSettingKeys.contains(key)) {
      final header = await _headerStore.read();
      if (header != null) {
        return switch (key) {
          'biometric_enabled' => header.biometricEnabled ? 'true' : 'false',
          'auto_lock_seconds' => header.autoLockSeconds.toString(),
          _ => null,
        };
      }
      if (!_database.isOpen) {
        if (!await _database.hasDatabaseFile()) return null;
        final legacyKey = await _database.readLegacyStoredKey();
        if (legacyKey == null || legacyKey.isEmpty) return null;
        try {
          await _database.openWithKey(legacyKey);
          return await _readDbSetting(key);
        } finally {
          await _database.close();
        }
      }
    }
    return _readDbSetting(key);
  }

  Future<String?> _readDbSetting(String key) async {
    final db = await _database.database;
    final rows = await db.query(
      'app_settings',
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.single['value'] as String;
  }

  Future<void> setSetting(String key, String value) async {
    if (_useHeaderFlow && _headerSettingKeys.contains(key)) {
      final header = await _headerStore.read();
      if (header != null) {
        final updated = switch (key) {
          'biometric_enabled' => header.copyWith(
            biometricEnabled: value == 'true',
          ),
          'auto_lock_seconds' => header.copyWith(
            autoLockSeconds: int.tryParse(value) ?? header.autoLockSeconds,
          ),
          _ => header,
        };
        await _headerStore.write(updated);
      }
      if (_database.isOpen) {
        await _writeDbSetting(key, value);
      }
      return;
    }
    await _writeDbSetting(key, value);
  }

  Future<void> _writeDbSetting(String key, String value) async {
    final db = await _database.database;
    await db.insert('app_settings', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Save WebDAV config encrypted with DEK into app_settings
  Future<void> saveWebDavConfig(WebDavConfig config, Uint8List dek) async {
    await _saveEncryptedSetting(
      'webdav_config',
      config.toMap().cast<String, Object?>(),
      dek,
    );
  }

  /// Load WebDAV config from app_settings, decrypting with DEK
  Future<WebDavConfig?> loadWebDavConfig(Uint8List dek) async {
    final data = await _loadEncryptedSetting('webdav_config', dek);
    if (data == null) return null;
    try {
      return WebDavConfig.fromMap(data.cast<String, String>());
    } catch (_) {
      return null;
    }
  }

  Future<void> _saveEncryptedSetting(
    String key,
    Map<String, Object?> value,
    Uint8List dek,
  ) async {
    final encrypted = await _crypto.encryptJson(value, dek);
    await setSetting(key, jsonEncode(encrypted.toJson()));
  }

  Future<Map<String, Object?>?> _loadEncryptedSetting(
    String key,
    Uint8List dek,
  ) async {
    final raw = await setting(key);
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw) as Map<String, Object?>;
      final payload = EncryptedPayload(
        nonce: json['nonce'] as String,
        cipherText: json['cipherText'] as String,
        mac: json['mac'] as String,
      );
      return await _crypto.decryptJson(payload, dek);
    } catch (_) {
      return null;
    }
  }

  /// Clear WebDAV config from app_settings
  Future<void> clearWebDavConfig() async {
    final db = await _database.database;
    await db.delete('app_settings', where: 'key = ?', whereArgs: ['webdav_config']);
  }

  /// 导出保险库（v2 加密格式）：解密所有条目 → 整体加密为单一密文
  /// 导出 JSON 中不含任何明文用户数据，所有条目信息均由 DEK 加密保护
  /// 仅暴露 KDF 参数和密钥包裹材料（用于导入时重新派生密钥）
  Future<String> exportVault(Uint8List dek) async {
    final db = await _database.database;

    // 读取 KDF 参数与 DEK 包裹材料（v2 优先从 vault_header.json 读取，确保与主密码一致）
    final header = _useHeaderFlow ? await _headerStore.read() : null;
    final vaultMeta = header == null ? await metadata() : const <String, String>{};

    // 解密所有条目为完整明文
    final entryRows = await db.query('encrypted_entries');
    final entries = await Future.wait(
      entryRows.map((row) => _entryFromRow(row, dek)),
    );

    // 仅保留与安全无关的用户偏好设置（排除生物识别等设备相关设置）
    final autoLockSeconds = await setting('auto_lock_seconds');

    // 构建明文 payload：条目 + 设置 + 导出时间
    final payloadMap = <String, Object?>{
      'entries': entries
          .map((e) => {
                'id': e.id,
                'siteName': e.siteName,
                'username': e.username,
                'password': e.password,
                'website': e.website,
                'notes': e.notes,
                'category': e.category,
                'isFavorite': e.isFavorite,
                'strengthScore': e.strengthScore,
                'createdAt': e.createdAt.toIso8601String(),
                'updatedAt': e.updatedAt.toIso8601String(),
                'totp': ?e.totp?.toJson(),
              })
          .toList(),
      'settings': {
        if (autoLockSeconds != null) 'auto_lock_seconds': autoLockSeconds,
      },
      'exportedAt': DateTime.now().toIso8601String(),
    };

    // 使用 DEK 加密整个 payload
    final encryptedPayload = await _crypto.encryptJson(payloadMap, dek);

    // 组装导出 JSON：KDF 参数 + 密钥包裹材料 + 加密 payload（无明文用户数据，且不导出本地 DB 密钥）
    final exportData = {
      'format': 'secure-vault-export-v2',
      'kdf': header?.kdf ?? vaultMeta['kdf'] ?? 'PBKDF2-HMAC-SHA256',
      'kdf_iterations':
          header?.kdfIterations ??
          int.tryParse(vaultMeta['kdf_iterations'] ?? '') ??
          VaultCryptoService.kdfIterations,
      'kdf_salt': header?.kdfSalt ?? vaultMeta['kdf_salt'],
      'wrapped_dek_nonce':
          header?.wrappedDek.nonce ?? vaultMeta['wrapped_dek_nonce'],
      'wrapped_dek_cipher_text':
          header?.wrappedDek.cipherText ??
          vaultMeta['wrapped_dek_cipher_text'],
      'wrapped_dek_mac': header?.wrappedDek.mac ?? vaultMeta['wrapped_dek_mac'],
      'payload': {
        'nonce': encryptedPayload.nonce,
        'cipherText': encryptedPayload.cipherText,
        'mac': encryptedPayload.mac,
      },
    };

    return const JsonEncoder.withIndent('  ').convert(exportData);
  }

  /// 导入保险库（v2 加密格式）：仅覆盖密码条目，不修改设置和密钥
  /// 使用备份主密码解密 → 用当前 DEK 重新加密 → 覆盖现有密码条目
  Future<void> importVault(
    String rawJson,
    String masterPassword,
    Uint8List currentDek,
  ) async {
    final data = (jsonDecode(rawJson) as Map).cast<String, Object?>();
    if (data['format'] != 'secure-vault-export-v2') {
      throw const VaultAuthException(VaultErrorCode.unsupportedBackupFormat);
    }

    // 从导出数据中提取 KDF 参数，派生备份的 KEK
    final salt = base64Decode(data['kdf_salt'] as String);
    final iterations =
        (data['kdf_iterations'] as num?)?.toInt() ??
        VaultCryptoService.kdfIterations;
    final kek = await _crypto.deriveKey(
      masterPassword,
      Uint8List.fromList(salt),
      iterations: iterations,
    );

    // 用备份的 KEK 解包备份的 DEK（密码错误时 MAC 校验失败抛异常）
    Uint8List backupDek;
    try {
      backupDek = await _crypto.unwrapDek(
        EncryptedPayload(
          nonce: data['wrapped_dek_nonce'] as String,
          cipherText: data['wrapped_dek_cipher_text'] as String,
          mac: data['wrapped_dek_mac'] as String,
        ),
        kek,
      );
    } on SecretBoxAuthenticationError {
      throw const VaultAuthException(VaultErrorCode.incorrectPassword);
    }

    // 用备份的 DEK 解密 payload，获取明文条目
    final payloadData =
        (data['payload'] as Map).cast<String, Object?>();
    final payload = await _crypto.decryptJson(
      EncryptedPayload(
        nonce: payloadData['nonce'] as String,
        cipherText: payloadData['cipherText'] as String,
        mac: payloadData['mac'] as String,
      ),
      backupDek,
    );

    // 仅清空密码条目表，保留 vault 元数据和用户设置不变
    final db = await _database.database;
    await db.delete('encrypted_entries');

    // 将备份条目用当前 DEK 重新加密后逐条存入
    final entries =
        (payload['entries'] as List).cast<Map<String, Object?>>();
    for (final entryMap in entries) {
      final entry = VaultEntry(
        id: entryMap['id'] as String,
        siteName: entryMap['siteName'] as String,
        username: entryMap['username'] as String? ?? '',
        password: entryMap['password'] as String? ?? '',
        website: entryMap['website'] as String? ?? '',
        notes: entryMap['notes'] as String? ?? '',
        category: entryMap['category'] as String? ?? '',
        isFavorite: entryMap['isFavorite'] as bool? ?? false,
        strengthScore: entryMap['strengthScore'] as int? ?? 0,
        createdAt: DateTime.parse(entryMap['createdAt'] as String),
        updatedAt: DateTime.parse(entryMap['updatedAt'] as String),
        totp: _parseTotpFromPayload(entryMap['totp']),
      );
      await saveEntry(entry, currentDek);
    }
  }

  /// 合并导入（v2 加密格式）：用备份主密码解密，将不重复的条目添加到现有数据库
  /// 判断重复的依据：site_name + username 完全相同则跳过
  /// 返回 (added, skipped) 数量
  Future<({int added, int skipped})> mergeImportVault(
    String rawJson,
    String masterPassword,
    Uint8List currentDek,
  ) async {
    final data = (jsonDecode(rawJson) as Map).cast<String, Object?>();
    if (data['format'] != 'secure-vault-export-v2') {
      throw const VaultAuthException(VaultErrorCode.unsupportedBackupFormat);
    }

    // 从导出数据中提取 KDF 参数，派生备份的 KEK
    final salt = base64Decode(data['kdf_salt'] as String);
    final iterations =
        (data['kdf_iterations'] as num?)?.toInt() ??
        VaultCryptoService.kdfIterations;
    final kek = await _crypto.deriveKey(
      masterPassword,
      Uint8List.fromList(salt),
      iterations: iterations,
    );

    // 用备份的 KEK 解包备份的 DEK（密码错误时 MAC 校验失败抛异常）
    Uint8List backupDek;
    try {
      backupDek = await _crypto.unwrapDek(
        EncryptedPayload(
          nonce: data['wrapped_dek_nonce'] as String,
          cipherText: data['wrapped_dek_cipher_text'] as String,
          mac: data['wrapped_dek_mac'] as String,
        ),
        kek,
      );
    } on SecretBoxAuthenticationError {
      throw const VaultAuthException(VaultErrorCode.incorrectPassword);
    }

    // 用备份的 DEK 解密 payload
    final payloadData =
        (data['payload'] as Map).cast<String, Object?>();
    final payload = await _crypto.decryptJson(
      EncryptedPayload(
        nonce: payloadData['nonce'] as String,
        cipherText: payloadData['cipherText'] as String,
        mac: payloadData['mac'] as String,
      ),
      backupDek,
    );

    // 获取当前数据库中所有条目的 site_name + username 用于判断重复
    final db = await _database.database;
    final existingRows = await db.query(
      'encrypted_entries',
      columns: ['id', 'site_name', 'nonce', 'cipher_text', 'mac'],
    );

    // 解密现有条目获取 username，构建去重集合
    final existingKeys = <String>{};
    for (final row in existingRows) {
      final siteName = row['site_name'] as String;
      final decrypted = await _crypto.decryptJson(
        EncryptedPayload(
          nonce: row['nonce'] as String? ?? '',
          cipherText: row['cipher_text'] as String? ?? '',
          mac: row['mac'] as String? ?? '',
        ),
        currentDek,
      );
      final username = decrypted['username'] as String? ?? '';
      existingKeys.add('$siteName\x00$username');
    }

    // 逐条检查备份条目，不重复则用当前 DEK 加密后存入
    final entries =
        (payload['entries'] as List).cast<Map<String, Object?>>();
    int added = 0;
    int skipped = 0;

    for (final entryMap in entries) {
      final siteName = entryMap['siteName'] as String;
      final username = entryMap['username'] as String? ?? '';
      final key = '$siteName\x00$username';

      if (existingKeys.contains(key)) {
        skipped++;
        continue;
      }

      final entry = VaultEntry(
        id: const Uuid().v4(), // 生成新 ID 避免冲突
        siteName: siteName,
        username: username,
        password: entryMap['password'] as String? ?? '',
        website: entryMap['website'] as String? ?? '',
        notes: entryMap['notes'] as String? ?? '',
        category: entryMap['category'] as String? ?? '',
        isFavorite: entryMap['isFavorite'] as bool? ?? false,
        strengthScore: entryMap['strengthScore'] as int? ?? 0,
        createdAt: DateTime.parse(entryMap['createdAt'] as String),
        updatedAt: DateTime.parse(entryMap['updatedAt'] as String),
        totp: _parseTotpFromPayload(entryMap['totp']),
      );
      await saveEntry(entry, currentDek);
      existingKeys.add(key); // 防止同一备份内的重复条目
      added++;
    }

    return (added: added, skipped: skipped);
  }

  Future<void> disableBiometrics() async {
    await _biometricKeyStore.clear();
    await setSetting('biometric_enabled', 'false');
  }

  /// 重置保险库（需生物识别确认）：清除所有数据和安全存储中的密钥
  Future<void> resetVaultWithBiometrics({
    required String localizedReason,
  }) async {
    try {
      await _resetBiometricGuard.verifyResetAuthorization(
        localizedReason: localizedReason,
      );
    } on VaultResetBiometricException catch (err) {
      throw VaultAuthException(err.code);
    } on LocalAuthException catch (err) {
      throw VaultAuthException(
        _mapBiometricErrorCode(
          err.code,
          unavailableCode: VaultErrorCode.biometricUnavailableReset,
          canceledCode: VaultErrorCode.biometricCanceledReset,
          defaultCode: VaultErrorCode.biometricFailedReset,
        ),
      );
    }
    await _biometricKeyStore.clear();
    _activeDbKey = null;
    await _database.deleteVaultFiles();
    await _database.deleteLegacyStoredKey();
  }

  Future<void> _setMetadata(Map<String, String> values) async {
    final db = await _database.database;
    final batch = db.batch();
    for (final entry in values.entries) {
      batch.insert('vault_metadata', {
        'key': entry.key,
        'value': entry.value,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
  }

  /// 从数据库行解密出完整的 VaultEntry
  Future<VaultEntry> _entryFromRow(
    Map<String, Object?> row,
    Uint8List dek,
  ) async {
    final payload = await _crypto.decryptJson(
      EncryptedPayload(
        nonce: row['nonce'] as String,
        cipherText: row['cipher_text'] as String,
        mac: row['mac'] as String,
      ),
      dek,
    );
    return VaultEntry(
      id: row['id'] as String,
      siteName: row['site_name'] as String,
      username: payload['username'] as String? ?? '',
      password: payload['password'] as String? ?? '',
      website: payload['website'] as String? ?? '',
      notes: payload['notes'] as String? ?? '',
      category: row['category'] as String,
      isFavorite: row['is_favorite'] == 1,
      strengthScore: row['strength_score'] as int,
      createdAt: DateTime.parse(row['created_at'] as String),
      updatedAt: DateTime.parse(row['updated_at'] as String),
      totp: _parseTotpFromPayload(payload['totp']),
    );
  }

  TotpConfig? _parseTotpFromPayload(Object? raw) {
    if (raw is! Map) return null;
    try {
      return TotpConfig.fromJson(raw.cast<String, Object?>());
    } catch (_) {
      return null;
    }
  }

  String _normalize(String value) => value.trim().toLowerCase();

  Future<bool> _authenticateWithBiometrics({
    required String localizedReason,
    required VaultErrorCode unavailableCode,
    required VaultErrorCode canceledCode,
    required VaultErrorCode defaultCode,
  }) async {
    try {
      // Windows Hello does not support biometricOnly — PIN fallback is always allowed
      return await _localAuth.authenticate(
        localizedReason: localizedReason,
        biometricOnly: !Platform.isWindows,
      );
    } on LocalAuthException catch (err) {
      throw VaultAuthException(
        _mapBiometricErrorCode(
          err.code,
          unavailableCode: unavailableCode,
          canceledCode: canceledCode,
          defaultCode: defaultCode,
        ),
      );
    }
  }

  VaultErrorCode _mapBiometricErrorCode(
    LocalAuthExceptionCode code, {
    required VaultErrorCode unavailableCode,
    required VaultErrorCode canceledCode,
    required VaultErrorCode defaultCode,
  }) {
    return switch (code) {
      LocalAuthExceptionCode.userCanceled ||
      LocalAuthExceptionCode.systemCanceled ||
      LocalAuthExceptionCode.userRequestedFallback ||
      LocalAuthExceptionCode.timeout => canceledCode,
      LocalAuthExceptionCode.noBiometricHardware ||
      LocalAuthExceptionCode.noBiometricsEnrolled ||
      LocalAuthExceptionCode.noCredentialsSet ||
      LocalAuthExceptionCode.biometricHardwareTemporarilyUnavailable ||
      LocalAuthExceptionCode.temporaryLockout ||
      LocalAuthExceptionCode.biometricLockout ||
      LocalAuthExceptionCode.uiUnavailable => unavailableCode,
      _ => defaultCode,
    };
  }

  VaultErrorCode _mapProtectedStorageErrorCode(
    PlatformException error, {
    required VaultErrorCode unavailableCode,
    required VaultErrorCode canceledCode,
    required VaultErrorCode defaultCode,
  }) {
    final raw = [
      error.code,
      error.message,
      '${error.details}',
    ].join(' ').toUpperCase();
    if (raw.contains('BIOMETRIC_UNAVAILABLE') ||
        raw.contains('NO BIOMETRIC') ||
        raw.contains('NO CREDENTIAL') ||
        raw.contains('NO PIN') ||
        raw.contains('ANDROID 9') ||
        raw.contains('TEMPORARILY UNAVAILABLE')) {
      return unavailableCode;
    }
    if (raw.contains('AUTHENTICATION_FAILED') ||
        raw.contains('AUTHENTICATION CANCELED') ||
        raw.contains('USER_CANCELED') ||
        raw.contains('CANCEL')) {
      return canceledCode;
    }
    return defaultCode;
  }
}

class _LocalVaultResetBiometricAuthenticator
    implements VaultResetBiometricAuthenticator {
  _LocalVaultResetBiometricAuthenticator(this._localAuth);

  final LocalAuthentication _localAuth;

  @override
  Future<bool> hasEnrolledBiometrics() async {
    if (!await _localAuth.canCheckBiometrics) return false;
    final biometrics = await _localAuth.getAvailableBiometrics();
    return biometrics.isNotEmpty;
  }

  @override
  Future<bool> authenticateForReset({required String localizedReason}) {
    return _localAuth.authenticate(
      localizedReason: localizedReason,
      biometricOnly: !Platform.isWindows,
    );
  }
}
