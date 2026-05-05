## Context

The app is a cross-platform password manager built with Flutter. It currently targets Android, iOS, and macOS. The Flutter framework fully supports Windows as a target platform, and most of the app's dependencies already have Windows sub-packages (`flutter_secure_storage_windows`, `local_auth_windows`, `path_provider_windows`).

The main blocker is `sqflite_sqlcipher`: it provides SQLCipher-encrypted SQLite via platform channels, but only for iOS, Android, and macOS. Windows requires a different approach — loading SQLCipher as a native DLL via `dart:ffi`.

Platform abstraction in the codebase is already well-layered. Only two platform-specific checks exist (both in `platform_secret_storage.dart` for macOS), the rest is behind interfaces (`VaultSecretStorage`, `VaultDatabase`, `VaultRepository`).

## Goals / Non-Goals

**Goals:**
- Add Windows as a fully-supported target platform with all existing features
- Encrypted local database on Windows using SQLCipher via FFI
- Secure credential storage on Windows using DPAPI via `flutter_secure_storage`
- Biometric unlock on Windows using Windows Hello via `local_auth_windows`
- Keep the existing mobile/macOS database path unchanged

**Non-Goals:**
- Linux platform support (requires separate evaluation of SQLCipher library availability)
- Web platform support
- Windows-specific UI adaptations (Material Design works cross-platform)
- UWP / Microsoft Store packaging (standard Win32 .exe is sufficient)
- TPM or hardware-backed key storage beyond what DPAPI provides

## Decisions

### Decision 1: Use `sqflite_common_ffi` + SQLCipher DLL on Windows instead of `sqflite_sqlcipher`

**Rationale**: `sqflite_sqlcipher` has no Windows support and the maintainer has stated no plans to add it. The standard alternative for desktop SQLite in Flutter is `sqflite_common_ffi`, which loads SQLite/sqlcipher via `dart:ffi`. The `sqlite3` package provides `open.overrideFor()` to replace the default SQLite library with a SQLCipher-compiled DLL at runtime.

**Alternatives considered**:
- *Compile SQLCipher DLL ourselves*: More control but adds build complexity. Using `sqlcipher_library_windows` (community package that bundles SQLCipher 4.4.3 for Windows) is simpler and sufficient.
- *Use standard SQLite on Windows (no encryption)*: Would break the security model — the database encryption key stored in secure storage relies on SQLCipher's `password` parameter. Rejected.
- *Wait for official `sqflite_sqlcipher` Windows support*: No timeline exists. Rejected.

**How it works**:
```
Initialization (Windows only):
  sqfliteFfiInit()              → bootstrap dart:ffi SQLite bindings
  databaseFactory = databaseFactoryFfi  → use FFI factory
  open.overrideFor(OperatingSystem.windows, () =>
    DynamicLibrary.open('sqlcipher.dll'))  → point to SQLCipher DLL
```

The `openDatabase()` API is identical between `sqflite_sqlcipher` and `sqflite_common_ffi`, so no changes to `VaultDatabase._create()` or query logic are needed.

### Decision 2: Platform detection via `dart:io` Platform.isWindows for DB factory only

**Rationale**: The database factory must be initialized before any database call and is a one-time startup decision. `dart:io`'s `Platform.isWindows` is safe in the `main()` function (it runs before any UI code). All other platform routing (`VaultSecretStorage`, biometric options) uses `defaultTargetPlatform` from `package:flutter/foundation.dart` as already established in the codebase.

### Decision 3: Use `FlutterSecureStorage` (DPAPI) on Windows — no file-based workaround

**Rationale**: Unlike macOS where unsigned apps hit Keychain entitlement errors, `flutter_secure_storage_windows` uses DPAPI (`CryptProtectData`/`CryptUnprotectData`) which works for any standard Win32 app without special signing or entitlements. There is a [known corruption issue (#922)](https://github.com/juliansteenbakker/flutter_secure_storage/issues/922) with file-locking races, but it's infrequent and the library is actively maintained. If it becomes a problem, the existing `MacOsFileSecretStorage` AES-GCM file-based approach can be reused as a fallback.

**Alternatives considered**:
- *Use file-based AES-GCM storage on Windows*: Duplicates a working solution. Prefer leveraging the maintained `flutter_secure_storage` ecosystem first.
- *Use Windows Credential Manager directly via FFI*: More effort, no ready-made package advantage. Rejected.

### Decision 4: Guard `biometricOnly` for Windows — do NOT pass `true`

**Rationale**: Windows Hello's `UserConsentVerifier` API does not support biometric-only mode. The user can always fall back to a PIN. Passing `biometricOnly: true` on Windows causes `local_auth_windows` to throw an error. The fix is a single ternary: `biometricOnly: !Platform.isWindows`.

This means on Windows, any valid Windows Hello credential (PIN, fingerprint, face, iris) can unlock the vault. The security model is slightly relaxed, but the convenience trade-off is reasonable — Windows Hello PINs are device-local and cryptographically backed by TPM.

### Decision 5: Scaffold Windows platform directory with `flutter create`, then no manual CMake edits needed

**Rationale**: `flutter create --platforms=windows .` generates all required CMakeLists.txt, runner code, and Flutter integration files. The default scaffold works for standard Flutter apps. No custom native code or CMake modifications are needed — the Dart-side dependency changes handle everything.

## Risks / Trade-offs

| Risk | Severity | Mitigation |
|------|----------|------------|
| `flutter_secure_storage` DPAPI file corruption (#922) causes data loss | Medium | Monitor the issue; if it surfaces, switch to the existing AES-GCM file-based storage from `MacOsFileSecretStorage` which can be renamed/reused |
| `sqlcipher_library_windows` ships older SQLCipher 4.4.3 | Low | The crypto primitives used (AES-256-GCM, HMAC-SHA256) are stable and not version-dependent. The SQLCipher DLL is only used for file encryption at rest, not for application-level crypto |
| Windows Hello without `biometricOnly` allows PIN unlock | Low | Windows Hello PINs are device-backed and TPM-protected. Acceptable security posture; documented in spec |
| FFI initialization must happen before any DB call | Low | Init is one-time in `main()` — enforced by architecture; impossible to bypass |
| `share_plus` Windows share experience differs from mobile | Low | Acceptable UX trade-off — Windows share uses system share dialog |
