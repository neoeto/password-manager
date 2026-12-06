import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'biometric_key_store.dart';

/// Legacy macOS file-based secret storage (read/delete-only for migration).
///
/// Earlier unsigned macOS builds stored `vault_db_encryption_key` in
/// `secure_store.enc` using a key derived from `Platform.localHostname`.
/// That design is deprecated because:
/// 1. `localHostname` is public/predictable metadata, not secret entropy.
/// 2. Changing the Mac's hostname breaks decryption.
///
/// New vaults wrap the SQLCipher database key inside `vault_header.json` using
/// the user's Master Password (KEK) and never write secrets here. This class is
/// kept solely to read legacy keys once during migration and delete the legacy
/// files afterward.
class MacOsFileSecretStorage implements VaultSecretStorage {
  MacOsFileSecretStorage({
    @visibleForTesting Future<Directory> Function()? supportDirectoryProvider,
    @visibleForTesting String Function()? hostnameProvider,
  }) : _supportDirectoryProvider = supportDirectoryProvider,
       _hostnameProvider = hostnameProvider;

  final Future<Directory> Function()? _supportDirectoryProvider;
  final String Function()? _hostnameProvider;

  static const _fileName = 'secure_store.enc';
  static const _metaFileName = 'secure_store.meta';

  Map<String, String>? _cache;

  Future<SecretKey> _deriveLegacyKey() async {
    final machineId = (_hostnameProvider ?? () => Platform.localHostname)();
    final salt = utf8.encode('neopass-macos-file-store-salt');

    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: 10000,
      bits: 256,
    );

    return pbkdf2.deriveKey(
      secretKey: SecretKey(utf8.encode(machineId)),
      nonce: salt,
    );
  }

  Future<Directory> _getSupportDir() {
    return (_supportDirectoryProvider ?? getApplicationSupportDirectory)();
  }

  Future<File> _getStoreFile() async {
    final dir = await _getSupportDir();
    return File('${dir.path}/$_fileName');
  }

  Future<File> _getMetaFile() async {
    final dir = await _getSupportDir();
    return File('${dir.path}/$_metaFileName');
  }

  /// Load and decrypt the legacy store from disk.
  ///
  /// Throws [StateError] if the legacy files exist but fail decryption (e.g.,
  /// hostname changed or file tampered), rather than silently returning an
  /// empty map and risking key overwrite.
  Future<Map<String, String>?> _loadLegacy() async {
    if (_cache != null) return _cache;

    final file = await _getStoreFile();
    final metaFile = await _getMetaFile();

    if (!file.existsSync() && !metaFile.existsSync()) {
      return null;
    }
    if (!file.existsSync() || !metaFile.existsSync()) {
      throw StateError(
        'Legacy macOS secret store is incomplete (missing enc or meta file).',
      );
    }

    try {
      final cipherBytes = await file.readAsBytes();
      final metaJson = jsonDecode(await metaFile.readAsString());
      final nonce = base64Decode(metaJson['nonce'] as String);
      final mac = base64Decode(metaJson['mac'] as String);

      final key = await _deriveLegacyKey();
      final algorithm = AesGcm.with256bits();

      final secretBox = SecretBox(
        Uint8List.fromList(cipherBytes),
        nonce: nonce,
        mac: Mac(mac),
      );

      final plainBytes = await algorithm.decrypt(secretBox, secretKey: key);
      final jsonStr = utf8.decode(plainBytes);
      final map = (jsonDecode(jsonStr) as Map<String, dynamic>).map(
        (k, v) => MapEntry(k, v as String),
      );
      _cache = map;
      return _cache;
    } catch (e) {
      throw StateError(
        'Failed to decrypt legacy macOS secret store (hostname may have changed): $e',
      );
    }
  }

  @override
  Future<void> write({
    required String key,
    required String value,
    required VaultSecretScope scope,
    String? promptTitle,
  }) async {
    throw UnsupportedError(
      'MacOsFileSecretStorage is legacy read/delete-only; '
      'vault keys are now protected by the master password in vault_header.json.',
    );
  }

  @override
  Future<String?> read({
    required String key,
    required VaultSecretScope scope,
    String? promptTitle,
  }) async {
    final store = await _loadLegacy();
    if (store == null) return null;
    return store[_scopedKey(key, scope)];
  }

  @override
  Future<void> delete({
    required String key,
    required VaultSecretScope scope,
  }) async {
    _cache = null;
    for (final file in [await _getStoreFile(), await _getMetaFile()]) {
      if (file.existsSync()) {
        await file.delete();
      }
    }
  }

  String _scopedKey(String key, VaultSecretScope scope) {
    if (scope == VaultSecretScope.biometricProtected) {
      return 'bio:$key';
    }
    return key;
  }
}
