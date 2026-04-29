## Why

All user-facing error messages and password-strength feedback are hardcoded in English and bypass the existing `AppLocalizations` system. When the app is set to Chinese, users see a mix of Chinese UI labels and English error text. Additionally, unexpected exceptions are displayed via `err.toString()`, potentially exposing internal code details (database errors, stack traces) to end users.

## What Changes

- Add ~25 new localization keys to `app_en.arb` and `app_zh.arb` covering all error messages, biometric status messages, password-strength issues, and the export share text.
- Refactor `VaultAuthException` to carry a localization key (or structured error code) instead of a raw English string, so the presentation layer can resolve the correct locale string.
- Update `vault_controller._guard()` to map exceptions to user-friendly localized messages instead of calling `err.toString()`. Unrecognized exceptions should show a generic "Something went wrong" message rather than raw error details.
- Fix `entry_screens.dart` to map `evaluatePassword().score` to localized strength labels (matching the pattern already used in `generator_screen.dart` and `auth_screens.dart`).
- Localize `evaluatePassword().issues` so the `StrengthBar` widget displays password-quality hints in the active language.
- Localize the share text in `settings_screen._export()`.

## Capabilities

### New Capabilities

_(none — this change completes coverage of existing capabilities)_

### Modified Capabilities

- `app-localization`: Adding requirements that ALL user-visible strings — including error messages, validation feedback, and share text — must go through `AppLocalizations`. No hardcoded display strings in business logic or repository layers.
- `vault-bootstrap-and-unlock`: Error feedback shown on auth screens must be localized; raw exception messages must never reach the UI.
- `password-generation`: Password strength labels and improvement hints must be localized.
- `vault-entry-management`: Entry detail strength label must use the localized mapping.
- `vault-settings-and-recovery`: Biometric error messages, import format errors, and export share text must be localized.

## Impact

- **ARB files**: `lib/l10n/app_en.arb`, `lib/l10n/app_zh.arb` — new keys added.
- **Core**: `lib/core/security/password_tools.dart` — `evaluatePassword` return type or approach changes to support localized issues.
- **Repository**: `lib/features/entries/data/vault_repository.dart` — exception messages replaced with codes/keys.
- **Guard**: `lib/core/security/vault_reset_biometric_guard.dart` — exception messages replaced with codes/keys.
- **Controller**: `lib/features/bootstrap/application/vault_controller.dart` — `_guard()` maps errors to localized strings.
- **Screens**: `auth_screens.dart`, `entry_screens.dart`, `settings_screen.dart` — consume localized error/strength text.
- **Generated**: `lib/l10n/app_localizations.dart` and related generated files will be regenerated.
