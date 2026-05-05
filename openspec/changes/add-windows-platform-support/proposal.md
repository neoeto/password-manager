## Why

The app currently targets Android, iOS, and macOS. Windows is the missing major desktop platform. Adding Windows support lets users manage their password vault natively on Windows machines with full encryption (SQLCipher), secure credential storage (DPAPI), and biometric unlock (Windows Hello).

## What Changes

- Add `windows/` platform directory with CMake build system (scaffolded via `flutter create --platforms=windows`)
- Add `sqflite_common_ffi`, `sqlite3`, and `sqlcipher_library_windows` dependencies for encrypted SQLite on Windows via FFI (replacing the platform-channel-based `sqflite_sqlcipher` which lacks Windows support)
- Conditional database factory initialization: use FFI backend on Windows, keep platform channel on mobile/macOS
- Route Windows to `FlutterSecureStorage` (backed by DPAPI) in `platform_secret_storage.dart` — no Keychain-style workaround needed
- Guard `biometricOnly: true` in `local_auth` calls for Windows (Windows Hello does not support restricting to biometrics only; PIN fallback is always allowed)
- Add Windows platform options (`WindowsOptions`) for biometric-protected secure storage
- Configure `flutter_launcher_icons` to generate Windows app icon
- Add Windows-specific locale directories for `flutter_localizations`

## Capabilities

### New Capabilities

- `windows-platform-support`: Adds Windows as a target platform with encrypted local database (SQLCipher via FFI), secure storage (DPAPI), biometric unlock (Windows Hello), auto-lock, import/export, WebDAV backup, and all existing app functionality.

### Modified Capabilities

- `vault-bootstrap-and-unlock`: On Windows, biometric authentication cannot enforce `biometricOnly` — Windows Hello always allows PIN/credential fallback. The biometric unlock flow must accept any valid Windows credential (fingerprint, face, iris, or PIN) as sufficient authentication.

## Impact

- **New dependencies**: `sqflite_common_ffi`, `sqlite3` (for FFI SQLite), `sqlcipher_library_windows` (provides `sqlcipher.dll`)
- **Modified Dart files**: `vault_database.dart` (conditional DB factory), `platform_secret_storage.dart` (Windows branch), `biometric_key_store.dart` (Windows secure storage options), `vault_repository.dart` (biometricOnly guard)
- **New platform files**: `windows/CMakeLists.txt`, `windows/runner/`, `windows/flutter/` — standard Flutter Windows scaffold
- **Build requirements**: Visual Studio 2022 or Build Tools with C++ CMake workload, Windows 10 SDK
