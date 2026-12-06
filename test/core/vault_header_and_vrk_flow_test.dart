import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:path/path.dart' as p;
import 'package:password_manager/core/security/biometric_key_store.dart';
import 'package:password_manager/core/security/macos_file_secret_storage.dart';
import 'package:password_manager/core/security/password_tools.dart';
import 'package:password_manager/core/security/vault_error_code.dart';
import 'package:password_manager/core/security/vault_reset_biometric_guard.dart';
import 'package:password_manager/core/storage/vault_database.dart';
import 'package:password_manager/features/entries/data/vault_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });

  group('Option 1: vault_header.json + master-password-keyed database', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('neopass_opt1_');
    });

    tearDown(() async {
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    test(
      'creates, locks, unlocks, rotates master password, and exports without writing DB key to secret storage',
      () async {
        final openedKeys = <String>[];
        final noWriteStorage = _ReadDeleteOnlyStorage();
        final vaultDb = VaultDatabase(
          secretStorage: noWriteStorage,
          isWindowsOverride: false,
          legacyDatabasesPathProvider: () async => tempDir.path,
          customDatabaseOpener: (path, dbKey) async {
            openedKeys.add(dbKey);
            return databaseFactoryFfi.openDatabase(
              path,
              options: OpenDatabaseOptions(
                version: 2,
                onCreate: VaultDatabase.createSchema,
                onUpgrade: VaultDatabase.upgradeSchema,
                singleInstance: false,
              ),
            );
          },
        );
        final repo = VaultRepository(
          database: vaultDb,
          secretStorage: noWriteStorage,
          biometricKeyStore: BiometricVaultKeyStore(noWriteStorage),
        );

        expect(await repo.hasVault(), isFalse);

        // 1. Create vault — never writes to VaultSecretStorage
        final dek = await repo.createVault('Master!Password1234');
        expect(openedKeys.length, 1);
        final initialDbKey = openedKeys.single;
        expect(initialDbKey.length, 64);

        final headerFile = File(p.join(tempDir.path, 'vault_header.json'));
        expect(headerFile.existsSync(), isTrue);
        final headerText = await headerFile.readAsString();
        expect(headerText, isNot(contains(initialDbKey)));
        expect(headerText, isNot(contains('Master!Password1234')));

        await repo.saveEntry(
          repo.newEntry(
            siteName: 'GitHub',
            username: 'octocat',
            password: 'GitHub!Secret999',
            website: 'https://github.com',
            notes: 'work',
            category: 'Work',
            isFavorite: true,
          ),
          dek,
        );
        await repo.setSetting('auto_lock_seconds', '900');

        // 2. Lock vault — DB closes, header readable without opening DB
        await repo.lock();
        expect(vaultDb.isOpen, isFalse);

        expect(await repo.hasVault(), isTrue);
        expect(await repo.setting('auto_lock_seconds'), '900');
        expect(await repo.setting('biometric_enabled'), 'false');
        expect(vaultDb.isOpen, isFalse);

        // 3. Wrong master password fails before touching SQLite
        await expectLater(
          () => repo.unlockWithMasterPassword('Wrong!Password9999'),
          throwsA(
            isA<VaultAuthException>().having(
              (e) => e.code,
              'code',
              VaultErrorCode.incorrectPassword,
            ),
          ),
        );
        expect(vaultDb.isOpen, isFalse);
        expect(openedKeys.length, 1);

        // 4. Correct master password unwraps same dbKey & DEK and reads entries
        final unlockedDek = await repo.unlockWithMasterPassword(
          'Master!Password1234',
        );
        expect(unlockedDek, dek);
        expect(vaultDb.isOpen, isTrue);
        expect(openedKeys.last, initialDbKey);

        final entries = await repo.entries(unlockedDek);
        expect(entries.length, 1);
        expect(entries.single.siteName, 'GitHub');
        expect(entries.single.password, 'GitHub!Secret999');

        // 5. Rotate master password — dbKey unchanged, old password rejected
        await repo.changeMasterPassword(
          currentPassword: 'Master!Password1234',
          newPassword: 'Rotated!Password5678',
        );
        await repo.lock();

        await expectLater(
          () => repo.unlockWithMasterPassword('Master!Password1234'),
          throwsA(
            isA<VaultAuthException>().having(
              (e) => e.code,
              'code',
              VaultErrorCode.incorrectPassword,
            ),
          ),
        );

        final rotatedDek = await repo.unlockWithMasterPassword(
          'Rotated!Password5678',
        );
        expect(rotatedDek, dek);
        expect(openedKeys.last, initialDbKey);

        // 6. Export v2 uses rotated wrapped_dek and does NOT include dbKey
        final exportJson = await repo.exportVault(rotatedDek);
        expect(exportJson, isNot(contains(initialDbKey)));
        expect(exportJson, isNot(contains('wrapped_db_key')));
        expect(exportJson, isNot(contains('GitHub!Secret999')));

        // Import round-trip with the new master password works
        await repo.importVault(exportJson, 'Rotated!Password5678', rotatedDek);
        final afterImport = await repo.entries(rotatedDek);
        expect(afterImport.length, 1);
        expect(afterImport.single.password, 'GitHub!Secret999');

        await repo.lock();
      },
    );

    test(
      'biometric unlock stores and restores both DEK and dbKey to open locked DB without master password',
      () async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        final storage = _MemoryVaultSecretStorage();
        final openedKeys = <String>[];
        final vaultDb = VaultDatabase(
          secretStorage: storage,
          isWindowsOverride: false,
          legacyDatabasesPathProvider: () async => tempDir.path,
          customDatabaseOpener: (path, dbKey) async {
            openedKeys.add(dbKey);
            return databaseFactoryFfi.openDatabase(
              path,
              options: OpenDatabaseOptions(
                version: 2,
                onCreate: VaultDatabase.createSchema,
                onUpgrade: VaultDatabase.upgradeSchema,
                singleInstance: false,
              ),
            );
          },
        );
        final repo = VaultRepository(
          database: vaultDb,
          secretStorage: storage,
          biometricKeyStore: BiometricVaultKeyStore(storage),
          localAuth: _AlwaysApproveLocalAuth(),
        );

        final dek = await repo.createVault('BioVault!Password1234');
        final expectedDbKey = openedKeys.single;
        await repo.saveEntry(
          repo.newEntry(
            siteName: 'Cloudflare',
            username: 'admin',
            password: 'CF!SecretPassword',
            website: 'https://dash.cloudflare.com',
            notes: '',
            category: 'Work',
            isFavorite: false,
          ),
          dek,
        );

        final enabled = await repo.enableBiometrics(
          dek,
          localizedReason: 'Enable biometrics',
        );
        expect(enabled, isTrue);

        // Standard scope must NEVER receive vault_db_encryption_key
        expect(
          storage.standardValues.containsKey(
            VaultDatabase.legacyDbEncryptionKeyId,
          ),
          isFalse,
        );

        await repo.lock();
        expect(vaultDb.isOpen, isFalse);

        // Unlock with biometrics alone (even if master password were forgotten)
        final bioDek = await repo.unlockWithBiometrics(
          localizedReason: 'Unlock NeoPass',
        );
        expect(bioDek, dek);
        expect(vaultDb.isOpen, isTrue);
        expect(openedKeys.last, expectedDbKey);

        final entries = await repo.entries(bioDek!);
        expect(entries.single.password, 'CF!SecretPassword');

        await repo.lock();
      },
    );

    test(
      'migrates legacy macOS hostname-encrypted vault on first master password unlock, rekeys DB, and deletes legacy files',
      () async {
        final supportDir = Directory(p.join(tempDir.path, 'app_support'));
        await supportDir.create(recursive: true);

        const legacyHostname = 'old-macbook.local';
        const legacyDbKey =
            '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
        const masterPassword = 'Legacy!Password1234';

        // Seed legacy macOS secure_store.enc & secure_store.meta
        await _writeLegacyMacOsStore(
          supportDir: supportDir,
          hostname: legacyHostname,
          values: {VaultDatabase.legacyDbEncryptionKeyId: legacyDbKey},
        );

        // Seed legacy v1 SQLite database (no vault_header.json yet)
        final crypto = VaultCryptoService();
        final legacyDek = crypto.randomBytes(32);
        final salt = crypto.randomBytes(16);
        final kek = await crypto.deriveKey(masterPassword, salt);
        final wrappedDek = await crypto.wrapDek(legacyDek, kek);
        final encryptedEntry = await crypto.encryptJson({
          'username': 'neo',
          'password': 'LegacyEntry!Password',
          'website': 'https://example.com',
          'notes': 'migrated',
        }, legacyDek);

        final dbPath = p.join(tempDir.path, VaultDatabase.databaseFileName);
        final seedDb = await databaseFactoryFfi.openDatabase(
          dbPath,
          options: OpenDatabaseOptions(
            version: 2,
            onCreate: VaultDatabase.createSchema,
            onUpgrade: VaultDatabase.upgradeSchema,
            singleInstance: false,
          ),
        );
        await seedDb.insert('vault_metadata', {
          'key': 'kdf',
          'value': 'PBKDF2-HMAC-SHA256',
        });
        await seedDb.insert('vault_metadata', {
          'key': 'kdf_iterations',
          'value': VaultCryptoService.kdfIterations.toString(),
        });
        await seedDb.insert('vault_metadata', {
          'key': 'kdf_salt',
          'value': base64Encode(salt),
        });
        await seedDb.insert('vault_metadata', {
          'key': 'wrapped_dek_nonce',
          'value': wrappedDek.nonce,
        });
        await seedDb.insert('vault_metadata', {
          'key': 'wrapped_dek_cipher_text',
          'value': wrappedDek.cipherText,
        });
        await seedDb.insert('vault_metadata', {
          'key': 'wrapped_dek_mac',
          'value': wrappedDek.mac,
        });
        await seedDb.insert('app_settings', {
          'key': 'auto_lock_seconds',
          'value': '60',
        });
        await seedDb.insert('encrypted_entries', {
          'id': 'legacy-entry-1',
          'site_name': 'LegacySite',
          'normalized_site_name': 'legacysite',
          'category': 'General',
          'is_favorite': 1,
          'strength_score': 4,
          'created_at': '2025-01-01T00:00:00.000Z',
          'updated_at': '2025-01-01T00:00:00.000Z',
          'nonce': encryptedEntry.nonce,
          'cipher_text': encryptedEntry.cipherText,
          'mac': encryptedEntry.mac,
        });
        await seedDb.close();

        var currentHostname = legacyHostname;
        final legacyStorage = MacOsFileSecretStorage(
          supportDirectoryProvider: () async => supportDir,
          hostnameProvider: () => currentHostname,
        );

        final rekeyedKeys = <String>[];
        final openedKeys = <String>[];
        final vaultDb = VaultDatabase(
          secretStorage: legacyStorage,
          isWindowsOverride: false,
          legacyDatabasesPathProvider: () async => tempDir.path,
          customDatabaseOpener: (path, dbKey) async {
            openedKeys.add(dbKey);
            return databaseFactoryFfi.openDatabase(
              path,
              options: OpenDatabaseOptions(
                version: 2,
                onCreate: VaultDatabase.createSchema,
                onUpgrade: VaultDatabase.upgradeSchema,
                singleInstance: false,
              ),
            );
          },
          customRekeyHandler: (db, newDbKey) async {
            rekeyedKeys.add(newDbKey);
          },
        );
        final repo = VaultRepository(
          database: vaultDb,
          secretStorage: legacyStorage,
          biometricKeyStore: BiometricVaultKeyStore(legacyStorage),
        );

        // Detects legacy vault and keeps DB closed afterwards
        expect(await repo.hasVault(), isTrue);
        expect(vaultDb.isOpen, isFalse);

        // Wrong master password does NOT migrate or delete legacy store
        await expectLater(
          () => repo.unlockWithMasterPassword('Wrong!Password1234'),
          throwsA(
            isA<VaultAuthException>().having(
              (e) => e.code,
              'code',
              VaultErrorCode.incorrectPassword,
            ),
          ),
        );
        expect(File(p.join(supportDir.path, 'secure_store.enc')).existsSync(), isTrue);
        expect(File(p.join(tempDir.path, 'vault_header.json')).existsSync(), isFalse);

        // Correct master password migrates to vault_header.json + rekeys DB + removes legacy files
        final migratedDek = await repo.unlockWithMasterPassword(masterPassword);
        expect(migratedDek, legacyDek);
        expect(rekeyedKeys.length, 1);
        expect(rekeyedKeys.single, isNot(legacyDbKey));
        expect(File(p.join(tempDir.path, 'vault_header.json')).existsSync(), isTrue);
        expect(File(p.join(supportDir.path, 'secure_store.enc')).existsSync(), isFalse);
        expect(File(p.join(supportDir.path, 'secure_store.meta')).existsSync(), isFalse);
        expect(await repo.setting('auto_lock_seconds'), '60');

        final entries = await repo.entries(migratedDek);
        expect(entries.single.siteName, 'LegacySite');
        expect(entries.single.password, 'LegacyEntry!Password');

        // Rename Mac hostname completely -> subsequent unlock STILL works seamlessly!
        await repo.lock();
        currentHostname = 'completely-new-hostname.local';

        final unlockedAfterRename = await repo.unlockWithMasterPassword(
          masterPassword,
        );
        expect(unlockedAfterRename, legacyDek);
        expect(openedKeys.last, rekeyedKeys.single);

        await repo.lock();
      },
    );

    test(
      'MacOsFileSecretStorage rejects writes and throws instead of silently wiping on hostname mismatch',
      () async {
        final supportDir = Directory(p.join(tempDir.path, 'macos_legacy'));
        await supportDir.create(recursive: true);

        await _writeLegacyMacOsStore(
          supportDir: supportDir,
          hostname: 'original-host.local',
          values: {'vault_db_encryption_key': 'secret-key'},
        );

        final wrongHostStorage = MacOsFileSecretStorage(
          supportDirectoryProvider: () async => supportDir,
          hostnameProvider: () => 'renamed-host.local',
        );

        await expectLater(
          () => wrongHostStorage.write(
            key: 'k',
            value: 'v',
            scope: VaultSecretScope.standard,
          ),
          throwsA(isA<UnsupportedError>()),
        );

        await expectLater(
          () => wrongHostStorage.read(
            key: 'vault_db_encryption_key',
            scope: VaultSecretScope.standard,
          ),
          throwsA(isA<StateError>()),
        );
        // Legacy files must remain intact on decryption error (not overwritten!)
        expect(File(p.join(supportDir.path, 'secure_store.enc')).existsSync(), isTrue);
      },
    );

    test(
      'resetVaultWithBiometrics deletes vault files cleanly even while locked',
      () async {
        final noWriteStorage = _ReadDeleteOnlyStorage();
        final vaultDb = VaultDatabase(
          secretStorage: noWriteStorage,
          isWindowsOverride: false,
          legacyDatabasesPathProvider: () async => tempDir.path,
          customDatabaseOpener: (path, dbKey) async {
            return databaseFactoryFfi.openDatabase(
              path,
              options: OpenDatabaseOptions(
                version: 2,
                onCreate: VaultDatabase.createSchema,
                onUpgrade: VaultDatabase.upgradeSchema,
                singleInstance: false,
              ),
            );
          },
        );
        final repo = VaultRepository(
          database: vaultDb,
          secretStorage: noWriteStorage,
          biometricKeyStore: BiometricVaultKeyStore(noWriteStorage),
          resetBiometricAuthenticator: _AlwaysApproveResetAuth(),
        );

        await repo.createVault('Master!Password1234');
        await repo.lock();
        expect(vaultDb.isOpen, isFalse);

        await repo.resetVaultWithBiometrics(localizedReason: 'Confirm reset');

        expect(File(p.join(tempDir.path, 'secure_vault.db')).existsSync(), isFalse);
        expect(File(p.join(tempDir.path, 'vault_header.json')).existsSync(), isFalse);
        expect(await repo.hasVault(), isFalse);
      },
    );
  });
}

