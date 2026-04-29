import 'vault_error_code.dart';

class VaultResetBiometricException implements Exception {
  const VaultResetBiometricException(this.code);

  final VaultErrorCode code;

  @override
  String toString() => 'VaultResetBiometricException(${code.name})';
}

abstract interface class VaultResetBiometricAuthenticator {
  Future<bool> hasEnrolledBiometrics();

  Future<bool> authenticateForReset({required String localizedReason});
}

class VaultResetBiometricGuard {
  const VaultResetBiometricGuard(this._authenticator);

  final VaultResetBiometricAuthenticator _authenticator;

  Future<void> verifyResetAuthorization({
    required String localizedReason,
  }) async {
    if (!await _authenticator.hasEnrolledBiometrics()) {
      throw const VaultResetBiometricException(
        VaultErrorCode.biometricNotAvailable,
      );
    }
    if (!await _authenticator.authenticateForReset(
      localizedReason: localizedReason,
    )) {
      throw const VaultResetBiometricException(
        VaultErrorCode.biometricRequired,
      );
    }
  }
}
