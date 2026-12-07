import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:password_manager/core/security/biometric_key_store.dart';
import 'package:password_manager/core/security/vault_error_code.dart';
import 'package:password_manager/features/entries/data/vault_repository.dart';

void main() {
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });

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

  test(
    'native-authenticating storage performs enable and unlock in a single prompt without calling local_auth',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final storage = _FakeNativeBiometricVaultSecretStorage();
      final localAuth = _FakeLocalAuthentication(authenticateResult: true);
      final keyStore = BiometricVaultKeyStore(storage);
      final repository = _FakeVaultRepository(
        biometricKeyStore: keyStore,
        localAuth: localAuth,
        biometricEnabled: false,
      );
      final dek = Uint8List.fromList(List<int>.generate(32, (index) => index));

      final enabled = await repository.enableBiometrics(
        dek,
        localizedReason: 'Enable biometrics',
      );
      expect(enabled, isTrue);
      expect(repository.biometricEnabled, isTrue);
      expect(localAuth.authenticateCalls, 0);
      expect(storage.protectedWriteCalls, 1);
      expect(storage.protectedDeleteCalls, 0);

      final restored = await repository.unlockWithBiometrics(
        localizedReason: 'Unlock NeoPass',
      );
      expect(restored, dek);
      expect(localAuth.authenticateCalls, 0);
      expect(storage.protectedReadCalls, 1);
    },
  );

  test(
    'native biometric unlock maps BIOMETRIC_CANCELED without disabling biometrics',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final storage = _FakeNativeBiometricVaultSecretStorage()
        ..readError = PlatformException(
          code: 'BIOMETRIC_CANCELED',
          message: 'User canceled',
        );
      final localAuth = _FakeLocalAuthentication(authenticateResult: true);
      final repository = _FakeVaultRepository(
        biometricKeyStore: BiometricVaultKeyStore(storage),
        localAuth: localAuth,
        biometricEnabled: true,
      );

      await expectLater(
        repository.unlockWithBiometrics(localizedReason: 'Unlock NeoPass'),
        throwsA(
          isA<VaultAuthException>().having(
            (e) => e.code,
            'code',
            VaultErrorCode.biometricCanceledUnlock,
          ),
        ),
      );

      expect(localAuth.authenticateCalls, 0);
      expect(repository.biometricEnabled, isTrue);
    },
  );

  test(
    'native biometric unlock maps BIOMETRIC_UNAVAILABLE to biometricUnavailableUnlock',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final storage = _FakeNativeBiometricVaultSecretStorage()
        ..readError = PlatformException(
          code: 'BIOMETRIC_UNAVAILABLE',
          message: 'No biometrics enrolled',
        );
      final localAuth = _FakeLocalAuthentication(authenticateResult: true);
      final repository = _FakeVaultRepository(
        biometricKeyStore: BiometricVaultKeyStore(storage),
        localAuth: localAuth,
        biometricEnabled: true,
      );

      await expectLater(
        repository.unlockWithBiometrics(localizedReason: 'Unlock NeoPass'),
        throwsA(
          isA<VaultAuthException>().having(
            (e) => e.code,
            'code',
            VaultErrorCode.biometricUnavailableUnlock,
          ),
        ),
      );

      expect(localAuth.authenticateCalls, 0);
      expect(repository.biometricEnabled, isTrue);
    },
  );

  test(
    'native biometric unlock clears biometrics when key is invalidated',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final storage = _FakeNativeBiometricVaultSecretStorage()
        ..protectedValues[BiometricVaultKeyStore.protectedDekKey] = 'stale'
        ..readError = PlatformException(
          code: 'BIOMETRIC_KEY_INVALIDATED',
          message: 'Biometric enrollment changed',
        );
      final localAuth = _FakeLocalAuthentication(authenticateResult: true);
      final repository = _FakeVaultRepository(
        biometricKeyStore: BiometricVaultKeyStore(storage),
        localAuth: localAuth,
        biometricEnabled: true,
      );

      await expectLater(
        repository.unlockWithBiometrics(localizedReason: 'Unlock NeoPass'),
        throwsA(
          isA<VaultAuthException>().having(
            (e) => e.code,
            'code',
            VaultErrorCode.biometricFailedUnlock,
          ),
        ),
      );

      expect(localAuth.authenticateCalls, 0);
      expect(storage.protectedDeleteCalls, 1);
      expect(storage.protectedValues, isEmpty);
      expect(repository.biometricEnabled, isFalse);
    },
  );

  test(
    'native biometric unlock disables biometrics when stored material is missing',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final storage = _FakeNativeBiometricVaultSecretStorage();
      final localAuth = _FakeLocalAuthentication(authenticateResult: true);
      final repository = _FakeVaultRepository(
        biometricKeyStore: BiometricVaultKeyStore(storage),
        localAuth: localAuth,
        biometricEnabled: true,
      );

      final restored = await repository.unlockWithBiometrics(
        localizedReason: 'Unlock NeoPass',
      );

      expect(restored, isNull);
      expect(localAuth.authenticateCalls, 0);
      expect(storage.protectedReadCalls, 1);
      expect(repository.biometricEnabled, isFalse);
    },
  );
}

class _FakeVaultRepository extends VaultRepository {
  _FakeVaultRepository({
    required BiometricVaultKeyStore biometricKeyStore,
    required LocalAuthentication localAuth,
    required this.biometricEnabled,
  }) : super(biometricKeyStore: biometricKeyStore, localAuth: localAuth);

  bool biometricEnabled;

  @override
  Future<String?> setting(String key) async {
    return switch (key) {
      'biometric_enabled' => biometricEnabled ? 'true' : 'false',
      _ => null,
    };
  }

  @override
  Future<void> setSetting(String key, String value) async {
    if (key == 'biometric_enabled') {
      biometricEnabled = value == 'true';
    }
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
  int protectedWriteCalls = 0;
  int protectedDeleteCalls = 0;
  PlatformException? readError;
  PlatformException? writeError;

  @override
  Future<void> delete({
    required String key,
    required VaultSecretScope scope,
  }) async {
    if (scope == VaultSecretScope.biometricProtected) {
      protectedDeleteCalls += 1;
    }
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
      if (readError != null) {
        throw readError!;
      }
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
    if (scope == VaultSecretScope.biometricProtected) {
      protectedWriteCalls += 1;
      if (writeError != null) {
        throw writeError!;
      }
    }
    _valuesFor(scope)[key] = value;
  }

  Map<String, String> _valuesFor(VaultSecretScope scope) {
    return switch (scope) {
      VaultSecretScope.standard => standardValues,
      VaultSecretScope.biometricProtected => protectedValues,
    };
  }
}

class _FakeNativeBiometricVaultSecretStorage extends _FakeVaultSecretStorage
    implements BiometricNativeAuthStorage {
  @override
  bool get authenticatesBiometricOperationsNatively => true;
}