Future<void> _writeLegacyMacOsStore({
  required Directory supportDir,
  required String hostname,
  required Map<String, String> values,
}) async {
  final pbkdf2 = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: 10000,
    bits: 256,
  );
  final key = await pbkdf2.deriveKey(
    secretKey: SecretKey(utf8.encode(hostname)),
    nonce: utf8.encode('neopass-macos-file-store-salt'),
  );
  final aes = AesGcm.with256bits();
  final box = await aes.encrypt(
    utf8.encode(jsonEncode(values)),
    secretKey: key,
  );
  await File(p.join(supportDir.path, 'secure_store.enc')).writeAsBytes(
    box.cipherText,
  );
  await File(p.join(supportDir.path, 'secure_store.meta')).writeAsString(
    jsonEncode({
      'nonce': base64Encode(box.nonce),
      'mac': base64Encode(box.mac.bytes),
    }),
  );
}

class _ReadDeleteOnlyStorage implements VaultSecretStorage {
  @override
  Future<void> delete({
    required String key,
    required VaultSecretScope scope,
  }) async {}

  @override
  Future<String?> read({
    required String key,
    required VaultSecretScope scope,
    String? promptTitle,
  }) async {
    return null;
  }

  @override
  Future<void> write({
    required String key,
    required String value,
    required VaultSecretScope scope,
    String? promptTitle,
  }) async {
    throw StateError('Unexpected write($key, $scope) in v2 header flow');
  }
}

