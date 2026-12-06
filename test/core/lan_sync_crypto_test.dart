import 'dart:convert';
import 'dart:typed_data';

import 'package:password_manager/core/sync/lan_sync_crypto.dart';
import 'package:test/test.dart';

void main() {
  test('identity generation and public key fingerprint are stable', () async {
    final crypto = LanSyncCrypto();
    final id = await crypto.generateIdentity(
      deviceId: 'dev-1',
      deviceName: 'Test Mac',
      platform: 'macos',
    );

    expect(id.deviceId, 'dev-1');
    expect(id.deviceName, 'Test Mac');
    expect(id.platform, 'macos');
    expect(base64Decode(id.publicKeyBase64).length, 32);
    expect(base64Decode(id.privateKeySeedBase64).length, 32);

    final fp1 = await crypto.publicKeyFingerprint(id.publicKeyBase64);
    final fp2 = await crypto.publicKeyFingerprint(id.publicKeyBase64);
    expect(fp1, fp2);
    expect(fp1.length, 16);
  });

  test('X25519 + HKDF derives matching session keys and 6-digit SAS', () async {
    final crypto = LanSyncCrypto();
    final clientId = await crypto.generateIdentity(
      deviceId: 'client-1',
      deviceName: 'Client',
      platform: 'android',
    );
    final serverId = await crypto.generateIdentity(
      deviceId: 'server-1',
      deviceName: 'Server',
      platform: 'macos',
    );

    final clientEph = await crypto.createEphemeralKeyPair();
    final serverEph = await crypto.createEphemeralKeyPair();
    final clientEphPub = await clientEph.extractPublicKey();
    final serverEphPub = await serverEph.extractPublicKey();

    final hello = {
      'type': 'hello',
      'proto': 'neopass-lan-sync-v1',
      'deviceId': clientId.deviceId,
      'deviceName': clientId.deviceName,
      'platform': clientId.platform,
      'edPub': clientId.publicKeyBase64,
      'ephPub': base64Encode(clientEphPub.bytes),
      'nonce': base64Encode(crypto.randomBytes(16)),
    };
    final helloAck = {
      'type': 'hello_ack',
      'proto': 'neopass-lan-sync-v1',
      'deviceId': serverId.deviceId,
      'deviceName': serverId.deviceName,
      'platform': serverId.platform,
      'edPub': serverId.publicKeyBase64,
      'ephPub': base64Encode(serverEphPub.bytes),
      'nonce': base64Encode(crypto.randomBytes(16)),
    };

    final clientTranscript = await crypto.computeTranscriptHash(
      clientHello: hello,
      serverHelloAck: helloAck,
    );
    final serverTranscript = await crypto.computeTranscriptHash(
      clientHello: hello,
      serverHelloAck: helloAck,
    );
    expect(clientTranscript, serverTranscript);

    final clientKeys = await crypto.deriveSessionKeys(
      myEphemeralKeyPair: clientEph,
      peerEphemeralPubBytes: serverEphPub.bytes,
      transcriptHash: clientTranscript,
    );
    final serverKeys = await crypto.deriveSessionKeys(
      myEphemeralKeyPair: serverEph,
      peerEphemeralPubBytes: clientEphPub.bytes,
      transcriptHash: serverTranscript,
    );

    expect(clientKeys.sasCode.length, 6);
    expect(clientKeys.sasCode, serverKeys.sasCode);
    expect(
      await clientKeys.clientToServerKey.extractBytes(),
      await serverKeys.clientToServerKey.extractBytes(),
    );
    expect(
      await clientKeys.serverToClientKey.extractBytes(),
      await serverKeys.serverToClientKey.extractBytes(),
    );
    expect(
      await clientKeys.clientToServerKey.extractBytes(),
      isNot(await clientKeys.serverToClientKey.extractBytes()),
    );

    // Mutual Ed25519 authentication
    final clientSig = await crypto.signTranscript(clientId, clientTranscript);
    expect(
      await crypto.verifyTranscriptSignature(
        publicKeyBase64: clientId.publicKeyBase64,
        transcriptHash: serverTranscript,
        signatureBytes: clientSig,
      ),
      isTrue,
    );
    expect(
      await crypto.verifyTranscriptSignature(
        publicKeyBase64: serverId.publicKeyBase64,
        transcriptHash: serverTranscript,
        signatureBytes: clientSig,
      ),
      isFalse,
    );
  });

  test('EncryptedFrameCipher protects against tampering and replay', () async {
    final crypto = LanSyncCrypto();
    final ephA = await crypto.createEphemeralKeyPair();
    final ephB = await crypto.createEphemeralKeyPair();
    final pubA = await ephA.extractPublicKey();
    final pubB = await ephB.extractPublicKey();
    final transcript = crypto.randomBytes(32);

    final keysA = await crypto.deriveSessionKeys(
      myEphemeralKeyPair: ephA,
      peerEphemeralPubBytes: pubB.bytes,
      transcriptHash: transcript,
    );
    final keysB = await crypto.deriveSessionKeys(
      myEphemeralKeyPair: ephB,
      peerEphemeralPubBytes: pubA.bytes,
      transcriptHash: transcript,
    );

    final clientCipher = EncryptedFrameCipher(keys: keysA, isClient: true);
    final serverCipher = EncryptedFrameCipher(keys: keysB, isClient: false);

    final frame1 = await clientCipher.encryptJson({'type': 'ping', 'seq': 1});
    final frame2 = await clientCipher.encryptJson({'type': 'ping', 'seq': 2});

    // Tampered copy fails authentication
    final tampered = Uint8List.fromList(frame1);
    tampered[tampered.length - 1] ^= 0xFF;
    await expectLater(
      () => serverCipher.decryptJson(tampered),
      throwsA(isA<LanSyncCryptoException>()),
    );

    // Out-of-order frame2 before frame1 is rejected
    await expectLater(
      () => serverCipher.decryptJson(frame2),
      throwsA(isA<LanSyncCryptoException>()),
    );

    // Valid frame1 succeeds (using untouched fresh copy)
    final freshKeysA = EncryptedFrameCipher(keys: keysA, isClient: true);
    final freshKeysB = EncryptedFrameCipher(keys: keysB, isClient: false);
    final valid1 = await freshKeysA.encryptJson({'type': 'hello', 'n': 1});
    final valid2 = await freshKeysA.encryptJson({'type': 'hello', 'n': 2});

    expect((await freshKeysB.decryptJson(valid1))['n'], 1);
    // Replay of frame 1 is rejected
    await expectLater(
      () => freshKeysB.decryptJson(valid1),
      throwsA(isA<LanSyncCryptoException>()),
    );
    // Frame 2 still succeeds
    expect((await freshKeysB.decryptJson(valid2))['n'], 2);

    // Reverse direction (server -> client)
    final reply = await freshKeysB.encryptJson({'ok': true});
    expect((await freshKeysA.decryptJson(reply))['ok'], isTrue);
  });
}
