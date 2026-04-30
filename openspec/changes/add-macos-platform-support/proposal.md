## Why

The password manager currently targets Android and iOS only. Users on macOS cannot run the app natively. Since all critical dependencies (sqflite_sqlcipher, flutter_secure_storage, local_auth, share_plus, path_provider, url_launcher) already ship macOS platform plugins, adding macOS support is straightforward and unlocks a desktop audience without rewriting application code.

## What Changes

- Generate the `macos/` platform directory via `flutter create --platforms=macos .`
- Configure macOS sandbox entitlements so networking (WebDAV sync), Keychain access (secure storage), and file export (share_plus) work correctly in both Debug and Release builds.
- Add `NSAppTransportSecurity` to macOS `Info.plist` to allow HTTP connections to user-configured WebDAV servers.
- Extend `FlutterVaultSecretStorage` to pass `mOptions` (macOS Keychain options) so biometric-protected storage works via Touch ID on macOS.
- Set a sensible default window size and minimum size in `MainFlutterWindow.swift`.
- Verify the app compiles and runs with `flutter build macos`.

## Capabilities

### New Capabilities

- `macos-platform`: The app can be compiled and run as a native macOS desktop application with full feature parity (vault CRUD, password generation, biometric unlock via Touch ID, WebDAV backup, settings).

### Modified Capabilities

- `vault-bootstrap-and-unlock`: Biometric unlock now works on macOS via Touch ID in addition to iOS Face ID / Android biometrics.
- `vault-settings-and-recovery`: WebDAV backup and export function correctly under macOS sandbox constraints.

## Impact

- New `macos/` directory with Xcode project, Podfile, entitlements, and Info.plist
- Small change in `lib/core/security/biometric_key_store.dart` to add macOS Keychain options
- No changes to existing Android/iOS behavior
