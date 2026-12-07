import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'android_biometric_keystore_storage.dart';
import 'biometric_key_store.dart';
import 'macos_file_secret_storage.dart';

/// Creates the appropriate [VaultSecretStorage] for the current platform.
///
/// On macOS without Apple code signing, returns legacy read/delete-only
/// [MacOsFileSecretStorage] solely to migrate and remove pre-v2 database keys
/// (new vaults derive/unwrap the SQLCipher database key via the master password
/// in `vault_header.json` and do not write to secret storage on macOS).
/// On Android, routes `biometricProtected` storage through native
/// `BiometricPrompt` + KeyStore `CryptoObject` via
/// [AndroidBiometricVaultSecretStorage] while keeping `standard` storage on
/// [FlutterSecureStorage]. On iOS and Windows, uses [FlutterSecureStorage].
VaultSecretStorage createPlatformSecretStorage() {
  if (defaultTargetPlatform == TargetPlatform.macOS) {
    return MacOsFileSecretStorage();
  }
  if (defaultTargetPlatform == TargetPlatform.android) {
    return AndroidBiometricVaultSecretStorage(
      standardStorage: const FlutterVaultSecretStorage(FlutterSecureStorage()),
    );
  }
  // iOS, Windows — use FlutterSecureStorage natively
  return const FlutterVaultSecretStorage(FlutterSecureStorage());
}

/// Whether the current platform provides hardware-backed biometric protection
/// for stored secrets.
///
/// On macOS without proper code signing, the file-based storage cannot
/// enforce biometric access control, so biometric unlock is disabled to
/// prevent the DEK from being stored without adequate protection.
///
/// On Windows, `flutter_secure_storage_windows` encrypts `.secure` files with
/// an AES-128 key stored in Windows Credential Manager (session-level DPAPI),
/// which does not enforce Windows Hello / TPM authentication on read — any
/// process running under the same Windows user can decrypt stored secrets
/// without triggering Windows Hello or knowing the master password. Until
/// Windows Hello `KeyCredentialManager` (TPM-backed) wrapping is implemented,
/// biometric DEK storage is disabled on Windows as well.
bool isBiometricSecurelySupported() {
  return defaultTargetPlatform != TargetPlatform.macOS &&
      defaultTargetPlatform != TargetPlatform.windows;
}
