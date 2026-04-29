## Context

The NeoPass password manager supports English and Chinese via Flutter's `AppLocalizations` (`app_en.arb` / `app_zh.arb`). All static UI labels already go through this system. However, dynamic text — error messages, password-strength feedback, and share text — is hardcoded in English inside the repository, controller, and utility layers. These strings reach the UI unchanged, creating a mixed-language experience and occasionally exposing internal error details.

The current error propagation path:
1. `VaultRepository` / `VaultResetBiometricGuard` throw `VaultAuthException(englishString)`
2. `VaultController._guard()` catches `Object` and stores `err.toString()`
3. `ErrorText` widget displays the raw string

## Goals / Non-Goals

**Goals:**
- Every user-visible string — including error messages, validation hints, and share text — SHALL be resolved through `AppLocalizations` in the presentation layer.
- Unexpected exceptions SHALL display a generic, localized fallback message instead of raw error details.
- No changes to the existing ARB key naming convention or the localization infrastructure (delegates, supported locales).

**Non-Goals:**
- Refactoring the overall error-handling architecture (e.g., introducing a Result type or sealed error classes). We'll keep `VaultAuthException` but make it carry an error code instead of a display string.
- Adding new languages beyond the existing English and Chinese.
- Localizing developer-facing logs or debug output.

## Decisions

### D1: Error code enum instead of hardcoded strings

**Decision**: Introduce a `VaultErrorCode` enum. `VaultAuthException` carries a `VaultErrorCode` instead of a `String message`. The presentation layer maps codes to localized strings.

**Alternatives considered**:
- *Pass ARB keys as strings*: Fragile, no compile-time safety, easy to typo.
- *Throw localized strings from repository*: Repository has no `BuildContext`, so no access to `AppLocalizations`. Would require passing localizations down or using a global accessor — both are anti-patterns.

**Rationale**: Enum gives compile-time exhaustiveness checks, keeps business logic locale-agnostic, and the mapping in the presentation layer is a simple `switch`.

### D2: Localize password strength at the presentation layer

**Decision**: `evaluatePassword()` continues to return a numeric `score` and English `label`/`issues`. The presentation layer maps `score` → localized label and replaces `issues` list with localized hints based on the score breakdown.

**Rationale**: `password_tools.dart` is a pure utility with no Flutter dependency. Injecting localization would complicate its API and testing. The `generator_screen.dart` and `auth_screens.dart` `StrengthBar` already do score-based mapping correctly — we just need to extend this pattern to `entry_screens.dart` and make `StrengthBar` also localize issues.

### D3: Generic fallback for unexpected exceptions

**Decision**: In `_guard()`, catch `VaultAuthException` separately and map its code. For all other exceptions, set `error` to a generic localized key (`errorUnexpected`). Optionally log the real error via `debugPrint` for developer diagnostics.

**Rationale**: Prevents leaking internal details (SQL errors, crypto library errors) to end users.

### D4: `VaultResetBiometricException` also uses error codes

**Decision**: Align `VaultResetBiometricException` with the same `VaultErrorCode` enum or a dedicated subset, so when it's caught and re-thrown as `VaultAuthException`, the code propagates cleanly.

## Risks / Trade-offs

- **[Risk] Enum explosion** → The error code enum may grow over time. Mitigated by keeping codes coarse-grained (e.g., one code for "biometric unavailable" rather than per-hardware-reason).
- **[Risk] Lost diagnostic detail** → Generic fallback hides real errors. Mitigated by `debugPrint` logging the original exception in `_guard()`.
- **[Risk] Stale translations** → New ARB keys could be added to English but forgotten in Chinese. Mitigated by Flutter's build-time check that flags missing keys.
