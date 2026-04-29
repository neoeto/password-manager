## Context

NeoPass is a Flutter password manager with five feature screens (bootstrap/auth, vault list, entry detail/edit, generator, settings). All UI strings are currently hardcoded English literals inside widget trees. There is no localization infrastructure — no ARB files, no `AppLocalizations`, no `flutter_localizations` delegate.

The app already uses Riverpod for state management and `flutter_secure_storage` for sensitive persistence, both of which will be reused in this change.

## Goals / Non-Goals

**Goals:**
- Support Chinese Simplified (zh) and English (en) UI text across all screens
- Auto-detect locale from the device's system setting
- Allow users to override the locale in the Settings screen (Follow System / 中文 / English)
- Persist the user's language preference across app restarts
- Use Flutter's official `flutter_localizations` + `intl` + ARB pipeline

**Non-Goals:**
- Right-to-left (RTL) layout support
- Traditional Chinese (zh-TW) or other regional variants
- Translating error messages surfaced by the OS (biometric prompts, system dialogs)
- Automatic string extraction tooling; strings will be migrated manually

## Decisions

### D1: flutter_localizations + intl (official ARB pipeline) over hand-rolled Map approach

The official pipeline (`flutter_localizations`, `intl`, `build_runner`) generates type-safe `AppLocalizations` accessors from `.arb` files. It integrates natively with `MaterialApp.locale` / `localizationsDelegates`, handles plural/gender forms, and is the industry standard. A hand-rolled `Map<String, Map<String, String>>` approach would require manual interpolation logic and drift from tooling support.

*Alternative considered*: `easy_localization` — rejected to avoid adding a third-party dependency when the SDK already provides the capability.

### D2: Riverpod `StateNotifierProvider<LocaleNotifier, Locale?>` for locale state

`Locale? = null` means "follow system". The `MaterialApp.locale` field natively interprets `null` as system-default, so this maps cleanly. The `LocaleNotifier` is the single source of truth:

```
LocaleNotifier
  ├─ state: Locale?   (null = system, Locale('zh') / Locale('en') = override)
  ├─ init(): reads 'app_locale' from flutter_secure_storage
  └─ setLocale(Locale?): writes to storage + notifies
```

*Alternative considered*: `SharedPreferences` — rejected because `flutter_secure_storage` is already a dependency and offers consistent storage access; no need to add another package.

### D3: Language preference stored as plain string in flutter_secure_storage

Key: `app_locale`, values: `"system"` | `"zh"` | `"en"`. Plain string is sufficient; this is a UX preference, not a secret, but using the existing storage avoids adding `SharedPreferences`.

### D4: Settings UI — DropdownButton consistent with existing Auto-lock tile

The Auto-lock setting already uses a `DropdownButton<int>`. A `DropdownButton<String>` with options `Follow System / 中文 / English` is visually consistent and requires no new UI patterns.

### D5: `generate: true` in pubspec.yaml + `build_runner` for code generation

ARB → Dart code is generated via `dart run build_runner build`. The generated file (`app_localizations.dart`) is committed to the repo so CI does not require a build step.

## Risks / Trade-offs

- **build_runner friction** → Mitigation: document the one-liner in README; generated files committed to repo so it's only needed when adding new strings
- **Missing translations** → Flutter falls back to the first supported locale (en) automatically; no crash risk
- **~60–80 strings to migrate manually** → Mitigation: scope is small; addressed systematically screen by screen in tasks
- **flutter_secure_storage for a non-secret** → Acceptable trade-off to avoid adding `SharedPreferences` dependency; locale string has no security risk if read

## Open Questions

- None — all decisions made during exploration phase.
