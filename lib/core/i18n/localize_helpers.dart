import '../../l10n/app_localizations.dart';
import '../security/vault_error_code.dart';

String localizeVaultError(AppLocalizations l, VaultErrorCode code) {
  return switch (code) {
    VaultErrorCode.vaultNotFound => l.errorVaultNotFound,
    VaultErrorCode.incorrectPassword => l.errorIncorrectPassword,
    VaultErrorCode.biometricUnavailable => l.errorBiometricUnavailable,
    VaultErrorCode.biometricCanceled => l.errorBiometricCanceled,
    VaultErrorCode.biometricFailed => l.errorBiometricFailed,
    VaultErrorCode.biometricSetupIncomplete => l.errorBiometricSetupIncomplete,
    VaultErrorCode.biometricRequired => l.errorBiometricRequired,
    VaultErrorCode.biometricNotAvailable => l.errorBiometricNotAvailable,
    VaultErrorCode.biometricUnavailableUnlock =>
      l.errorBiometricUnavailableUnlock,
    VaultErrorCode.biometricCanceledUnlock => l.errorBiometricCanceledUnlock,
    VaultErrorCode.biometricFailedUnlock => l.errorBiometricFailedUnlock,
    VaultErrorCode.biometricUnavailableReset =>
      l.errorBiometricUnavailableReset,
    VaultErrorCode.biometricCanceledReset => l.errorBiometricCanceledReset,
    VaultErrorCode.biometricFailedReset => l.errorBiometricFailedReset,
    VaultErrorCode.vaultLocked => l.errorVaultLocked,
    VaultErrorCode.unsupportedBackupFormat => l.errorUnsupportedBackupFormat,
    VaultErrorCode.passwordTooWeak => l.errorPasswordTooWeak,
    VaultErrorCode.unexpected => l.errorUnexpected,
  };
}

String localizeStrengthLabel(AppLocalizations l, int score) {
  return switch (score) {
    <= 1 => l.strengthWeak,
    2 => l.strengthFair,
    3 || 4 => l.strengthStrong,
    _ => l.strengthExcellent,
  };
}
