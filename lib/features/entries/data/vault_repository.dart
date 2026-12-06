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
import '../../../core/security/vault_error_code.dart';
import '../../../core/security/vault_reset_biometric_guard.dart';
import '../../../core/storage/vault_database.dart';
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
    VaultCryptoService? crypto,
    VaultSecretStorage? secretStorage,
    BiometricVaultKeyStore? biometricKeyStore,
    LocalAuthentication? localAuth,
    VaultResetBiometricAuthenticator? resetBiometricAuthenticator,
    LanSyncCrypto? syncCrypto,
  }) : _database = database ??
           VaultDatabase(
             secretStorage:
                 secretStorage ?? createPlatformSecretStorage(),
           ),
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
  final VaultCryptoService _crypto;
  final BiometricVaultKeyStore _biometricKeyStore;
  final LocalAuthentication _localAuth;
  final VaultResetBiometricAuthenticator? _resetBiometricAuthenticator;
  final LanSyncCrypto _syncCrypto;
  final _uuid = const Uuid();

  VaultResetBiometricGuard get _resetBiometricGuard => VaultResetBiometricGuard(
    _resetBiometricAuthenticator ??
        _LocalVaultResetBiometricAuthenticator(_localAuth),
  );

  Future<bool> hasVault() async {
    final db = await _database.database;
    final rows = await db.query(
      'vault_metadata',
      where: 'key = ?',
      whereArgs: ['wrapped_dek_cipher_text'],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  /// 创建新保险库：生成随机 DEK → 派生 KEK → 用 KEK 包裹 DEK → 写入元数据
  Future<Uint8List> createVault(String masterPassword) async {
    final strength = evaluatePassword(masterPassword);
    if (!strength.isAcceptable) {
      throw const VaultAuthException(VaultErrorCode.passwordTooWeak);
    }
    await _biometricKeyStore.clear();
    await _database.clearAll();
    final dek = _crypto.randomBytes(32);
    final salt = _crypto.randomBytes(16);
    final kek = await _crypto.deriveKey(masterPassword, salt);
    final wrapped = await _crypto.wrapDek(dek, kek);
    await _setMetadata({
      'schema_version': '1',
      'kdf': 'PBKDF2-HMAC-SHA256',
      'kdf_iterations': VaultCryptoService.kdfIterations.toString(),
      'kdf_salt': base64Encode(salt),
      'wrapped_dek_nonce': wrapped.nonce,
      'wrapped_dek_cipher_text': wrapped.cipherText,
      'wrapped_dek_mac': wrapped.mac,
      'created_at': DateTime.now().toIso8601String(),
    });
    await setSetting('biometric_enabled', 'false');
    await setSetting('auto_lock_seconds', '300');
    return dek;
  }

  /// 使用主密码解锁：读取 KDF 参数 → 派生 KEK → 解包 DEK
  /// 密码错误时 AES-GCM MAC 校验失败，抛出 incorrectPassword 异常
  Future<Uint8List> unlockWithMasterPassword(String masterPassword) async {
    final vaultMetadata = await metadata();
    if (vaultMetadata.isEmpty) {
      throw const VaultAuthException(VaultErrorCode.vaultNotFound);
    }
    final salt = base64Decode(vaultMetadata['kdf_salt']!);
    final kek = await _crypto.deriveKey(
      masterPassword,
      Uint8List.fromList(salt),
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

  /// 修改主密码：验证旧密码 → 生成新盐 → 派生新 KEK → 重新包裹 DEK
  /// DEK 不变，已加密的条目无需重新加密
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
    final wrapped = await _crypto.wrapDek(dek, kek);
    await _setMetadata({
      'kdf_salt': base64Encode(salt),
      'wrapped_dek_nonce': wrapped.nonce,
      'wrapped_dek_cipher_text': wrapped.cipherText,
      'wrapped_dek_mac': wrapped.mac,
    });
  }

  /// 开启生物识别解锁：认证通过后将 DEK 存入生物识别保护的安全存储
  /// macOS 未签名构建使用文件级存储，无法提供硬件级生物识别保护，因此禁止开启
  Future<bool> enableBiometrics(
    Uint8List dek, {
    required String localizedReason,
  }) async {
    if (!isBiometricSecurelySupported()) {
      throw const VaultAuthException(VaultErrorCode.biometricNotAvailable);
    }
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
    try {
      await _biometricKeyStore.clear();
      await _biometricKeyStore.storeDek(dek, promptTitle: localizedReason);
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

  /// 生物识别解锁：先验证生物识别 → 再从安全存储读取 DEK（跳过 KDF 派生）
  Future<Uint8List?> unlockWithBiometrics({
    required String localizedReason,
  }) async {
    if (await setting('biometric_enabled') != 'true') return null;
    final ok = await _authenticateWithBiometrics(
      localizedReason: localizedReason,
      unavailableCode: VaultErrorCode.biometricUnavailableUnlock,
      canceledCode: VaultErrorCode.biometricCanceledUnlock,
      defaultCode: VaultErrorCode.biometricFailedUnlock,
    );
    if (!ok) return null;
    try {
      final dek = await _biometricKeyStore.readDek(
        promptTitle: localizedReason,
      );
      if (dek != null) return dek;
    } on PlatformException catch (err) {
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
    );
  }

  Future<Map<String, String>> metadata() async {
    final db = await _database.database;
    final rows = await db.query('vault_metadata');
    return {
      for (final row in rows) row['key'] as String: row['value'] as String,
    };
  }

  Future<String?> setting(String key) async {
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

    // 读取 vault 元数据（KDF 参数、加密密钥材料）
    final vaultMeta = await metadata();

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
              })
          .toList(),
      'settings': {
        if (autoLockSeconds != null) 'auto_lock_seconds': autoLockSeconds,
      },
      'exportedAt': DateTime.now().toIso8601String(),
    };

    // 使用 DEK 加密整个 payload
    final encryptedPayload = await _crypto.encryptJson(payloadMap, dek);

    // 组装导出 JSON：KDF 参数 + 密钥包裹材料 + 加密 payload（无明文用户数据）
    final exportData = {
      'format': 'secure-vault-export-v2',
      'kdf': vaultMeta['kdf'] ?? 'PBKDF2-HMAC-SHA256',
      'kdf_iterations':
          int.tryParse(vaultMeta['kdf_iterations'] ?? '') ??
          VaultCryptoService.kdfIterations,
      'kdf_salt': vaultMeta['kdf_salt'],
      'wrapped_dek_nonce': vaultMeta['wrapped_dek_nonce'],
      'wrapped_dek_cipher_text': vaultMeta['wrapped_dek_cipher_text'],
      'wrapped_dek_mac': vaultMeta['wrapped_dek_mac'],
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
    final kek = await _crypto.deriveKey(
      masterPassword,
      Uint8List.fromList(salt),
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
    final kek = await _crypto.deriveKey(
      masterPassword,
      Uint8List.fromList(salt),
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
    await _database.clearAll();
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
    );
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
