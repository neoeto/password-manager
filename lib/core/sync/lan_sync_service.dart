import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:uuid/uuid.dart';

import 'lan_sync_crypto.dart';
import 'lan_sync_discovery.dart';
import 'lan_sync_engine.dart';
import 'lan_sync_models.dart';
import 'lan_sync_transport.dart';

enum LanSyncErrorCode {
  connectionFailed,
  peerBusy,
  authFailed,
  rejectedByPeer,
  cancelled,
  protocolError,
  timeout,
  vaultLocked,
}

class LanSyncException implements Exception {
  const LanSyncException(this.code, [this.detail]);

  final LanSyncErrorCode code;
  final String? detail;

  @override
  String toString() =>
      detail == null ? 'LanSyncException(${code.name})' : 'LanSyncException(${code.name}): $detail';
}

enum LanSyncStage {
  idle,
  connecting,
  verifyingPeer,
  waitingApproval,
  exchanging,
  previewing,
  applying,
  completed,
  failed,
}

typedef IncomingApprovalHandler = Future<bool> Function(
  SyncApprovalRequest request,
);
typedef OutgoingPairVerificationHandler = Future<bool> Function(
  SyncApprovalRequest request,
);
typedef PreviewConfirmationHandler = Future<List<SyncResolution>?> Function(
  SyncPreview preview,
);
typedef DekProvider = Uint8List? Function();

class LanSyncService {
  LanSyncService({
    required LanSyncStore store,
    LanSyncCrypto? crypto,
    LanSyncEngine? engine,
    LanSyncDiscovery? discovery,
    LanSyncServer? server,
    this.preferredPort = LanSyncServer.defaultPort,
  }) : _store = store,
       _crypto = crypto ?? LanSyncCrypto(),
       _engine = engine ?? const LanSyncEngine(),
       _discovery = discovery ?? LanSyncDiscovery(),
       _server = server ?? LanSyncServer();

  final LanSyncStore _store;
  final LanSyncCrypto _crypto;
  final LanSyncEngine _engine;
  final LanSyncDiscovery _discovery;
  final LanSyncServer _server;
  final int preferredPort;
  final _uuid = const Uuid();

  DekProvider? _dekProvider;
  IncomingApprovalHandler? _onIncomingApproval;
  void Function(LanSyncStage stage)? _onStageChanged;
  void Function(SyncSummary summary)? _onIncomingSyncCompleted;
  void Function(Object error)? _onIncomingSyncError;
  void Function()? _onActivity;

  LanSyncIdentity? _identity;
  String? _pubKeyFingerprint;
  FramedSocketChannel? _activeChannel;
  bool _syncInProgress = false;

  bool get isListening => _server.isRunning;
  bool get isSyncInProgress => _syncInProgress;
  int? get listenPort => _server.port;
  LanSyncIdentity? get identity => _identity;
  Stream<List<DiscoveredPeer>> get peersStream => _discovery.peersStream;
  List<DiscoveredPeer> get currentPeers => _discovery.currentPeers;

  Future<void> start({
    required Uint8List dek,
    required DekProvider dekProvider,
    required IncomingApprovalHandler onIncomingApproval,
    void Function(LanSyncStage stage)? onStageChanged,
    void Function(SyncSummary summary)? onIncomingSyncCompleted,
    void Function(Object error)? onIncomingSyncError,
    void Function()? onActivity,
  }) async {
    _dekProvider = dekProvider;
    _onIncomingApproval = onIncomingApproval;
    _onStageChanged = onStageChanged;
    _onIncomingSyncCompleted = onIncomingSyncCompleted;
    _onIncomingSyncError = onIncomingSyncError;
    _onActivity = onActivity;

    _identity = await _store.loadOrCreateSyncIdentity(dek);
    _pubKeyFingerprint = await _crypto.publicKeyFingerprint(
      _identity!.publicKeyBase64,
    );

    final actualPort = await _server.start(
      preferredPort: preferredPort,
      onConnection: _handleIncomingConnection,
    );
    await _discovery.start(
      identity: _identity!,
      pubKeyFingerprint: _pubKeyFingerprint!,
      tcpPort: actualPort,
    );
  }

