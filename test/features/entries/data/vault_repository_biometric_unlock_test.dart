import 'dart:typed_data';

import 'package:local_auth/local_auth.dart';
import 'package:password_manager/core/security/biometric_key_store.dart';
import 'package:password_manager/features/entries/data/vault_repository.dart';
import 'package:test/test.dart';

void main() {
  test('biometric unlock requires explicit authentication before reading DEK', () async {
    final storage = _FakeVaultSecretStorage();
    final localAuth = _FakeLocalAuthentication(authenticateResult: true);
    final keyStore = BiometricVaultKeyStore(storage);
    final repository = _FakeVaultRepository(
      biometricKeyStore: keyStore,
      localAuth: localAuth,
      biometricEnabled: true,
    );
    final dek = Uint8List.fromList(List<int>.generate(32, (index) => index));

    await keyStore.storeDek(dek, promptTitle: 'Unlock NeoPass');

    final restored = await repository.unlockWithBiometrics(
      localizedReason: 'Unlock NeoPass',
    );

    expect(localAuth.authenticateCalls, 1);
    expect(storage.protectedReadCalls, 1);
    expect(restored, dek);
  });

  test('biometric unlock stops before reading DEK when authentication is cancelled', () async {
    final storage = _FakeVaultSecretStorage();
    final localAuth = _FakeLocalAuthentication(authenticateResult: false);
    final keyStore = BiometricVaultKeyStore(storage);
    final repository = _FakeVaultRepository(
      biometricKeyStore: keyStore,
      localAuth: localAuth,
      biometricEnabled: true,
    );

    final restored = await repository.unlockWithBiometrics(
      localizedReason: 'Unlock NeoPass',
    );

    expect(localAuth.authenticateCalls, 1);
    expect(storage.protectedReadCalls, 0);
    expect(restored, isNull);
  });
}

class _FakeVaultRepository extends VaultRepository {
  _FakeVaultRepository({
    required BiometricVaultKeyStore biometricKeyStore,
    required LocalAuthentication localAuth,
    required this.biometricEnabled,
  }) : super(biometricKeyStore: biometricKeyStore, localAuth: localAuth);

  final bool biometricEnabled;

  @override
  Future<String?> setting(String key) async {
    return switch (key) {
      'biometric_enabled' => biometricEnabled ? 'true' : 'false',
      _ => null,
    };
  }
}

class _FakeLocalAuthentication extends LocalAuthentication {
  _FakeLocalAuthentication({required this.authenticateResult});

  final bool authenticateResult;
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
    return authenticateResult;
  }

  @override
  Future<bool> get canCheckBiometrics async => true;

  @override
  Future<bool> isDeviceSupported() async => true;
}

class _FakeVaultSecretStorage implements VaultSecretStorage {
  final Map<String, String> standardValues = <String, String>{};
  final Map<String, String> protectedValues = <String, String>{};
  int protectedReadCalls = 0;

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
    if (scope == VaultSecretScope.biometricProtected) {
      protectedReadCalls += 1;
    }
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
