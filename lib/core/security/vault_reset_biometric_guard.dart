class VaultResetBiometricException implements Exception {
  const VaultResetBiometricException(this.message);

  final String message;

  @override
  String toString() => message;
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
        'Biometric authentication is not available to reset the vault.',
      );
    }
    if (!await _authenticator.authenticateForReset(
      localizedReason: localizedReason,
    )) {
      throw const VaultResetBiometricException(
        'Biometric authentication is required to reset the vault.',
      );
    }
  }
}
