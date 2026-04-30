import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

enum VaultSecretScope { standard, biometricProtected }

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
    );
  }

  @override
  Future<void> delete({required String key, required VaultSecretScope scope}) {
    return _storage.delete(
      key: key,
      aOptions: _androidOptions(scope, null),
      iOptions: _iosOptions(scope),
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
}

class BiometricVaultKeyStore {
  BiometricVaultKeyStore(this._storage);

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
