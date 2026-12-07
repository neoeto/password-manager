import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:password_manager/core/security/biometric_key_store.dart';
import 'package:password_manager/core/security/password_tools.dart';
import 'package:password_manager/core/security/totp_service.dart';
import 'package:password_manager/core/storage/vault_database.dart';
import 'package:password_manager/features/entries/data/vault_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _InMemorySecretStorage implements VaultSecretStorage {
  final Map<String, String> _values = {};

  @override
  Future<void> delete({
    required String key,
    required VaultSecretScope scope,
  }) async {
    _values.remove('${scope.name}:$key');
  }

  @override
  Future<String?> read({
    required String key,
    required VaultSecretScope scope,
    String? promptTitle,
  }) async {
    return _values['${scope.name}:$key'];
  }

  @override
  Future<void> write({
    required String key,
    required String value,
    required VaultSecretScope scope,
    String? promptTitle,
  }) async {
    _values['${scope.name}:$key'] = value;
  }
}

Future<({VaultRepository repo, Uint8List dek, Database db})>
_createInMemoryVault() async {
  final db = await databaseFactoryFfi.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: 2,
      onCreate: VaultDatabase.createSchema,
      onUpgrade: VaultDatabase.upgradeSchema,
      singleInstance: false,
    ),
  );
  final storage = _InMemorySecretStorage();
  final repo = VaultRepository(
    database: VaultDatabase(database: db, secretStorage: storage),
    secretStorage: storage,
  );
  final dek = await repo.createVault('Master!Password1234');
  return (repo: repo, dek: dek, db: db);
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('TOTP secret is encrypted in SQLite payload and round-trips through export/import', () async {
    final v1 = await _createInMemoryVault();
    addTearDown(() => v1.db.close());

    const totp = TotpConfig(
      secret: 'JBSWY3DPEHPK3PXP',
      algorithm: TotpAlgorithm.sha256,
      digits: 8,
      period: 60,
      issuer: 'GitHub',
      account: 'octocat@github.com',
    );
    final entry = v1.repo.newEntry(
      siteName: 'GitHub',
      username: 'octocat@github.com',
      password: 'Repo!Password1234',
      website: 'https://github.com',
      notes: 'work',
      category: 'Dev',
      isFavorite: true,
      totp: totp,
    );
    await v1.repo.saveEntry(entry, v1.dek);

    // Ensure raw SQLite row does not expose the TOTP secret in plaintext.
    final rawRows = await v1.db.query('encrypted_entries');
    expect(rawRows.length, 1);
    final encodedRow = jsonEncode(rawRows.single);
    expect(encodedRow, isNot(contains('JBSWY3DPEHPK3PXP')));

    // Reading back decrypts TOTP accurately.
    final loaded = await v1.repo.entry(entry.id, v1.dek);
    expect(loaded.totp, totp);

    // Export JSON must not contain plaintext TOTP secret and must import cleanly.
    final exportedJson = await v1.repo.exportVault(v1.dek);
    expect(exportedJson, isNot(contains('JBSWY3DPEHPK3PXP')));

    final v2 = await _createInMemoryVault();
    addTearDown(() => v2.db.close());
    await v2.repo.importVault(exportedJson, 'Master!Password1234', v2.dek);
    final importedEntries = await v2.repo.entries(v2.dek);
    expect(importedEntries.length, 1);
    expect(importedEntries.single.totp, totp);

    // Merge import also preserves TOTP for new entries and skips duplicates.
    final v3 = await _createInMemoryVault();
    addTearDown(() => v3.db.close());
    final mergeResult = await v3.repo.mergeImportVault(
      exportedJson,
      'Master!Password1234',
      v3.dek,
    );
    expect(mergeResult.added, 1);
    expect(mergeResult.skipped, 0);
    final mergedEntries = await v3.repo.entries(v3.dek);
    expect(mergedEntries.single.totp, totp);
  });

  test('v2 backup without totp field imports cleanly as totp == null', () async {
    final v = await _createInMemoryVault();
    addTearDown(() => v.db.close());

    final crypto = VaultCryptoService();
    final dek = crypto.randomBytes(32);
    final salt = crypto.randomBytes(16);
    final kek = await crypto.deriveKey('Legacy!Backup1234', salt);
    final wrappedDek = await crypto.wrapDek(dek, kek);
    final encryptedPayload = await crypto.encryptJson({
      'entries': [
        {
          'id': 'legacy-1',
          'siteName': 'OldSite',
          'username': 'olduser',
          'password': 'Old!Password1234',
          'website': 'https://old.example',
          'notes': '',
          'category': 'General',
          'isFavorite': false,
          'strengthScore': 4,
          'createdAt': '2025-01-01T00:00:00.000Z',
          'updatedAt': '2025-01-01T00:00:00.000Z',
        },
      ],
      'settings': {},
      'exportedAt': '2025-01-02T00:00:00.000Z',
    }, dek);

    final legacyJson = jsonEncode({
      'format': 'secure-vault-export-v2',
      'kdf': 'PBKDF2-HMAC-SHA256',
      'kdf_iterations': VaultCryptoService.kdfIterations,
      'kdf_salt': base64Encode(salt),
      'wrapped_dek_nonce': wrappedDek.nonce,
      'wrapped_dek_cipher_text': wrappedDek.cipherText,
      'wrapped_dek_mac': wrappedDek.mac,
      'payload': encryptedPayload.toJson(),
    });

    await v.repo.importVault(legacyJson, 'Legacy!Backup1234', v.dek);
    final restored = await v.repo.entries(v.dek);
    expect(restored.length, 1);
    expect(restored.single.siteName, 'OldSite');
    expect(restored.single.totp, isNull);
  });
}
