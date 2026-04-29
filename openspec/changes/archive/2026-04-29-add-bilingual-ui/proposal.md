## Why

NeoPass currently displays all UI text in English only, limiting accessibility for Chinese-speaking users. Adding Chinese/English bilingual support — with system-language auto-detection and an in-app manual override — makes the app usable for a broader audience without requiring a separate build.

## What Changes

- Add Flutter `flutter_localizations` + `intl` support to the project
- Introduce ARB string files for English (`app_en.arb`) and Chinese Simplified (`app_zh.arb`) covering all UI-visible text
- Add a `localeProvider` (Riverpod) that defaults to system locale but persists a user override via `flutter_secure_storage`
- Add a Language setting in the Settings screen with three options: Follow System / 中文 / English
- Extract all hardcoded strings from all 5 feature screens into `AppLocalizations`

## Capabilities

### New Capabilities

- `app-localization`: Language selection, locale persistence, and ARB-based string lookup for Chinese and English

### Modified Capabilities

- `vault-settings-and-recovery`: Adds a language preference setting alongside existing biometric and auto-lock preferences

## Impact

- **Dependencies added**: `flutter_localizations` (Flutter SDK, no extra pub package), `intl` (pub), `build_runner` + `flutter_gen` for code generation
- **Code affected**: `main.dart` (MaterialApp locale config), all 5 presentation screens (string extraction), `settings_screen.dart` (new Language tile), `vault_repository.dart` / `flutter_secure_storage` (locale persistence)
- **No breaking changes**: Defaults to system locale; existing English-only experience is preserved for English-system users