class _MemoryVaultSecretStorage implements VaultSecretStorage {
  final Map<String, String> standardValues = <String, String>{};
  final Map<String, String> protectedValues = <String, String>{};

  @override
  Future<void> delete({
    required String key,
    required VaultSecretScope scope,
  }) async {
    _map(scope).remove(key);
  }

  @override
  Future<String?> read({
    required String key,
    required VaultSecretScope scope,
    String? promptTitle,
  }) async {
    return _map(scope)[key];
  }

  @override
  Future<void> write({
    required String key,
    required String value,
    required VaultSecretScope scope,
    String? promptTitle,
  }) async {
    _map(scope)[key] = value;
  }

  Map<String, String> _map(VaultSecretScope scope) => switch (scope) {
    VaultSecretScope.standard => standardValues,
    VaultSecretScope.biometricProtected => protectedValues,
  };
}

class _AlwaysApproveLocalAuth extends LocalAuthentication {
  @override
  Future<bool> authenticate({
    required String localizedReason,
    bool biometricOnly = false,
    bool sensitiveTransaction = true,
    bool persistAcrossBackgrounding = false,
    Iterable<dynamic> authMessages = const <dynamic>[],
  }) async {
    return true;
  }

  @override
  Future<bool> get canCheckBiometrics async => true;

  @override
  Future<bool> isDeviceSupported() async => true;
}

class _AlwaysApproveResetAuth implements VaultResetBiometricAuthenticator {
  @override
  Future<bool> authenticateForReset({required String localizedReason}) async =>
      true;

  @override
  Future<bool> hasEnrolledBiometrics() async => true;
}
