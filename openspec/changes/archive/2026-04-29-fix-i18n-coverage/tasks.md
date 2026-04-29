## 1. Error Code Enum & Exception Refactor

- [x] 1.1 Create `VaultErrorCode` enum in `lib/core/security/vault_error_code.dart` with codes: `vaultNotFound`, `incorrectPassword`, `biometricUnavailable`, `biometricCanceled`, `biometricFailed`, `biometricSetupIncomplete`, `biometricRequired`, `vaultLocked`, `unsupportedBackupFormat`, `passwordTooWeak`, `unexpected`
- [x] 1.2 Refactor `VaultAuthException` to carry `VaultErrorCode code` instead of `String message`; update `toString()` to include the code name for debug logging
- [x] 1.3 Refactor `VaultResetBiometricException` to carry a `VaultErrorCode` instead of a `String message`
- [x] 1.4 Update all `throw VaultAuthException(...)` call sites in `vault_repository.dart` to use the new enum codes
- [x] 1.5 Update all `throw VaultAuthException(...)` and `throw VaultResetBiometricException(...)` call sites in `vault_controller.dart` and `vault_reset_biometric_guard.dart`
- [x] 1.6 Update `_mapBiometricErrorMessage` in `vault_repository.dart` to return `VaultErrorCode` instead of `String`

## 2. Add Localization Keys

- [x] 2.1 Add error message keys to `app_en.arb`: `errorVaultNotFound`, `errorIncorrectPassword`, `errorBiometricUnavailable`, `errorBiometricCanceled`, `errorBiometricFailed`, `errorBiometricSetupIncomplete`, `errorBiometricRequired`, `errorVaultLocked`, `errorUnsupportedBackupFormat`, `errorPasswordTooWeak`, `errorUnexpected`
- [x] 2.2 Add corresponding Chinese translations to `app_zh.arb`
- [x] 2.3 Add password strength hint keys to `app_en.arb`: `hintMinLength` ("Use at least 12 characters."), `hintCharacterVariety` ("Use uppercase, lowercase, numbers, and symbols.")
- [x] 2.4 Add corresponding Chinese translations for strength hints to `app_zh.arb`
- [x] 2.5 Add export share text key to `app_en.arb` (`exportShareText`: "Secure Vault encrypted backup") and `app_zh.arb` (`exportShareText`: "安全密码库加密备份")
- [x] 2.6 Add biometric-context-specific message keys for unlock and reset scenarios (e.g., `errorBiometricUnavailableUnlock`, `errorBiometricCanceledUnlock`, `errorBiometricUnavailableReset`, `errorBiometricCanceledReset`) to both ARB files
- [x] 2.7 Run `flutter gen-l10n` to regenerate `app_localizations.dart`

## 3. Controller Error Mapping

- [x] 3.1 Refactor `_guard()` in `vault_controller.dart` to catch `VaultAuthException` separately and store `error` as the `VaultErrorCode` (or a wrapper); catch all other exceptions and store `VaultErrorCode.unexpected`; add `debugPrint` for the original error
- [x] 3.2 Change the `error` field type from `String?` to `VaultErrorCode?` (or introduce a parallel field) so the presentation layer can map it

## 4. Presentation Layer Mapping

- [x] 4.1 Create a helper function (e.g., `localizeVaultError(AppLocalizations l, VaultErrorCode code) → String`) that maps each error code to its localized string
- [x] 4.2 Update `ErrorText` usage in `auth_screens.dart` to call the helper and display the localized message
- [x] 4.3 Update error display in `settings_screen.dart` to call the helper and display the localized message
- [x] 4.4 Fix `entry_screens.dart` `EntryDetailScreen` (line 135): replace `evaluatePassword(entry.password).label` with a score-to-localized-label mapping (same pattern as `StrengthBar` and `generator_screen.dart`)
- [x] 4.5 Fix `entry_screens.dart` `EntryFormScreen` (line 246): replace `l.strengthLabel(strength.label)` with `l.strengthLabel(localizedLabel)` using the score mapping
- [x] 4.6 Localize `StrengthBar` issues in `auth_screens.dart`: replace `for (final issue in strength.issues) Text(issue)` with localized hints based on the score breakdown
- [x] 4.7 Localize the share text in `settings_screen._export()`: replace hardcoded `'Secure Vault encrypted backup'` with `l.exportShareText`

## 5. Verification

- [x] 5.1 Verify `app_en.arb` and `app_zh.arb` have identical key sets (no missing translations)
- [x] 5.2 Run existing tests to ensure no regressions from the exception refactor
- [x] 5.3 Grep the `lib/` directory for remaining hardcoded user-facing English strings to confirm full coverage
