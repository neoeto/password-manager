import '../../l10n/app_localizations.dart';
import '../security/totp_service.dart';
import '../security/vault_error_code.dart';
import '../update/update_models.dart';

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

String localizeUpdateError(
  AppLocalizations l,
  UpdateErrorCode code, [
  String? detail,
]) {
  final trimmed = detail?.trim();
  final hasDetail = trimmed != null && trimmed.isNotEmpty;
  final showNetworkDetail =
      hasDetail &&
      trimmed.length <= 140 &&
      !trimmed.contains('\n') &&
      !trimmed.startsWith('SocketException') &&
      !trimmed.startsWith('HandshakeException') &&
      !trimmed.startsWith('HttpException') &&
      !trimmed.startsWith('ClientException');
  return switch (code) {
    UpdateErrorCode.networkError => showNetworkDetail
        ? '${l.updateErrorNetwork}\n$trimmed'
        : l.updateErrorNetwork,
    UpdateErrorCode.rateLimited => l.updateErrorRateLimited,
    UpdateErrorCode.checksumMismatch => hasDetail
        ? '${l.updateErrorChecksumMismatch}\n$trimmed'
        : l.updateErrorChecksumMismatch,
    UpdateErrorCode.checksumMissing => l.updateErrorChecksumMissing,
    UpdateErrorCode.untrustedDownloadHost => l.updateErrorUntrustedHost,
    UpdateErrorCode.installFailed => l.updateErrorInstallFailed(detail ?? ''),
    UpdateErrorCode.invalidManifest ||
    UpdateErrorCode.noAssetForPlatform ||
    UpdateErrorCode.downloadCancelled ||
    UpdateErrorCode.permissionRequired ||
    UpdateErrorCode.readOnlyInstallDirectory ||
    UpdateErrorCode.unsupportedPlatform => l.updateErrorGeneric,
  };
}

String localizeTotpParseError(AppLocalizations l, TotpParseErrorCode code) {
  return switch (code) {
    TotpParseErrorCode.emptyInput => l.totpErrorInvalidSecret,
    TotpParseErrorCode.invalidBase32Secret => l.totpErrorInvalidSecret,
    TotpParseErrorCode.invalidUri => l.totpErrorInvalidUri,
    TotpParseErrorCode.unsupportedHotp => l.totpErrorHotpUnsupported,
    TotpParseErrorCode.unsupportedAlgorithm => l.totpErrorAlgorithmUnsupported,
    TotpParseErrorCode.invalidDigits => l.totpErrorDigitsInvalid,
    TotpParseErrorCode.invalidPeriod => l.totpErrorPeriodInvalid,
    TotpParseErrorCode.invalidMigrationPayload => l.totpErrorMigrationInvalid,
    TotpParseErrorCode.noTotpAccountsInMigration =>
      l.totpErrorMigrationNoTotp,
  };
}
