import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:password_manager/core/security/biometric_key_store.dart';
import 'package:password_manager/core/security/password_tools.dart';
import 'package:test/test.dart';

void main() {
  test('biometric options require platform-protected access', () {
    final androidOptions = FlutterVaultSecretStorage.androidBiometricOptions(
      'Unlock NeoPass',
    );
    final iosOptions = FlutterVaultSecretStorage.iosBiometricOptions();

    expect(androidOptions.toMap()['enforceBiometrics'], 'true');
    expect(androidOptions.toMap()['biometricPromptTitle'], 'Unlock NeoPass');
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

  test('migrates legacy wrapped DEK into protected storage', () async {
    final storage = _FakeVaultSecretStorage();
    final crypto = VaultCryptoService();
    final keyStore = BiometricVaultKeyStore(storage, crypto: crypto);
    final dek = crypto.randomBytes(32);
    final wrappingKey = crypto.randomBytes(32);
    final wrapped = await crypto.wrapDek(dek, wrappingKey);

    storage.standardValues[BiometricVaultKeyStore.legacyWrappingKey] =
        base64Encode(wrappingKey);
    storage.standardValues[BiometricVaultKeyStore.legacyWrappedDek] =
        jsonEncode(wrapped.toJson());

    final migrated = await keyStore.migrateLegacyDek(
      promptTitle: 'Unlock NeoPass',
    );

    expect(migrated, dek);
    expect(storage.standardValues, isEmpty);
    expect(
      storage.protectedValues[BiometricVaultKeyStore.protectedDekKey],
      base64Encode(dek),
    );
  });

  test('clear removes protected and legacy biometric material', () async {
    final storage = _FakeVaultSecretStorage()
      ..protectedValues[BiometricVaultKeyStore.protectedDekKey] = 'dek'
      ..standardValues[BiometricVaultKeyStore.legacyWrappingKey] = 'key'
      ..standardValues[BiometricVaultKeyStore.legacyWrappedDek] = 'wrapped';

    await BiometricVaultKeyStore(storage).clear();

    expect(storage.protectedValues, isEmpty);
    expect(storage.standardValues, isEmpty);
  });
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
