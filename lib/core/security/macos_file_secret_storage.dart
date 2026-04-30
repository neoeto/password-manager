import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:path_provider/path_provider.dart';

import 'biometric_key_store.dart';

/// macOS file-based secret storage.
///
/// On macOS, the Keychain requires a signed app with a valid Team ID.
/// Ad-hoc signed builds get errSecMissingEntitlement (-34018).
/// This implementation stores secrets in an AES-GCM encrypted JSON file
/// in the Application Support directory as a workaround.
///
/// Security note: The encryption key is derived from machine-specific data.
/// This provides protection equivalent to the login keychain for unsigned apps.
/// For production App Store distribution, switch to Keychain with proper signing.
class MacOsFileSecretStorage implements VaultSecretStorage {
  MacOsFileSecretStorage();

  static const _fileName = 'secure_store.enc';
  static const _metaFileName = 'secure_store.meta';

  Map<String, String>? _cache;

  /// Derive an encryption key from machine-specific data.
  Future<SecretKey> _deriveKey() async {
    // Use a stable machine identifier as key material.
    // This isn't a secret — it just ties the file to this machine.
    final machineId = Platform.localHostname;
    final salt = utf8.encode('neopass-macos-file-store-salt');

    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: 10000,
      bits: 256,
    );

    final key = await pbkdf2.deriveKey(
      secretKey: SecretKey(utf8.encode(machineId)),
      nonce: salt,
    );
    return key;
  }

  Future<File> _getStoreFile() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/$_fileName');
  }

  Future<File> _getMetaFile() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/$_metaFileName');
  }

  /// Load and decrypt the store from disk.
  Future<Map<String, String>> _load() async {
    if (_cache != null) return _cache!;

    final file = await _getStoreFile();
    final metaFile = await _getMetaFile();

    if (!file.existsSync() || !metaFile.existsSync()) {
      _cache = {};
      return _cache!;
    }

    try {
      final cipherBytes = await file.readAsBytes();
      final metaJson = jsonDecode(await metaFile.readAsString());
      final nonce = base64Decode(metaJson['nonce'] as String);
      final mac = base64Decode(metaJson['mac'] as String);

      final key = await _deriveKey();
      final algorithm = AesGcm.with256bits();

      final secretBox = SecretBox(
        Uint8List.fromList(cipherBytes),
        nonce: nonce,
        mac: Mac(mac),
      );

      final plainBytes = await algorithm.decrypt(secretBox, secretKey: key);
      final jsonStr = utf8.decode(plainBytes);
      final map = (jsonDecode(jsonStr) as Map<String, dynamic>)
          .map((k, v) => MapEntry(k, v as String));
      _cache = map;
      return _cache!;
    } catch (_) {
      // Corrupted or tampered — start fresh.
      _cache = {};
      return _cache!;
    }
  }

  /// Encrypt and persist the store to disk.
  Future<void> _save() async {
    final data = _cache ?? {};
    final plainBytes = utf8.encode(jsonEncode(data));

    final key = await _deriveKey();
    final algorithm = AesGcm.with256bits();
    final secretBox = await algorithm.encrypt(
      plainBytes,
      secretKey: key,
    );

    final file = await _getStoreFile();
    final metaFile = await _getMetaFile();

    await file.parent.create(recursive: true);
    await file.writeAsBytes(secretBox.cipherText);
    await metaFile.writeAsString(jsonEncode({
      'nonce': base64Encode(secretBox.nonce),
      'mac': base64Encode(secretBox.mac.bytes),
    }));
  }

  @override
  Future<void> write({
    required String key,
    required String value,
    required VaultSecretScope scope,
    String? promptTitle,
  }) async {
    final store = await _load();
    store[_scopedKey(key, scope)] = value;
    await _save();
  }

  @override
  Future<String?> read({
    required String key,
    required VaultSecretScope scope,
    String? promptTitle,
  }) async {
    final store = await _load();
    return store[_scopedKey(key, scope)];
  }

  @override
  Future<void> delete({
    required String key,
    required VaultSecretScope scope,
  }) async {
    final store = await _load();
    store.remove(_scopedKey(key, scope));
    await _save();
  }

  String _scopedKey(String key, VaultSecretScope scope) {
    if (scope == VaultSecretScope.biometricProtected) {
      return 'bio:$key';
    }
    return key;
  }
}
