import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:path/path.dart' as p;
import 'package:password_manager/core/security/biometric_key_store.dart';
import 'package:password_manager/core/security/platform_secret_storage.dart';
import 'package:password_manager/core/security/vault_error_code.dart';
import 'package:password_manager/core/storage/vault_database.dart';
import 'package:password_manager/features/bootstrap/application/vault_controller.dart';
import 'package:password_manager/features/entries/data/vault_repository.dart';

void main() {
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });

  group('Platform biometric security support', () {
    test('returns false on Windows and macOS, true on iOS and Android', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      expect(isBiometricSecurelySupported(), isFalse);

      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      expect(isBiometricSecurelySupported(), isFalse);

      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      expect(isBiometricSecurelySupported(), isTrue);

      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      expect(isBiometricSecurelySupported(), isTrue);
    });

    test(
      'enableBiometrics rejects Windows without storing DEK',
      () async {
        debugDefaultTargetPlatformOverride = TargetPlatform.windows;
        final storage = _FakeVaultSecretStorage();
        final localAuth = _FakeLocalAuthentication();
        final repository = _FakeVaultRepository(
          biometricKeyStore: BiometricVaultKeyStore(storage),
          localAuth: localAuth,
          settings: {'biometric_enabled': 'false'},
        );
        final dek = Uint8List.fromList(List<int>.generate(32, (i) => i));

        await expectLater(
          () => repository.enableBiometrics(
            dek,
            localizedReason: 'Enable biometric unlock',
          ),
          throwsA(
            isA<VaultAuthException>().having(
              (e) => e.code,
              'code',
              VaultErrorCode.biometricNotAvailable,
            ),
          ),
        );

        expect(localAuth.authenticateCalls, 0);
        expect(storage.protectedValues, isEmpty);
      },
    );

    test(
      'unlockWithBiometrics on Windows refuses unlock and purges legacy DEK',
      () async {
        debugDefaultTargetPlatformOverride = TargetPlatform.windows;
        final storage = _FakeVaultSecretStorage()
          ..protectedValues[BiometricVaultKeyStore.protectedDekKey] =
              'legacy-dek-base64';
        final localAuth = _FakeLocalAuthentication();
        final settings = <String, String>{'biometric_enabled': 'true'};
        final repository = _FakeVaultRepository(
          biometricKeyStore: BiometricVaultKeyStore(storage),
          localAuth: localAuth,
          settings: settings,
        );

        final dek = await repository.unlockWithBiometrics(
          localizedReason: 'Unlock NeoPass',
        );

        expect(dek, isNull);
        expect(localAuth.authenticateCalls, 0);
        expect(storage.protectedValues, isEmpty);
        expect(settings['biometric_enabled'], 'false');
      },
    );

    test(
      'VaultController.initialize purges legacy biometric DEK on Windows',
      () async {
        debugDefaultTargetPlatformOverride = TargetPlatform.windows;
        final storage = _FakeVaultSecretStorage()
          ..protectedValues[BiometricVaultKeyStore.protectedDekKey] =
              'legacy-dek-base64';
        final settings = <String, String>{
          'biometric_enabled': 'true',
          'auto_lock_seconds': '300',
        };
        final repository = _FakeVaultRepository(
          biometricKeyStore: BiometricVaultKeyStore(storage),
          localAuth: _FakeLocalAuthentication(),
          settings: settings,
          vaultExists: true,
        );
        final controller = VaultController(repository);

        await controller.initialize();

        expect(controller.biometricAvailable, isFalse);
        expect(controller.biometricsEnabled, isFalse);
        expect(controller.takeBiometricAutoPromptEligibility(), isFalse);
        expect(storage.protectedValues, isEmpty);
        expect(settings['biometric_enabled'], 'false');
      },
    );
  });

  group('Windows VaultDatabase path and legacy migration', () {
    late Directory tempRoot;
    late Directory supportDir;
    late Directory legacyDir;

    setUp(() async {
      tempRoot = await Directory.systemTemp.createTemp('neopass_win_db_test_');
      supportDir = Directory(p.join(tempRoot.path, 'appdata_support'));
      legacyDir = Directory(
        p.join(tempRoot.path, 'cwd', '.dart_tool', 'sqflite_common_ffi', 'databases'),
      );
    });

    tearDown(() async {
      if (tempRoot.existsSync()) {
        await tempRoot.delete(recursive: true);
      }
    });

    test('resolves Windows database inside application support directory', () async {
      final db = VaultDatabase(
        isWindowsOverride: true,
        windowsSupportDirectoryProvider: () async => supportDir,
        legacyDatabasesPathProvider: () async => legacyDir.path,
      );

      final resolved = await db.resolveDatabasePath();

      expect(
        resolved,
        p.join(supportDir.path, 'databases', VaultDatabase.databaseFileName),
      );
      expect(Directory(p.join(supportDir.path, 'databases')).existsSync(), isTrue);
    });

    test(
      'migrates legacy Windows database and companion files and deletes old copies',
      () async {
        await legacyDir.create(recursive: true);
        final legacyDbFile = File(
          p.join(legacyDir.path, VaultDatabase.databaseFileName),
        );
        final legacyWalFile = File('${legacyDbFile.path}-wal');
        final legacyShmFile = File('${legacyDbFile.path}-shm');
        final legacyJournalFile = File('${legacyDbFile.path}-journal');

        await legacyDbFile.writeAsBytes([1, 2, 3, 4, 5, 6]);
        await legacyWalFile.writeAsBytes([7, 8]);
        await legacyShmFile.writeAsBytes([9, 10]);
        await legacyJournalFile.writeAsBytes([11, 12]);

        final db = VaultDatabase(
          isWindowsOverride: true,
          windowsSupportDirectoryProvider: () async => supportDir,
          legacyDatabasesPathProvider: () async => legacyDir.path,
        );

        final resolved = await db.resolveDatabasePath();
        final targetDbFile = File(resolved);

        expect(targetDbFile.existsSync(), isTrue);
        expect(await targetDbFile.readAsBytes(), [1, 2, 3, 4, 5, 6]);
        expect(await File('$resolved-wal').readAsBytes(), [7, 8]);
        expect(await File('$resolved-shm').readAsBytes(), [9, 10]);
        expect(await File('$resolved-journal').readAsBytes(), [11, 12]);

        expect(legacyDbFile.existsSync(), isFalse);
        expect(legacyWalFile.existsSync(), isFalse);
        expect(legacyShmFile.existsSync(), isFalse);
        expect(legacyJournalFile.existsSync(), isFalse);
      },
    );

    test(
      'does not overwrite existing Windows database in AppData when legacy file exists',
      () async {
        await legacyDir.create(recursive: true);
        final targetDir = Directory(p.join(supportDir.path, 'databases'));
        await targetDir.create(recursive: true);

        final legacyDbFile = File(
          p.join(legacyDir.path, VaultDatabase.databaseFileName),
        );
        final targetDbFile = File(
          p.join(targetDir.path, VaultDatabase.databaseFileName),
        );

        await legacyDbFile.writeAsBytes([1, 1, 1]);
        await targetDbFile.writeAsBytes([9, 9, 9, 9]);

        final db = VaultDatabase(
          isWindowsOverride: true,
          windowsSupportDirectoryProvider: () async => supportDir,
          legacyDatabasesPathProvider: () async => legacyDir.path,
        );

        final resolved = await db.resolveDatabasePath();

        expect(resolved, targetDbFile.path);
        expect(await targetDbFile.readAsBytes(), [9, 9, 9, 9]);
        expect(legacyDbFile.existsSync(), isTrue);
      },
    );

    test('preserves standard databases path on non-Windows platforms', () async {
      final db = VaultDatabase(
        isWindowsOverride: false,
        windowsSupportDirectoryProvider: () async => supportDir,
        legacyDatabasesPathProvider: () async => legacyDir.path,
      );

      final resolved = await db.resolveDatabasePath();

      expect(
        resolved,
        p.join(legacyDir.path, VaultDatabase.databaseFileName),
      );
    });

    test(
      'migrates Windows AppData vault from password_manager to NeoPass and cleans up old files',
      () async {
        final oldAppDatabasesDir = Directory(
          p.join(tempRoot.path, 'com.example', 'password_manager', 'databases'),
        )..createSync(recursive: true);
        final newAppSupportDir = Directory(
          p.join(tempRoot.path, 'com.example', 'NeoPass'),
        );

        final oldDbFile = File(
          p.join(oldAppDatabasesDir.path, VaultDatabase.databaseFileName),
        );
        final oldWalFile = File('${oldDbFile.path}-wal');
        final oldShmFile = File('${oldDbFile.path}-shm');
        final oldHeaderFile = File(
          p.join(oldAppDatabasesDir.path, VaultDatabase.headerFileName),
        );

        await oldDbFile.writeAsBytes([10, 20, 30, 40]);
        await oldWalFile.writeAsBytes([50, 60]);
        await oldShmFile.writeAsBytes([70, 80]);
        await oldHeaderFile.writeAsString('{"schema_version":2}');

        final db = VaultDatabase(
          isWindowsOverride: true,
          windowsSupportDirectoryProvider: () async => newAppSupportDir,
          legacyDatabasesPathProvider: () async => legacyDir.path,
        );

        final resolved = await db.resolveDatabasePath();
        final resolvedHeader = await db.resolveHeaderPath();

        expect(
          resolved,
          p.join(
            newAppSupportDir.path,
            'databases',
            VaultDatabase.databaseFileName,
          ),
        );
        expect(await File(resolved).readAsBytes(), [10, 20, 30, 40]);
        expect(await File('$resolved-wal').readAsBytes(), [50, 60]);
        expect(await File('$resolved-shm').readAsBytes(), [70, 80]);
        expect(
          await File(resolvedHeader).readAsString(),
          '{"schema_version":2}',
        );

        expect(oldDbFile.existsSync(), isFalse);
        expect(oldWalFile.existsSync(), isFalse);
        expect(oldShmFile.existsSync(), isFalse);
        expect(oldHeaderFile.existsSync(), isFalse);
      },
    );

    test(
      'does not overwrite existing NeoPass Windows AppData vault when old password_manager vault exists',
      () async {
        final oldAppDatabasesDir = Directory(
          p.join(tempRoot.path, 'com.example', 'password_manager', 'databases'),
        )..createSync(recursive: true);
        final newAppSupportDir = Directory(
          p.join(tempRoot.path, 'com.example', 'NeoPass'),
        );
        final newAppDatabasesDir = Directory(
          p.join(newAppSupportDir.path, 'databases'),
        )..createSync(recursive: true);

        final oldDbFile = File(
          p.join(oldAppDatabasesDir.path, VaultDatabase.databaseFileName),
        );
        final oldHeaderFile = File(
          p.join(oldAppDatabasesDir.path, VaultDatabase.headerFileName),
        );
        final newDbFile = File(
          p.join(newAppDatabasesDir.path, VaultDatabase.databaseFileName),
        );
        final newHeaderFile = File(
          p.join(newAppDatabasesDir.path, VaultDatabase.headerFileName),
        );

        await oldDbFile.writeAsBytes([1, 2, 3]);
        await oldHeaderFile.writeAsString('{"old":true}');
        await newDbFile.writeAsBytes([9, 8, 7, 6]);
        await newHeaderFile.writeAsString('{"new":true}');

        final db = VaultDatabase(
          isWindowsOverride: true,
          windowsSupportDirectoryProvider: () async => newAppSupportDir,
          legacyDatabasesPathProvider: () async => legacyDir.path,
        );

        final resolved = await db.resolveDatabasePath();
        final resolvedHeader = await db.resolveHeaderPath();

        expect(resolved, newDbFile.path);
        expect(await newDbFile.readAsBytes(), [9, 8, 7, 6]);
        expect(await File(resolvedHeader).readAsString(), '{"new":true}');
        expect(oldDbFile.existsSync(), isTrue);
        expect(oldHeaderFile.existsSync(), isTrue);
      },
    );
  });
}

