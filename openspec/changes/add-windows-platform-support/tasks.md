## 1. Dependencies

- [x] 1.1 Add `sqflite_common_ffi`, `sqlite3`, and `sqlcipher_library_windows` to `pubspec.yaml` dependencies
- [x] 1.2 Run `flutter pub get` to resolve and install new packages

## 2. Windows Platform Scaffolding

- [x] 2.1 Run `flutter create --platforms=windows .` to generate `windows/` directory with CMakeLists.txt, runner, and C++ boilerplate
- [x] 2.2 Verify the scaffold builds cleanly with `flutter build windows` (unmodified app; may crash at runtime but should compile)

## 3. Database Factory for Windows (FFI)

- [x] 3.1 Add `dart:io` and `dart:ffi` imports plus `sqflite_common_ffi`, `sqlite3/open.dart`, `sqlcipher_library_windows` imports in `lib/main.dart`
- [x] 3.2 Add an initialization function that calls `sqfliteFfiInit()`, sets `databaseFactory = databaseFactoryFfi`, and overrides SQLite with `sqlcipher.dll` on Windows — guarded by `Platform.isWindows`
- [x] 3.3 Call the initialization function at the start of `main()` before `runApp()`
- [x] 3.4 Keep the existing `import 'package:sqflite_sqlcipher/sqflite.dart'` in `vault_database.dart` unchanged (the `openDatabase` API is identical)

## 4. Platform Secret Storage Routing

- [x] 4.1 Add `TargetPlatform.windows` condition in `platform_secret_storage.dart` `createPlatformSecretStorage()`: route Windows to `FlutterVaultSecretStorage` (no file-based workaround needed)
- [x] 4.2 Update `isBiometricSecurelySupported()` to return `true` for Windows (DPAPI provides adequate protection)

## 5. Biometric Key Store — Windows Options

- [x] 5.1 Add `WindowsOptions` for biometric-protected scope in `biometric_key_store.dart` `FlutterVaultSecretStorage` (mirror the macOS/iOS/Android options pattern)
- [x] 5.2 Wire Windows options into the `write()`, `read()`, and `delete()` methods via `wOptions` parameter

## 6. BiometricOnly Guard for Windows

- [x] 6.1 Add `dart:io` import to `vault_repository.dart`
- [x] 6.2 Guard `biometricOnly: true` with `!Platform.isWindows` in `_authenticateWithBiometrics()` method
- [x] 6.3 Guard `biometricOnly: true` in `_LocalVaultResetBiometricAuthenticator.authenticateForReset()` method

## 7. App Icon for Windows

- [x] 7.1 Add `windows: true` to the `flutter_launcher_icons` section in `pubspec.yaml`
- [x] 7.2 Run `flutter pub run flutter_launcher_icons` to generate Windows app icons

## 8. Build Verification

- [ ] 8.1 Run `flutter build windows` and verify no compilation errors (**requires: Developer Mode enabled in Windows Settings → Privacy & Security → For developers**)
- [ ] 8.2 Launch the built `.exe` and verify the vault creation flow works end-to-end
- [ ] 8.3 Verify vault unlock with master password works
- [ ] 8.4 Verify biometric unlock (Windows Hello) works
- [ ] 8.5 Verify backup export/import works
- [ ] 8.6 Verify WebDAV backup sync works
- [ ] 8.7 Verify language switching (Chinese/English) works
- [ ] 8.8 Verify auto-lock timer works