  Future<void> renameLocalDevice(String name, Uint8List dek) async {
    await _store.updateLocalDeviceName(name, dek);
    _identity = await _store.loadOrCreateSyncIdentity(dek);
    _pubKeyFingerprint = await _crypto.publicKeyFingerprint(
      _identity!.publicKeyBase64,
    );
    _discovery.updateIdentity(_identity!, _pubKeyFingerprint!);
  }

  Future<void> stop() async {
    await _discovery.stop();
    await _server.stop();
    final active = _activeChannel;
    _activeChannel = null;
    if (active != null) {
      await active.close();
    }
    _syncInProgress = false;
  }

  Future<void> dispose() async {
    await stop();
    await _discovery.dispose();
  }

  Future<SyncSummary> syncWithPeer({
    required String host,
    required int port,
    required Uint8List dek,
    required OutgoingPairVerificationHandler onVerifyPairing,
    required PreviewConfirmationHandler onConfirmPreview,
    void Function(LanSyncStage stage)? onStageChanged,
  }) async {
    if (_syncInProgress) {
      throw const LanSyncException(
        LanSyncErrorCode.peerBusy,
        'Another sync session is active',
      );
    }
    _syncInProgress = true;
    void setStage(LanSyncStage s) {
      _onActivity?.call();
      onStageChanged?.call(s);
    }

    FramedSocketChannel? channel;
    try {
      setStage(LanSyncStage.connecting);
      final localIdentity =
          _identity ?? await _store.loadOrCreateSyncIdentity(dek);
      _identity = localIdentity;

      late final Socket socket;
      try {
        socket = await Socket.connect(
          host,
          port,
          timeout: const Duration(seconds: 10),
        );
      } on SocketException catch (e) {
        throw LanSyncException(LanSyncErrorCode.connectionFailed, e.message);
      } on TimeoutException {
        throw const LanSyncException(LanSyncErrorCode.timeout);
      }

      channel = FramedSocketChannel(socket);
      _activeChannel = channel;

      // 1. Plaintext X25519 handshake
      final ephPair = await _crypto.createEphemeralKeyPair();
      final ephPub = await ephPair.extractPublicKey();
      final clientNonce = base64Encode(_crypto.randomBytes(16));

      final hello = <String, Object?>{
        'type': 'hello',
        'proto': LanSyncDiscovery.protocolId,
        'deviceId': localIdentity.deviceId,
        'deviceName': localIdentity.deviceName,
        'platform': localIdentity.platform,
        'edPub': localIdentity.publicKeyBase64,
        'ephPub': base64Encode(ephPub.bytes),
        'nonce': clientNonce,
      };
      await channel.sendJsonFrame(hello);

      final helloAck = await channel.readJsonFrame(
        timeout: const Duration(seconds: 15),
      );
      if (helloAck['type'] == 'busy') {
        throw const LanSyncException(LanSyncErrorCode.peerBusy);
      }
      if (helloAck['type'] != 'hello_ack' ||
          helloAck['proto'] != LanSyncDiscovery.protocolId) {
        throw const LanSyncException(
          LanSyncErrorCode.protocolError,
          'Invalid hello_ack response',
        );
      }

      final peerDeviceId = helloAck['deviceId'] as String?;
      final peerDeviceName = helloAck['deviceName'] as String?;
      final peerPlatform = helloAck['platform'] as String? ?? 'unknown';
      final peerEdPub = helloAck['edPub'] as String?;
      final peerEphPub = helloAck['ephPub'] as String?;
      if (peerDeviceId == null ||
          peerDeviceName == null ||
          peerEdPub == null ||
          peerEphPub == null) {
        throw const LanSyncException(
          LanSyncErrorCode.protocolError,
          'Missing fields in hello_ack',
        );
      }

      final transcriptHash = await _crypto.computeTranscriptHash(
        clientHello: hello,
        serverHelloAck: helloAck,
      );
      final sessionKeys = await _crypto.deriveSessionKeys(
        myEphemeralKeyPair: ephPair,
        peerEphemeralPubBytes: base64Decode(peerEphPub),
        transcriptHash: transcriptHash,
      );
      final cipher = EncryptedFrameCipher(keys: sessionKeys, isClient: true);

      // 2. Mutual Ed25519 signature authentication over encrypted channel
      final clientSig = await _crypto.signTranscript(
        localIdentity,
        transcriptHash,
      );
      await channel.sendFrame(
        await cipher.encryptJson({
          'type': 'auth',
          'sig': base64Encode(clientSig),
          'nowUtcMs': DateTime.now().toUtc().millisecondsSinceEpoch,
        }),
      );

      final authAck = await cipher.decryptJson(
        await channel.readFrame(timeout: const Duration(seconds: 15)),
      );
      if (authAck['type'] == 'error') {
        throw LanSyncException(
          LanSyncErrorCode.authFailed,
          authAck['message'] as String?,
        );
      }
      if (authAck['type'] != 'auth_ack' || authAck['sig'] is! String) {
        throw const LanSyncException(LanSyncErrorCode.protocolError);
      }
      final serverSigValid = await _crypto.verifyTranscriptSignature(
        publicKeyBase64: peerEdPub,
        transcriptHash: transcriptHash,
        signatureBytes: base64Decode(authAck['sig'] as String),
      );
      if (!serverSigValid) {
        throw const LanSyncException(
          LanSyncErrorCode.authFailed,
          'Peer signature verification failed',
        );
      }

      // 3. Trust check + SAS pairing on untrusted/changed peer + server approval
      final existingTrust = await _store.trustedPeer(peerDeviceId);
      final isTrustedSameKey =
          existingTrust != null && existingTrust.publicKeyBase64 == peerEdPub;
      final keyChanged =
          existingTrust != null && existingTrust.publicKeyBase64 != peerEdPub;

      if (!isTrustedSameKey) {
        setStage(LanSyncStage.verifyingPeer);
        final verified = await onVerifyPairing(
          SyncApprovalRequest(
            peerDeviceId: peerDeviceId,
            peerDeviceName: peerDeviceName,
            peerPlatform: peerPlatform,
            peerHost: host,
            sasCode: sessionKeys.sasCode,
            isTrusted: false,
            keyChanged: keyChanged,
          ),
        );
        if (!verified) {
          await channel.sendFrame(
            await cipher.encryptJson({'type': 'approve', 'approved': false}),
          );
          throw const LanSyncException(LanSyncErrorCode.cancelled);
        }
      }

      setStage(LanSyncStage.waitingApproval);
      try {
        await channel.sendFrame(
          await cipher.encryptJson({'type': 'approve', 'approved': true}),
        );
      } on LanSyncTransportException {
        // Server may have already sent approve(false) and closed the socket.
      }

      final serverApprove = await cipher.decryptJson(
        await channel.readFrame(timeout: const Duration(seconds: 90)),
      );
      if (serverApprove['type'] != 'approve') {
        throw const LanSyncException(LanSyncErrorCode.protocolError);
      }
      if (serverApprove['approved'] != true) {
        throw const LanSyncException(LanSyncErrorCode.rejectedByPeer);
      }

      // Persist peer trust (reset lastSyncAtMs if key changed or brand new peer).
      final baselineSyncAtMs = isTrustedSameKey
          ? existingTrust.lastSyncAtMs
          : 0;
      await _store.saveTrustedPeer(
        TrustedSyncPeer(
          deviceId: peerDeviceId,
          deviceName: peerDeviceName,
          platform: peerPlatform,
          publicKeyBase64: peerEdPub,
          lastHost: host,
          lastPort: port,
          lastSyncAtMs: baselineSyncAtMs,
          trustedAtMs: existingTrust?.trustedAtMs ??
              DateTime.now().toUtc().millisecondsSinceEpoch,
        ),
      );

      // 4. Exchange manifests
      setStage(LanSyncStage.exchanging);
      final localEntries = await _store.entries(dek);
      final localTombstones = await _store.tombstones();
      final localManifest = await buildSyncManifest(
        entries: localEntries,
        tombstones: localTombstones,
        lastSyncAtMs: baselineSyncAtMs,
      );

      await channel.sendFrame(
        await cipher.encryptJson({
          'type': 'manifest',
          'manifest': localManifest.toJson(),
        }),
      );

      final peerManifestMsg = await cipher.decryptJson(
        await channel.readFrame(timeout: const Duration(seconds: 30)),
      );
      if (peerManifestMsg['type'] != 'manifest' ||
          peerManifestMsg['manifest'] is! Map) {
        throw const LanSyncException(LanSyncErrorCode.protocolError);
      }
      final remoteManifest = SyncManifest.fromJson(
        (peerManifestMsg['manifest'] as Map).cast<String, Object?>(),
      );

      // 5. Compute diff & exchange needed entries
      final diffResult = _engine.computeManifestDiff(
        local: localManifest,
        remote: remoteManifest,
      );
      final localEntriesById = {for (final e in localEntries) e.id: e};

      final pushPayload = [
        for (final id in diffResult.diff.pushIds.toList()..sort())
          if (localEntriesById.containsKey(id))
            vaultEntryToSyncJson(localEntriesById[id]!),
      ];
      await channel.sendFrame(
        await cipher.encryptJson({
          'type': 'entries_payload',
          'entries': pushPayload,
        }),
      );

      final peerPayloadMsg = await cipher.decryptJson(
        await channel.readFrame(timeout: const Duration(seconds: 45)),
      );
      if (peerPayloadMsg['type'] != 'entries_payload' ||
          peerPayloadMsg['entries'] is! List) {
        throw const LanSyncException(LanSyncErrorCode.protocolError);
      }
      final remoteEntries = (peerPayloadMsg['entries'] as List)
          .cast<Map<String, Object?>>()
          .map(vaultEntryFromSyncJson)
          .toList();
      final remoteEntriesById = {for (final e in remoteEntries) e.id: e};

      // Verify peer supplied every requested pullId.
      for (final id in diffResult.diff.pullIds) {
        if (!remoteEntriesById.containsKey(id)) {
          throw LanSyncException(
            LanSyncErrorCode.protocolError,
            'Missing requested entry $id from peer',
          );
        }
      }

      // 6. Preview & resolve conflicts
      setStage(LanSyncStage.previewing);
      final preview = _engine.buildSyncPreview(
        localManifest: localManifest,
        remoteManifest: remoteManifest,
        diffResult: diffResult,
        localEntriesById: localEntriesById,
        remoteEntriesById: remoteEntriesById,
      );

      final resolutions = await onConfirmPreview(preview);
      if (resolutions == null) {
        await channel.sendFrame(
          await cipher.encryptJson({'type': 'commit_plan', 'cancelled': true}),
        );
        throw const LanSyncException(LanSyncErrorCode.cancelled);
      }

      final normalizedResolutions = [
        for (final r in resolutions)
          if (r.choice == SyncConflictChoice.keepBoth &&
              r.localEntryId == r.remoteEntryId &&
              (r.cloneId == null || r.cloneId!.isEmpty))
            SyncResolution(
              localEntryId: r.localEntryId,
              remoteEntryId: r.remoteEntryId,
              choice: r.choice,
              cloneId: _uuid.v4(),
            )
          else
            r,
      ];

      final syncTimestampMs = _computeSyncTimestampMs(
        localManifest: localManifest,
        remoteManifest: remoteManifest,
      );

      setStage(LanSyncStage.applying);
      await channel.sendFrame(
        await cipher.encryptJson({
          'type': 'commit_plan',
          'cancelled': false,
          'syncTimestampMs': syncTimestampMs,
          'resolutions':
              normalizedResolutions.map((r) => r.toJson()).toList(),
        }),
      );

      final commitAck = await cipher.decryptJson(
        await channel.readFrame(timeout: const Duration(seconds: 30)),
      );
      if (commitAck['type'] != 'commit_ack' || commitAck['ok'] != true) {
        throw LanSyncException(
          LanSyncErrorCode.protocolError,
          commitAck['message'] as String?,
        );
      }

      final clientPlan = _engine.buildLocalApplyPlan(
        isInitiator: true,
        diffResult: diffResult,
        localEntriesById: localEntriesById,
        remoteEntriesById: remoteEntriesById,
        resolutions: normalizedResolutions,
        syncTimestampMs: syncTimestampMs,
      );

      await _store.applySyncChanges(
        dek: dek,
        upserts: clientPlan.upserts,
        deletions: clientPlan.deletions,
        replaceIdsWithoutTombstone: clientPlan.replaceIdsWithoutTombstone,
      );
      await _store.updatePeerLastSync(
        peerDeviceId,
        syncTimestampMs,
        host: host,
        port: port,
      );

      setStage(LanSyncStage.completed);
      return SyncSummary(
        added: clientPlan.addedCount,
        updated: clientPlan.updatedCount,
        deleted: clientPlan.deletedCount,
        pushed: pushPayload.length,
        conflictsResolved: preview.conflicts.length,
        peerDeviceName: peerDeviceName,
        syncedAt: DateTime.fromMillisecondsSinceEpoch(
          syncTimestampMs,
          isUtc: true,
        ),
      );
    } on LanSyncTransportException catch (e) {
      if (e.message.contains('Timed out')) {
        throw LanSyncException(LanSyncErrorCode.timeout, e.message);
      }
      throw LanSyncException(LanSyncErrorCode.connectionFailed, e.message);
    } on LanSyncCryptoException catch (e) {
      throw LanSyncException(LanSyncErrorCode.authFailed, e.message);
    } finally {
      _activeChannel = null;
      _syncInProgress = false;
      if (channel != null) {
        await channel.close();
      }
    }
  }

