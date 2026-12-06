import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'lan_sync_models.dart';

class LanSyncCryptoException implements Exception {
  const LanSyncCryptoException(this.message);

  final String message;

  @override
  String toString() => 'LanSyncCryptoException: $message';
}

class LanSyncSessionKeys {
  const LanSyncSessionKeys({
    required this.clientToServerKey,
    required this.serverToClientKey,
    required this.sasCode,
  });

  final SecretKey clientToServerKey;
  final SecretKey serverToClientKey;
  final String sasCode;
}

class LanSyncCrypto {
  LanSyncCrypto({Random? random}) : _random = random ?? Random.secure();

  final Random _random;
  final _ed25519 = Ed25519();
  final _x25519 = X25519();
  final _sha256 = Sha256();
  final _hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 68);

  static final _hkdfInfo = utf8.encode('neopass-lan-sync-v1');

  Uint8List randomBytes(int count) {
    return Uint8List.fromList(
      List<int>.generate(count, (_) => _random.nextInt(256)),
    );
  }

  Future<LanSyncIdentity> generateIdentity({
    required String deviceId,
    required String deviceName,
    String? platform,
  }) async {
    final seed = randomBytes(32);
    final keyPair = await _ed25519.newKeyPairFromSeed(seed);
    final pubKey = await keyPair.extractPublicKey();
    return LanSyncIdentity(
      deviceId: deviceId,
      deviceName: deviceName,
      platform: platform ?? currentLanPlatformName(),
      publicKeyBase64: base64Encode(pubKey.bytes),
      privateKeySeedBase64: base64Encode(seed),
    );
  }

  Future<String> publicKeyFingerprint(String publicKeyBase64) async {
    final digest = await _sha256.hash(base64Decode(publicKeyBase64));
    return bytesToHex(digest.bytes.sublist(0, 8));
  }

  Future<SimpleKeyPair> createEphemeralKeyPair() {
    return _x25519.newKeyPair();
  }

  Future<List<int>> computeTranscriptHash({
    required Map<String, Object?> clientHello,
    required Map<String, Object?> serverHelloAck,
  }) async {
    final canonical = jsonEncode({
      'c': _canonicalHelloTuple(clientHello),
      's': _canonicalHelloTuple(serverHelloAck),
    });
    final digest = await _sha256.hash(utf8.encode(canonical));
    return digest.bytes;
  }

  List<Object?> _canonicalHelloTuple(Map<String, Object?> msg) => [
    msg['type'],
    msg['proto'],
    msg['deviceId'],
    msg['deviceName'],
    msg['platform'],
    msg['edPub'],
    msg['ephPub'],
    msg['nonce'],
  ];

  Future<LanSyncSessionKeys> deriveSessionKeys({
    required SimpleKeyPair myEphemeralKeyPair,
    required List<int> peerEphemeralPubBytes,
    required List<int> transcriptHash,
  }) async {
    if (peerEphemeralPubBytes.length != 32) {
      throw const LanSyncCryptoException('Invalid peer X25519 public key length');
    }
    final peerPublicKey = SimplePublicKey(
      peerEphemeralPubBytes,
      type: KeyPairType.x25519,
    );
    final sharedSecret = await _x25519.sharedSecretKey(
      keyPair: myEphemeralKeyPair,
      remotePublicKey: peerPublicKey,
    );
    final derived = await _hkdf.deriveKey(
      secretKey: sharedSecret,
      nonce: transcriptHash,
      info: _hkdfInfo,
    );
    final bytes = await derived.extractBytes();
    if (bytes.length < 68) {
      throw const LanSyncCryptoException('Insufficient HKDF output length');
    }
    final c2sKey = SecretKey(bytes.sublist(0, 32));
    final s2cKey = SecretKey(bytes.sublist(32, 64));
    final sasRaw =
        ((bytes[64] << 24) |
            (bytes[65] << 16) |
            (bytes[66] << 8) |
            bytes[67]) &
        0xFFFFFFFF;
    final sasCode = (sasRaw % 1000000).toString().padLeft(6, '0');
    return LanSyncSessionKeys(
      clientToServerKey: c2sKey,
      serverToClientKey: s2cKey,
      sasCode: sasCode,
    );
  }

  Future<List<int>> signTranscript(
    LanSyncIdentity identity,
    List<int> transcriptHash,
  ) async {
    final seed = base64Decode(identity.privateKeySeedBase64);
    final keyPair = await _ed25519.newKeyPairFromSeed(seed);
    final signature = await _ed25519.sign(transcriptHash, keyPair: keyPair);
    return signature.bytes;
  }

  Future<bool> verifyTranscriptSignature({
    required String publicKeyBase64,
    required List<int> transcriptHash,
    required List<int> signatureBytes,
  }) async {
    final pubBytes = base64Decode(publicKeyBase64);
    if (pubBytes.length != 32 || signatureBytes.length != 64) {
      return false;
    }
    final signature = Signature(
      signatureBytes,
      publicKey: SimplePublicKey(pubBytes, type: KeyPairType.ed25519),
    );
    return _ed25519.verify(transcriptHash, signature: signature);
  }
}

