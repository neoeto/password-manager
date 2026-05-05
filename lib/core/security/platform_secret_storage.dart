import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'biometric_key_store.dart';
import 'macos_file_secret_storage.dart';

/// Creates the appropriate [VaultSecretStorage] for the current platform.
///
/// On macOS, uses file-based encrypted storage to avoid Keychain issues
/// with unsigned (ad-hoc) builds. On Windows, uses DPAPI-backed
/// [FlutterSecureStorage]. On iOS/Android, uses the system Keychain /
/// EncryptedSharedPreferences via [FlutterSecureStorage].
VaultSecretStorage createPlatformSecretStorage() {
  if (defaultTargetPlatform == TargetPlatform.macOS) {
    return MacOsFileSecretStorage();
  }
  // iOS, Android, Windows — all use FlutterSecureStorage natively
  return const FlutterVaultSecretStorage(FlutterSecureStorage());
}

/// Whether the current platform provides hardware-backed biometric protection
/// for stored secrets.
///
/// On macOS without proper code signing, the file-based storage cannot
/// enforce biometric access control, so biometric unlock is disabled to
/// prevent the DEK from being stored without adequate protection.
/// On Windows, DPAPI provides sufficient protection for credential storage.
bool isBiometricSecurelySupported() {
  return defaultTargetPlatform != TargetPlatform.macOS;
}