  Future<void> _handleIncomingConnection(Socket socket) async {
    final channel = FramedSocketChannel(socket);
    if (_syncInProgress) {
      try {
        await channel.sendJsonFrame({'type': 'busy'});
      } catch (_) {}
      await channel.close();
      return;
    }

    final dek = _dekProvider?.call();
    final identity = _identity;
    if (dek == null || identity == null) {
      await channel.close();
      return;
    }

    _syncInProgress = true;
    _activeChannel = channel;

    try {
      _onActivity?.call();
      _onStageChanged?.call(LanSyncStage.connecting);

      // 1. Plaintext X25519 handshake
      final hello = await channel.readJsonFrame(
        timeout: const Duration(seconds: 15),
      );
      if (hello['type'] != 'hello' ||
          hello['proto'] != LanSyncDiscovery.protocolId) {
        throw const LanSyncException(
          LanSyncErrorCode.protocolError,
          'Invalid incoming hello',
        );
      }

      final peerDeviceId = hello['deviceId'] as String?;
      final peerDeviceName = hello['deviceName'] as String?;
      final peerPlatform = hello['platform'] as String? ?? 'unknown';
      final peerEdPub = hello['edPub'] as String?;
      final peerEphPub = hello['ephPub'] as String?;
      if (peerDeviceId == null ||
          peerDeviceName == null ||
          peerEdPub == null ||
          peerEphPub == null) {
        throw const LanSyncException(
          LanSyncErrorCode.protocolError,
          'Missing fields in incoming hello',
        );
      }

      final ephPair = await _crypto.createEphemeralKeyPair();
      final ephPub = await ephPair.extractPublicKey();
      final serverNonce = base64Encode(_crypto.randomBytes(16));

      final helloAck = <String, Object?>{
        'type': 'hello_ack',
        'proto': LanSyncDiscovery.protocolId,
        'deviceId': identity.deviceId,
        'deviceName': identity.deviceName,
        'platform': identity.platform,
        'edPub': identity.publicKeyBase64,
        'ephPub': base64Encode(ephPub.bytes),
        'nonce': serverNonce,
      };
      await channel.sendJsonFrame(helloAck);

      final transcriptHash = await _crypto.computeTranscriptHash(
        clientHello: hello,
        serverHelloAck: helloAck,
      );
      final sessionKeys = await _crypto.deriveSessionKeys(
        myEphemeralKeyPair: ephPair,
        peerEphemeralPubBytes: base64Decode(peerEphPub),
        transcriptHash: transcriptHash,
      );
      final cipher = EncryptedFrameCipher(keys: sessionKeys, isClient: false);

      // 2. Mutual Ed25519 authentication
      final authMsg = await cipher.decryptJson(
        await channel.readFrame(timeout: const Duration(seconds: 15)),
      );
      if (authMsg['type'] != 'auth' || authMsg['sig'] is! String) {
        throw const LanSyncException(LanSyncErrorCode.protocolError);
      }
      final clientSigValid = await _crypto.verifyTranscriptSignature(
        publicKeyBase64: peerEdPub,
        transcriptHash: transcriptHash,
        signatureBytes: base64Decode(authMsg['sig'] as String),
      );
      if (!clientSigValid) {
        await channel.sendFrame(
          await cipher.encryptJson({
            'type': 'error',
            'message': 'Client signature invalid',
          }),
        );
        throw const LanSyncException(LanSyncErrorCode.authFailed);
      }

      final serverSig = await _crypto.signTranscript(identity, transcriptHash);
      await channel.sendFrame(
        await cipher.encryptJson({
          'type': 'auth_ack',
          'sig': base64Encode(serverSig),
          'nowUtcMs': DateTime.now().toUtc().millisecondsSinceEpoch,
        }),
      );

      // 3. Always ask user approval on receiving side (even for trusted peers).
      final existingTrust = await _store.trustedPeer(peerDeviceId);
      final isTrustedSameKey =
          existingTrust != null && existingTrust.publicKeyBase64 == peerEdPub;
      final keyChanged =
          existingTrust != null && existingTrust.publicKeyBase64 != peerEdPub;

      _onStageChanged?.call(LanSyncStage.waitingApproval);
      _onActivity?.call();
      final approvalHandler = _onIncomingApproval;
      final approved = approvalHandler == null
          ? false
          : await approvalHandler(
              SyncApprovalRequest(
                peerDeviceId: peerDeviceId,
                peerDeviceName: peerDeviceName,
                peerPlatform: peerPlatform,
                peerHost: channel.remoteAddress,
                sasCode: sessionKeys.sasCode,
                isTrusted: isTrustedSameKey,
                keyChanged: keyChanged,
              ),
            );

      await channel.sendFrame(
        await cipher.encryptJson({'type': 'approve', 'approved': approved}),
      );
      if (!approved) {
        _onStageChanged?.call(LanSyncStage.idle);
        return;
      }

      final clientApprove = await cipher.decryptJson(
        await channel.readFrame(timeout: const Duration(seconds: 90)),
      );
      if (clientApprove['type'] != 'approve' ||
          clientApprove['approved'] != true) {
        _onStageChanged?.call(LanSyncStage.idle);
        return;
      }

      final baselineSyncAtMs = isTrustedSameKey
          ? existingTrust.lastSyncAtMs
          : 0;
      await _store.saveTrustedPeer(
        TrustedSyncPeer(
          deviceId: peerDeviceId,
          deviceName: peerDeviceName,
          platform: peerPlatform,
          publicKeyBase64: peerEdPub,
          lastHost: channel.remoteAddress,
          lastPort: existingTrust?.lastPort,
          lastSyncAtMs: baselineSyncAtMs,
          trustedAtMs: existingTrust?.trustedAtMs ??
              DateTime.now().toUtc().millisecondsSinceEpoch,
        ),
      );

      // 4. Exchange manifests
      _onStageChanged?.call(LanSyncStage.exchanging);
      final currentDek = _dekProvider?.call();
      if (currentDek == null) {
        throw const LanSyncException(LanSyncErrorCode.vaultLocked);
      }

      final localEntries = await _store.entries(currentDek);
      final localTombstones = await _store.tombstones();
      final localManifest = await buildSyncManifest(
        entries: localEntries,
        tombstones: localTombstones,
        lastSyncAtMs: baselineSyncAtMs,
      );

      final peerManifestMsg = await cipher.decryptJson(
        await channel.readFrame(timeout: const Duration(seconds: 30)),
      );
      if (peerManifestMsg['type'] != 'manifest' ||
          peerManifestMsg['manifest'] is! Map) {
        throw const LanSyncException(LanSyncErrorCode.protocolError);
      }
      final remoteManifest = SyncManifest.fromJson(
        (peerManifestMsg['manifest'] as Map).cast<String, Object?>(),
      );

      await channel.sendFrame(
        await cipher.encryptJson({
          'type': 'manifest',
          'manifest': localManifest.toJson(),
        }),
      );

      // 5. Diff & exchange entries
      final diffResult = _engine.computeManifestDiff(
        local: localManifest,
        remote: remoteManifest,
      );
      final localEntriesById = {for (final e in localEntries) e.id: e};

      final peerPayloadMsg = await cipher.decryptJson(
        await channel.readFrame(timeout: const Duration(seconds: 45)),
      );
      if (peerPayloadMsg['type'] != 'entries_payload' ||
          peerPayloadMsg['entries'] is! List) {
        throw const LanSyncException(LanSyncErrorCode.protocolError);
      }
      final remoteEntries = (peerPayloadMsg['entries'] as List)
          .cast<Map<String, Object?>>()
          .map(vaultEntryFromSyncJson)
          .toList();
      final remoteEntriesById = {for (final e in remoteEntries) e.id: e};

      for (final id in diffResult.diff.pullIds) {
        if (!remoteEntriesById.containsKey(id)) {
          throw LanSyncException(
            LanSyncErrorCode.protocolError,
            'Missing requested entry $id from client',
          );
        }
      }

      final pushPayload = [
        for (final id in diffResult.diff.pushIds.toList()..sort())
          if (localEntriesById.containsKey(id))
            vaultEntryToSyncJson(localEntriesById[id]!),
      ];
      await channel.sendFrame(
        await cipher.encryptJson({
          'type': 'entries_payload',
          'entries': pushPayload,
        }),
      );

      // 6. Wait for commit_plan from initiator
      _onStageChanged?.call(LanSyncStage.previewing);
      final commitPlanMsg = await cipher.decryptJson(
        await channel.readFrame(timeout: const Duration(seconds: 120)),
      );
      if (commitPlanMsg['type'] != 'commit_plan') {
        throw const LanSyncException(LanSyncErrorCode.protocolError);
      }
      if (commitPlanMsg['cancelled'] == true) {
        _onStageChanged?.call(LanSyncStage.idle);
        return;
      }

      final applyDek = _dekProvider?.call();
      if (applyDek == null) {
        await channel.sendFrame(
          await cipher.encryptJson({
            'type': 'commit_ack',
            'ok': false,
            'message': 'Vault locked',
          }),
        );
        throw const LanSyncException(LanSyncErrorCode.vaultLocked);
      }

      _onStageChanged?.call(LanSyncStage.applying);
      final syncTimestampMs = (commitPlanMsg['syncTimestampMs'] as num).toInt();
      final rawResolutions = (commitPlanMsg['resolutions'] as List? ?? const [])
          .cast<Map<String, Object?>>();
      final serverResolutions = rawResolutions
          .map((m) => SyncResolution.fromJson(m).flippedForPeer())
          .toList();

      final serverPlan = _engine.buildLocalApplyPlan(
        isInitiator: false,
        diffResult: diffResult,
        localEntriesById: localEntriesById,
        remoteEntriesById: remoteEntriesById,
        resolutions: serverResolutions,
        syncTimestampMs: syncTimestampMs,
      );

      await _store.applySyncChanges(
        dek: applyDek,
        upserts: serverPlan.upserts,
        deletions: serverPlan.deletions,
        replaceIdsWithoutTombstone: serverPlan.replaceIdsWithoutTombstone,
      );
      await _store.updatePeerLastSync(
        peerDeviceId,
        syncTimestampMs,
        host: channel.remoteAddress,
      );

      await channel.sendFrame(
        await cipher.encryptJson({'type': 'commit_ack', 'ok': true}),
      );

      _onStageChanged?.call(LanSyncStage.completed);
      _onIncomingSyncCompleted?.call(
        SyncSummary(
          added: serverPlan.addedCount,
          updated: serverPlan.updatedCount,
          deleted: serverPlan.deletedCount,
          pushed: pushPayload.length,
          conflictsResolved: rawResolutions.length,
          peerDeviceName: peerDeviceName,
          syncedAt: DateTime.fromMillisecondsSinceEpoch(
            syncTimestampMs,
            isUtc: true,
          ),
        ),
      );
    } catch (e) {
      _onStageChanged?.call(LanSyncStage.failed);
      _onIncomingSyncError?.call(e);
    } finally {
      _activeChannel = null;
      _syncInProgress = false;
      await channel.close();
    }
  }

  int _computeSyncTimestampMs({
    required SyncManifest localManifest,
    required SyncManifest remoteManifest,
  }) {
    var maxMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    for (final item in localManifest.items) {
      if (item.updatedAtMs > maxMs) maxMs = item.updatedAtMs;
    }
    for (final item in remoteManifest.items) {
      if (item.updatedAtMs > maxMs) maxMs = item.updatedAtMs;
    }
    return maxMs;
  }
}
