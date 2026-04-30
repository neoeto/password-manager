## 1. Generate macOS platform scaffolding

- [x] 1.1 Run `flutter create --platforms=macos .` to generate the `macos/` directory with Xcode project, Podfile, entitlements, and Swift runner.
- [x] 1.2 Update `.metadata` to reflect macOS as a supported platform.

## 2. Configure macOS sandbox entitlements

- [x] 2.1 Add `com.apple.security.network.client` to `Release.entitlements` to enable outbound network access for WebDAV sync in release builds.
- [x] 2.2 Add `com.apple.security.files.user-selected.read-write` to both `DebugProfile.entitlements` and `Release.entitlements` to support file export via share_plus.

## 3. Configure macOS Info.plist

- [x] 3.1 Add `NSAppTransportSecurity` with `NSAllowsArbitraryLoads = true` to `macos/Runner/Info.plist` to allow HTTP connections to user-configured WebDAV servers.

## 4. Add macOS Keychain options to FlutterVaultSecretStorage

- [x] 4.1 Add `_macOSOptions` method to `FlutterVaultSecretStorage` in `lib/core/security/biometric_key_store.dart` that returns `MacOsOptions` with biometric access control flags for the `biometricProtected` scope.
- [x] 4.2 Pass `mOptions` parameter in all `_storage.write()`, `_storage.read()`, and `_storage.delete()` calls.

## 5. Set macOS window size

- [x] 5.1 Configure default window size (480×800) and minimum window size (400×600) in `macos/Runner/MainFlutterWindow.swift`.

## 6. Build verification

- [x] 6.1 Run `flutter build macos` and verify the build completes successfully.
- [x] 6.2 Verified: Built build/macos/Build/Products/Release/password_manager.app (50.6MB)
