import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../../core/security/biometric_key_store.dart';
import '../../../core/security/password_tools.dart';
import '../../../core/security/vault_error_code.dart';
import '../../../core/security/vault_reset_biometric_guard.dart';
import '../../../core/storage/vault_database.dart';
import '../domain/vault_entry.dart';

class VaultAuthException implements Exception {
  const VaultAuthException(this.code);
  final VaultErrorCode code;
  @override
  String toString() => 'VaultAuthException(${code.name})';
}

class VaultRepository {
  VaultRepository({
    VaultDatabase? database,
    VaultCryptoService? crypto,
    VaultSecretStorage? secretStorage,
    BiometricVaultKeyStore? biometricKeyStore,
    LocalAuthentication? localAuth,
    VaultResetBiometricAuthenticator? resetBiometricAuthenticator,
  }) : _database = database ?? VaultDatabase(),
       _crypto = crypto ?? VaultCryptoService(),
       _biometricKeyStore =
           biometricKeyStore ??
           BiometricVaultKeyStore(
             secretStorage ??
                 const FlutterVaultSecretStorage(FlutterSecureStorage()),
             crypto: crypto,
           ),
       _localAuth = localAuth ?? LocalAuthentication(),
       _resetBiometricAuthenticator = resetBiometricAuthenticator;

  final VaultDatabase _database;
  final VaultCryptoService _crypto;
  final BiometricVaultKeyStore _biometricKeyStore;
  final LocalAuthentication _localAuth;
  final VaultResetBiometricAuthenticator? _resetBiometricAuthenticator;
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

  Future<bool> enableBiometrics(
    Uint8List dek, {
    required String localizedReason,
  }) async {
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

    final dek = await _migrateLegacyBiometricUnlock(
      localizedReason: localizedReason,
    );
    if (dek != null) return dek;

    await setSetting('biometric_enabled', 'false');
    return null;
  }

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

  Future<void> saveEntry(VaultEntry entry, Uint8List dek) async {
    final db = await _database.database;
    final encrypted = await _crypto.encryptJson({
      'username': entry.username,
      'password': entry.password,
      'website': entry.website,
      'notes': entry.notes,
    }, dek);
    await db.insert('encrypted_entries', {
      'id': entry.id,
      'site_name': entry.siteName,
      'normalized_site_name': _normalize(entry.siteName),
      'category': entry.category,
      'is_favorite': entry.isFavorite ? 1 : 0,
      'strength_score': entry.strengthScore,
      'created_at': entry.createdAt.toIso8601String(),
      'updated_at': DateTime.now().toIso8601String(),
      'nonce': encrypted.nonce,
      'cipher_text': encrypted.cipherText,
      'mac': encrypted.mac,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> deleteEntry(String id) async {
    final db = await _database.database;
    await db.delete('encrypted_entries', where: 'id = ?', whereArgs: [id]);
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

  Future<String> exportVault() async {
    final db = await _database.database;
    final data = {
      'format': 'secure-vault-export-v1',
      'metadata': await db.query('vault_metadata'),
      'entries': await db.query('encrypted_entries'),
      'settings': await db.query('app_settings'),
      'generatorPreferences': await db.query('generator_preferences'),
    };
    return const JsonEncoder.withIndent('  ').convert(data);
  }

  Future<void> importVault(String rawJson) async {
    final data = (jsonDecode(rawJson) as Map).cast<String, Object?>();
    if (data['format'] != 'secure-vault-export-v1') {
      throw const VaultAuthException(VaultErrorCode.unsupportedBackupFormat);
    }
    final db = await _database.database;
    await db.transaction((txn) async {
      await txn.delete('encrypted_entries');
      await txn.delete('vault_metadata');
      await txn.delete('app_settings');
      for (final row in (data['metadata'] as List).cast<Map>()) {
        await txn.insert('vault_metadata', row.cast<String, Object?>());
      }
      for (final row in (data['entries'] as List).cast<Map>()) {
        await txn.insert('encrypted_entries', row.cast<String, Object?>());
      }
      for (final row in (data['settings'] as List).cast<Map>()) {
        await txn.insert('app_settings', row.cast<String, Object?>());
      }
    });
    await _biometricKeyStore.clear();
    await setSetting('biometric_enabled', 'false');
  }

  Future<void> disableBiometrics() async {
    await _biometricKeyStore.clear();
    await setSetting('biometric_enabled', 'false');
  }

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
      return await _localAuth.authenticate(
        localizedReason: localizedReason,
        biometricOnly: true,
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

  Future<Uint8List?> _migrateLegacyBiometricUnlock({
    required String localizedReason,
  }) async {
    final hasLegacyMaterial = await _biometricKeyStore.hasLegacyMaterial();
    if (!hasLegacyMaterial) return null;
    final ok = await _authenticateWithBiometrics(
      localizedReason: localizedReason,
      unavailableCode: VaultErrorCode.biometricUnavailableUnlock,
      canceledCode: VaultErrorCode.biometricCanceledUnlock,
      defaultCode: VaultErrorCode.biometricFailedUnlock,
    );
    if (!ok) return null;
    try {
      return await _biometricKeyStore.migrateLegacyDek(
        promptTitle: localizedReason,
      );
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
      biometricOnly: true,
    );
  }
}
