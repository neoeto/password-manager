## 1. Infrastructure Setup

- [x] 1.1 Add `intl` to dependencies and `build_runner` to dev_dependencies in `pubspec.yaml`; run `flutter pub get`.
- [x] 1.2 Create `lib/l10n/` directory and add `app_en.arb` and `app_zh.arb` with all UI strings (60–80 keys) covering all five feature screens.
- [x] 1.3 Configure `flutter.generate: true` and `l10n.yaml` (arb-dir, template-arb-file, output-localization-file) in `pubspec.yaml`, then run `dart run build_runner build` to generate `AppLocalizations`.

## 2. Locale State Management

- [x] 2.1 Create `lib/core/i18n/locale_notifier.dart` implementing `StateNotifier<Locale?>` with `init()` (reads `app_locale` from `flutter_secure_storage`) and `setLocale(Locale?)` (writes to storage + emits new state).
- [x] 2.2 Register `localeProvider` as a `StateNotifierProvider<LocaleNotifier, Locale?>` in a new `lib/core/i18n/locale_provider.dart` file.

## 3. MaterialApp Wiring

- [x] 3.1 Update `main.dart` to watch `localeProvider` and pass the value to `MaterialApp.locale`; add `localizationsDelegates` (AppLocalizations, GlobalMaterialLocalizations, GlobalWidgetsLocalizations) and `supportedLocales` (`[Locale('en'), Locale('zh')]`).
- [x] 3.2 Initialize `LocaleNotifier` on app startup (call `init()` before the first frame using `ref.read` in a `ProviderScope` override or app-level `AsyncValue` guard).

## 4. String Extraction — Feature Screens

- [x] 4.1 Replace all hardcoded strings in `auth_screens.dart` with `AppLocalizations.of(context).*` references.
- [x] 4.2 Replace all hardcoded strings in `entry_screens.dart` with `AppLocalizations.of(context).*` references.
- [x] 4.3 Replace all hardcoded strings in `settings_screen.dart` with `AppLocalizations.of(context).*` references.
- [x] 4.4 Replace all hardcoded strings in `generator_screen.dart` with `AppLocalizations.of(context).*` references.
- [x] 4.5 Replace all hardcoded strings in `main.dart` (app title, route labels) with `AppLocalizations.of(context).*` or `onGenerateTitle` callback.

## 5. Settings Language Preference UI

- [x] 5.1 Add a Language `DropdownButton<String>` tile to `settings_screen.dart` with options `system` / `zh` / `en` (displayed as "Follow System / 中文 / English"), wired to `localeProvider.setLocale(...)`.

## 6. Verification

- [x] 6.1 Manually verify all strings render correctly in both English and Chinese by switching language in Settings.
- [x] 6.2 Verify that the selected language persists after a hot restart and a full cold start.
- [x] 6.3 Run `flutter analyze` with no new issues introduced.