/// Authenticated and replay-protected encrypted JSON frame codec using AES-256-GCM.
class EncryptedFrameCipher {
  EncryptedFrameCipher({
    required LanSyncSessionKeys keys,
    required this.isClient,
  }) : _sendKey = isClient ? keys.clientToServerKey : keys.serverToClientKey,
       _recvKey = isClient ? keys.serverToClientKey : keys.clientToServerKey;

  final bool isClient;
  final SecretKey _sendKey;
  final SecretKey _recvKey;
  final _aes = AesGcm.with256bits();

  int _sendCounter = 0;
  int _recvCounter = 0;

  int get _sendDirection => isClient ? 1 : 2;
  int get _recvDirection => isClient ? 2 : 1;

  Future<Uint8List> encryptJson(Map<String, Object?> payload) async {
    _sendCounter += 1;
    final counter = _sendCounter;
    final nonce = _buildNonce(_sendDirection, counter);
    final aad = _buildAad(_sendDirection, counter);
    final clear = utf8.encode(jsonEncode(payload));
    final box = await _aes.encrypt(
      clear,
      secretKey: _sendKey,
      nonce: nonce,
      aad: aad,
    );

    final out = ByteData(8 + 16 + box.cipherText.length);
    out.setUint64(0, counter, Endian.big);
    final bytes = out.buffer.asUint8List();
    bytes.setRange(8, 24, box.mac.bytes);
    bytes.setRange(24, bytes.length, box.cipherText);
    return bytes;
  }

  Future<Map<String, Object?>> decryptJson(Uint8List frame) async {
    if (frame.length < 24) {
      throw const LanSyncCryptoException('Encrypted frame too short');
    }
    final view = ByteData.sublistView(frame);
    final counter = view.getUint64(0, Endian.big);
    if (counter != _recvCounter + 1) {
      throw LanSyncCryptoException(
        'Unexpected frame counter: expected ${_recvCounter + 1}, got $counter',
      );
    }

    final macBytes = frame.sublist(8, 24);
    final cipherText = frame.sublist(24);
    final nonce = _buildNonce(_recvDirection, counter);
    final aad = _buildAad(_recvDirection, counter);

    try {
      final clear = await _aes.decrypt(
        SecretBox(cipherText, nonce: nonce, mac: Mac(macBytes)),
        secretKey: _recvKey,
        aad: aad,
      );
      _recvCounter = counter;
      final decoded = jsonDecode(utf8.decode(clear));
      if (decoded is! Map) {
        throw const LanSyncCryptoException('Decrypted frame is not a JSON object');
      }
      return decoded.cast<String, Object?>();
    } on SecretBoxAuthenticationError {
      throw const LanSyncCryptoException('Frame authentication failed');
    }
  }

  static Uint8List _buildNonce(int direction, int counter) {
    final data = ByteData(12);
    data.setUint32(0, direction, Endian.big);
    data.setUint64(4, counter, Endian.big);
    return data.buffer.asUint8List();
  }

  static Uint8List _buildAad(int direction, int counter) {
    final data = ByteData(9);
    data.setUint64(0, counter, Endian.big);
    data.setUint8(8, direction);
    return data.buffer.asUint8List();
  }
}
