import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:password_manager/core/security/android_biometric_keystore_storage.dart';
import 'package:password_manager/core/security/biometric_key_store.dart';
import 'package:password_manager/core/security/platform_secret_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const androidChannel = MethodChannel(
    AndroidBiometricVaultSecretStorage.channelName,
  );

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(androidChannel, null);
  });

  test('biometric options require platform-protected isolated access', () {
    final androidStandard = FlutterVaultSecretStorage.androidStandardOptions();
    final androidOptions = FlutterVaultSecretStorage.androidBiometricOptions(
      'Unlock NeoPass',
    );
    final iosOptions = FlutterVaultSecretStorage.iosBiometricOptions();

    expect(androidStandard.toMap()['resetOnError'], 'false');
    expect(androidStandard.toMap()['storageNamespace'], '');
    expect(
      androidStandard.toMap()['keyCipherAlgorithm'],
      KeyCipherAlgorithm.RSA_ECB_OAEPwithSHA_256andMGF1Padding.name,
    );

    expect(androidOptions.toMap()['enforceBiometrics'], 'true');
    expect(androidOptions.toMap()['resetOnError'], 'false');
    expect(
      androidOptions.toMap()['biometricType'],
      AndroidBiometricType.strongBiometricOnly.name,
    );
    expect(
      androidOptions.toMap()['storageNamespace'],
      FlutterVaultSecretStorage.androidBiometricNamespace,
    );
    expect(
      androidOptions.toMap()['storageNamespace'],
      isNot(androidStandard.toMap()['storageNamespace']),
    );
    expect(androidOptions.toMap()['biometricPromptTitle'], 'Unlock NeoPass');
    expect(androidOptions.toMap()['biometricPromptNegativeButton'], 'Cancel');

    expect(
      iosOptions.toMap()['accessControlFlags'],
      [AccessControlFlag.biometryCurrentSet.name].toString(),
    );
    expect(
      iosOptions.toMap()['accessibility'],
      KeychainAccessibility.passcode.name,
    );
  });

  test('stores and reads protected DEK directly', () async {
    final storage = _FakeVaultSecretStorage();
    final keyStore = BiometricVaultKeyStore(storage);
    final dek = Uint8List.fromList(List<int>.generate(32, (index) => index));

    await keyStore.storeDek(dek, promptTitle: 'Unlock NeoPass');
    final restored = await keyStore.readDek(promptTitle: 'Unlock NeoPass');

    expect(restored, dek);
    expect(
      storage.protectedValues[BiometricVaultKeyStore.protectedDekKey],
      base64Encode(dek),
    );
  });

  test('clear removes protected biometric material', () async {
    final storage = _FakeVaultSecretStorage()
      ..protectedValues[BiometricVaultKeyStore.protectedDekKey] = 'dek';

    await BiometricVaultKeyStore(storage).clear();

    expect(storage.protectedValues, isEmpty);
  });

  test(
    'Android purges legacy DEK from standard namespace without touching db key',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final storage = _FakeVaultSecretStorage()
        ..standardValues['vault_db_encryption_key'] = 'db-secret-key'
        ..standardValues[BiometricVaultKeyStore.protectedDekKey] =
            'legacy-downgraded-dek';
      final keyStore = BiometricVaultKeyStore(storage);
      final dek = Uint8List.fromList(List<int>.generate(32, (index) => index));

      // Missing in isolated namespace -> returns null and purges legacy standard copy
      expect(await keyStore.readDek(promptTitle: 'Unlock NeoPass'), isNull);
      expect(
        storage.standardValues.containsKey(
          BiometricVaultKeyStore.protectedDekKey,
        ),
        isFalse,
      );
      expect(storage.standardValues['vault_db_encryption_key'], 'db-secret-key');

      // Storing DEK also purges any legacy standard copy and preserves db key
      storage.standardValues[BiometricVaultKeyStore.protectedDekKey] =
          'stale-legacy-dek';
      await keyStore.storeDek(dek, promptTitle: 'Unlock NeoPass');
      expect(
        storage.standardValues.containsKey(
          BiometricVaultKeyStore.protectedDekKey,
        ),
        isFalse,
      );
      expect(storage.standardValues['vault_db_encryption_key'], 'db-secret-key');
      expect(
        storage.protectedValues[BiometricVaultKeyStore.protectedDekKey],
        base64Encode(dek),
      );
    },
  );

  test(
    'iOS does not delete from standard scope when storing or clearing DEK',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      final storage = _FakeVaultSecretStorage();
      final keyStore = BiometricVaultKeyStore(storage);
      final dek = Uint8List.fromList(List<int>.generate(32, (index) => index));

      await keyStore.storeDek(dek, promptTitle: 'Unlock NeoPass');
      await keyStore.clear();

      expect(storage.standardDeleteCalls, 0);
    },
  );

  test('Android manifest disables auto-backup and rules exclude all domains', () {
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    final backupRules = File(
      'android/app/src/main/res/xml/backup_rules.xml',
    ).readAsStringSync();
    final dataExtractionRules = File(
      'android/app/src/main/res/xml/data_extraction_rules.xml',
    ).readAsStringSync();

    expect(manifest, contains('android:allowBackup="false"'));
    expect(backupRules, contains('<exclude domain="database" path="."/>'));
    expect(backupRules, contains('<exclude domain="sharedpref" path="."/>'));
    expect(
      dataExtractionRules,
      contains('<exclude domain="database" path="."/>'),
    );
    expect(
      dataExtractionRules,
      contains('<exclude domain="sharedpref" path="."/>'),
    );
  });

  test(
    'createPlatformSecretStorage uses native biometric auth storage on Android and FlutterVaultSecretStorage on iOS',
    () {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final androidStorage = createPlatformSecretStorage();
      expect(androidStorage, isA<AndroidBiometricVaultSecretStorage>());
      expect(androidStorage, isA<BiometricNativeAuthStorage>());
      expect(
        (androidStorage as BiometricNativeAuthStorage)
            .authenticatesBiometricOperationsNatively,
        isTrue,
      );
      expect(BiometricVaultKeyStore(androidStorage).authenticatesNatively, isTrue);

      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      final iosStorage = createPlatformSecretStorage();
      expect(iosStorage, isA<FlutterVaultSecretStorage>());
      expect(iosStorage, isNot(isA<BiometricNativeAuthStorage>()));
      expect(BiometricVaultKeyStore(iosStorage).authenticatesNatively, isFalse);
    },
  );

  test(
    'AndroidBiometricVaultSecretStorage routes biometricProtected to MethodChannel and standard to standardStorage',
    () async {
      final standardStorage = _FakeVaultSecretStorage();
      final recordedCalls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(androidChannel, (call) async {
            recordedCalls.add(call);
            if (call.method == 'read') {
              return 'native-secret-value';
            }
            return null;
          });

      final storage = AndroidBiometricVaultSecretStorage(
        standardStorage: standardStorage,
      );

      await storage.write(
        key: BiometricVaultKeyStore.protectedDekKey,
        value: 'encoded-material',
        scope: VaultSecretScope.biometricProtected,
        promptTitle: 'Unlock NeoPass',
      );
      final readProtected = await storage.read(
        key: BiometricVaultKeyStore.protectedDekKey,
        scope: VaultSecretScope.biometricProtected,
        promptTitle: 'Unlock NeoPass',
      );
      await storage.delete(
        key: BiometricVaultKeyStore.protectedDekKey,
        scope: VaultSecretScope.biometricProtected,
      );

      expect(readProtected, 'native-secret-value');
      expect(standardStorage.protectedValues, isEmpty);
      expect(standardStorage.standardValues, isEmpty);
      expect(recordedCalls.map((c) => c.method).toList(), [
        'write',
        'read',
        'delete',
      ]);
      expect(recordedCalls[0].arguments, {
        'key': BiometricVaultKeyStore.protectedDekKey,
        'value': 'encoded-material',
        'promptTitle': 'Unlock NeoPass',
      });
      expect(recordedCalls[1].arguments, {
        'key': BiometricVaultKeyStore.protectedDekKey,
        'promptTitle': 'Unlock NeoPass',
      });
      expect(recordedCalls[2].arguments, {
        'key': BiometricVaultKeyStore.protectedDekKey,
      });

      recordedCalls.clear();
      await storage.write(
        key: 'vault_db_encryption_key',
        value: 'db-key',
        scope: VaultSecretScope.standard,
      );
      expect(
        await storage.read(
          key: 'vault_db_encryption_key',
          scope: VaultSecretScope.standard,
        ),
        'db-key',
      );
      await storage.delete(
        key: 'vault_db_encryption_key',
        scope: VaultSecretScope.standard,
      );

      expect(recordedCalls, isEmpty);
      expect(standardStorage.standardValues, isEmpty);
      expect(standardStorage.standardDeleteCalls, 1);
    },
  );
}

class _FakeVaultSecretStorage implements VaultSecretStorage {
  final Map<String, String> standardValues = <String, String>{};
  final Map<String, String> protectedValues = <String, String>{};
  int standardDeleteCalls = 0;

  @override
  Future<void> delete({
    required String key,
    required VaultSecretScope scope,
  }) async {
    if (scope == VaultSecretScope.standard) {
      standardDeleteCalls += 1;
    }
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
