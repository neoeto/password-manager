import 'package:password_manager/core/security/vault_error_code.dart';
import 'package:password_manager/core/security/vault_reset_biometric_guard.dart';
import 'package:test/test.dart';

void main() {
  test(
    'allows reset when biometrics are enrolled and authentication succeeds',
    () async {
      final authenticator = _FakeResetBiometricAuthenticator(
        hasEnrolledBiometricsResult: true,
        authenticateForResetResult: true,
      );

      await VaultResetBiometricGuard(
        authenticator,
      ).verifyResetAuthorization(localizedReason: 'Reset vault');

      expect(authenticator.authenticateCalls, 1);
    },
  );

  test(
    'blocks reset before prompting when biometrics are unavailable',
    () async {
      final authenticator = _FakeResetBiometricAuthenticator(
        hasEnrolledBiometricsResult: false,
        authenticateForResetResult: true,
      );

      await expectLater(
        VaultResetBiometricGuard(
          authenticator,
        ).verifyResetAuthorization(localizedReason: 'Reset vault'),
        throwsA(
          isA<VaultResetBiometricException>().having(
            (error) => error.code,
            'code',
            VaultErrorCode.biometricNotAvailable,
          ),
        ),
      );

      expect(authenticator.authenticateCalls, 0);
    },
  );

  test(
    'blocks reset when biometric authentication does not complete',
    () async {
      final authenticator = _FakeResetBiometricAuthenticator(
        hasEnrolledBiometricsResult: true,
        authenticateForResetResult: false,
      );

      await expectLater(
        VaultResetBiometricGuard(
          authenticator,
        ).verifyResetAuthorization(localizedReason: 'Reset vault'),
        throwsA(
          isA<VaultResetBiometricException>().having(
            (error) => error.code,
            'code',
            VaultErrorCode.biometricRequired,
          ),
        ),
      );

      expect(authenticator.authenticateCalls, 1);
    },
  );
}

class _FakeResetBiometricAuthenticator
    implements VaultResetBiometricAuthenticator {
  _FakeResetBiometricAuthenticator({
    required this.hasEnrolledBiometricsResult,
    required this.authenticateForResetResult,
  });

  final bool hasEnrolledBiometricsResult;
  final bool authenticateForResetResult;
  int authenticateCalls = 0;

  @override
  Future<bool> authenticateForReset({required String localizedReason}) async {
    authenticateCalls++;
    return authenticateForResetResult;
  }

  @override
  Future<bool> hasEnrolledBiometrics() async => hasEnrolledBiometricsResult;
}