class _FakeVaultRepository extends VaultRepository {
  _FakeVaultRepository({
    required super.biometricKeyStore,
    required super.localAuth,
    required this.settings,
    this.vaultExists = true,
  });

  final Map<String, String> settings;
  final bool vaultExists;

  @override
  Future<bool> hasVault() async => vaultExists;

  @override
  Future<String?> setting(String key) async => settings[key];

  @override
  Future<void> setSetting(String key, String value) async {
    settings[key] = value;
  }
}

class _FakeLocalAuthentication extends LocalAuthentication {
  int authenticateCalls = 0;

  @override
  Future<bool> authenticate({
    required String localizedReason,
    bool biometricOnly = false,
    bool sensitiveTransaction = true,
    bool persistAcrossBackgrounding = false,
    Iterable<dynamic> authMessages = const <dynamic>[],
  }) async {
    authenticateCalls += 1;
    return true;
  }

  @override
  Future<bool> get canCheckBiometrics async => true;

  @override
  Future<bool> isDeviceSupported() async => true;
}

class _FakeVaultSecretStorage implements VaultSecretStorage {
  final Map<String, String> standardValues = <String, String>{};
  final Map<String, String> protectedValues = <String, String>{};

  @override
  Future<void> delete({
    required String key,
    required VaultSecretScope scope,
  }) async {
    _valuesFor(scope).remove(key);
  }

  @override
  Future<String?> read({
    required String key,
    required VaultSecretScope scope,
    String? promptTitle,
  }) async {
    return _valuesFor(scope)[key];
  }

  @override
  Future<void> write({
    required String key,
    required String value,
    required VaultSecretScope scope,
    String? promptTitle,
  }) async {
    _valuesFor(scope)[key] = value;
  }

  Map<String, String> _valuesFor(VaultSecretScope scope) {
    return switch (scope) {
      VaultSecretScope.standard => standardValues,
      VaultSecretScope.biometricProtected => protectedValues,
    };
  }
}
