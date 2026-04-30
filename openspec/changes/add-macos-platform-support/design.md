## Context

This Flutter password manager app currently supports Android and iOS. All native plugin dependencies already include macOS platform support. The primary work is platform scaffolding (generating the macOS runner), sandbox configuration, and a small code fix to ensure `flutter_secure_storage` passes macOS-specific Keychain options for biometric-protected storage.

The app's UI uses Material 3 with `ConstrainedBox(maxWidth: 440)` on auth screens and standard `ListView`-based layouts elsewhere. These render acceptably on desktop without modification. Desktop-optimized UI (NavigationRail, keyboard shortcuts, right-click context menus) is explicitly out of scope for this change and can be iterated on later.

## Goals / Non-Goals

**Goals:**
- Generate the macOS platform directory and verify it builds successfully
- Configure sandbox entitlements for network access, file export, and Keychain
- Allow HTTP (non-TLS) connections for WebDAV servers that don't use HTTPS
- Ensure biometric-protected secure storage works on macOS via Touch ID
- Set appropriate window size constraints for the password manager UI

**Non-Goals:**
- Desktop-specific UI adaptations (NavigationRail, keyboard shortcuts, right-click menus)
- macOS App Store distribution (code signing, notarization, provisioning profiles)
- Adding new macOS-only features (e.g., menu bar integration, Touch Bar)
- Changing CocoaPods installation — that is a developer environment prerequisite

## Decisions

### 1. Generate macOS platform with `flutter create --platforms=macos .`

This is the standard Flutter approach for adding a new platform to an existing project. It generates the full `macos/` directory including Xcode workspace, Podfile, entitlements files, and Swift runner code without modifying any existing files.

**Why this approach:**
- Official Flutter tooling, generates correct boilerplate for the current Flutter version
- Does not touch existing `android/`, `ios/`, or `lib/` code
- Podfile is automatically configured to reference all plugins that declare macOS support

### 2. Entitlements configuration

Two entitlements files control sandbox permissions:

| File | Used In | Changes Needed |
|------|---------|----------------|
| `DebugProfile.entitlements` | Debug, Profile | Add `files.user-selected.read-write` |
| `Release.entitlements` | Release | Add `network.client` + `files.user-selected.read-write` |

**Critical detail:** The default Flutter template includes `network.client` in DebugProfile (for hot reload) but **not** in Release. Without adding it, WebDAV sync silently fails in release builds.

`files.user-selected.read-write` is needed for `share_plus` to export backup files to user-chosen locations outside the sandbox container.

### 3. Add `mOptions` to `FlutterVaultSecretStorage`

`flutter_secure_storage` accepts separate options per platform: `aOptions` (Android), `iOptions` (iOS), `mOptions` (macOS). The current code only passes `aOptions` and `iOptions`. Without `mOptions`, standard Keychain read/write works on macOS, but biometric-protected entries (`VaultSecretScope.biometricProtected`) fall back to default Keychain behavior without Touch ID protection.

The fix adds a `_macOSOptions` method that returns appropriate `MacOsOptions` with Keychain accessibility and access control flags mirroring the iOS configuration. Since both iOS and macOS use Apple Keychain, the options are semantically equivalent.

### 4. Window size: 480×800 default, 400×600 minimum

The app's UI was designed for mobile screens. A 480×800 default window matches a phone-like aspect ratio and works well with the existing layout constraints. The 400×600 minimum prevents the UI from becoming unusable at very small sizes.

**Why these dimensions:**
- `AuthScaffold` uses `maxWidth: 440` — a 480px window gives slight padding
- `NavigationBar` and `ListView` layouts work naturally at these proportions
- Users can freely resize larger if desired

## Risks / Trade-offs

- **No desktop UI polish** → Acceptable for v1; bottom navigation bar and pull-to-refresh work but feel mobile-centric on desktop. Can iterate in a follow-up change.
- **CocoaPods must be installed** → A prerequisite, not handled by this change. `flutter doctor` already flags this clearly.
- **NSAllowsArbitraryLoads = true is broad** → Mirrors the existing iOS configuration. Needed because users may configure non-HTTPS WebDAV servers. The correct long-term fix would be `NSExceptionDomains` per user-configured server, but that requires runtime entitlement management which macOS doesn't support.
- **Biometric options on macOS are less battle-tested** → Touch ID on macOS is well-supported by `flutter_secure_storage_darwin`, but edge cases (e.g., external keyboard with Touch ID, clamshell mode) should be tested manually.
