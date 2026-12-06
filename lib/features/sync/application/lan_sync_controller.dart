import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/sync/lan_sync_discovery.dart';
import '../../../core/sync/lan_sync_models.dart';
import '../../../core/sync/lan_sync_service.dart';
import '../../bootstrap/application/vault_controller.dart';

class LanSyncController extends ChangeNotifier {
  LanSyncController(
    this._vaultController, {
    LanSyncService? service,
  }) : _service = service ?? LanSyncService(store: _vaultController.syncStore) {
    _vaultController.addListener(_handleVaultChanged);
  }

  final VaultController _vaultController;
  final LanSyncService _service;

  StreamSubscription<List<DiscoveredPeer>>? _peersSub;
  bool _disposed = false;

  IncomingApprovalHandler? incomingApprovalDelegate;
  void Function(SyncSummary summary)? onIncomingSyncCompletedUi;
  void Function(LanSyncErrorCode code, String? detail)? onIncomingSyncErrorUi;

  LanSyncStage stage = LanSyncStage.idle;
  LanSyncIdentity? identity;
  List<String> localAddresses = const [];
  int? listenPort;
  List<DiscoveredPeer> discoveredPeers = const [];
  List<TrustedSyncPeer> trustedPeers = const [];
  SyncSummary? lastSummary;
  LanSyncErrorCode? errorCode;
  String? errorDetail;

  bool get isListening => _service.isListening;
  bool get busy => _service.isSyncInProgress;

  Future<void> start() async {
    final dek = _vaultController.currentDekIfUnlocked();
    if (dek == null) {
      errorCode = LanSyncErrorCode.vaultLocked;
      _safeNotify();
      return;
    }
    errorCode = null;
    errorDetail = null;

    await _peersSub?.cancel();
    _peersSub = _service.peersStream.listen((peers) {
      discoveredPeers = peers;
      _safeNotify();
    });

    try {
      await _service.start(
        dek: dek,
        dekProvider: _vaultController.currentDekIfUnlocked,
        onIncomingApproval: (request) {
          final handler = incomingApprovalDelegate;
          if (handler == null) return Future.value(false);
          return handler(request);
        },
        onStageChanged: (nextStage) {
          stage = nextStage;
          _safeNotify();
        },
        onIncomingSyncCompleted: (summary) {
          unawaited(_onSyncFinished(summary, isIncoming: true));
        },
        onIncomingSyncError: (err) {
          final mapped = _mapError(err);
          errorCode = mapped.code;
          errorDetail = mapped.detail;
          stage = LanSyncStage.failed;
          _safeNotify();
          onIncomingSyncErrorUi?.call(mapped.code, mapped.detail);
        },
        onActivity: _vaultController.registerActivity,
      );

      identity = _service.identity;
      listenPort = _service.listenPort;
      discoveredPeers = _service.currentPeers;
      localAddresses = await listLocalLanAddresses();
      trustedPeers = await _vaultController.syncStore.trustedPeers();
      _safeNotify();
    } catch (e) {
      final mapped = _mapError(e);
      errorCode = mapped.code;
      errorDetail = mapped.detail;
      _safeNotify();
    }
  }

  Future<void> stop() async {
    await _peersSub?.cancel();
    _peersSub = null;
    await _service.stop();
    discoveredPeers = const [];
    listenPort = null;
    stage = LanSyncStage.idle;
    _safeNotify();
  }

  Future<void> toggleListening(bool enabled) async {
    if (enabled) {
      await start();
    } else {
      await stop();
    }
  }

  Future<void> refreshNetworkInfo() async {
    localAddresses = await listLocalLanAddresses();
    trustedPeers = await _vaultController.syncStore.trustedPeers();
    _safeNotify();
  }

  Future<void> renameDevice(String name) async {
    final dek = _vaultController.currentDekIfUnlocked();
    if (dek == null) return;
    await _service.renameLocalDevice(name, dek);
    identity = _service.identity;
    _safeNotify();
  }

  Future<void> removeTrustedPeer(String deviceId) async {
    await _vaultController.syncStore.removeTrustedPeer(deviceId);
    trustedPeers = await _vaultController.syncStore.trustedPeers();
    _safeNotify();
  }

  Future<SyncSummary?> syncWithPeer({
    required String host,
    required int port,
    required OutgoingPairVerificationHandler onVerifyPairing,
    required PreviewConfirmationHandler onConfirmPreview,
  }) async {
    final dek = _vaultController.currentDekIfUnlocked();
    if (dek == null) {
      errorCode = LanSyncErrorCode.vaultLocked;
      _safeNotify();
      return null;
    }

    errorCode = null;
    errorDetail = null;
    stage = LanSyncStage.connecting;
    _safeNotify();

    try {
      final summary = await _service.syncWithPeer(
        host: host,
        port: port,
        dek: dek,
        onVerifyPairing: onVerifyPairing,
        onConfirmPreview: onConfirmPreview,
        onStageChanged: (nextStage) {
          stage = nextStage;
          _safeNotify();
        },
      );
      await _onSyncFinished(summary, isIncoming: false);
      return summary;
    } catch (e) {
      final mapped = _mapError(e);
      errorCode = mapped.code;
      errorDetail = mapped.detail;
      stage = mapped.code == LanSyncErrorCode.cancelled
          ? LanSyncStage.idle
          : LanSyncStage.failed;
      _safeNotify();
      return null;
    }
  }

  Future<void> _onSyncFinished(
    SyncSummary summary, {
    required bool isIncoming,
  }) async {
    lastSummary = summary;
    errorCode = null;
    errorDetail = null;
    stage = LanSyncStage.completed;
    try {
      if (_vaultController.unlocked) {
        await _vaultController.refreshEntries();
      }
      trustedPeers = await _vaultController.syncStore.trustedPeers();
    } catch (_) {}
    _safeNotify();
    if (isIncoming) {
      onIncomingSyncCompletedUi?.call(summary);
    }
  }

  ({LanSyncErrorCode code, String? detail}) _mapError(Object error) {
    if (error is LanSyncException) {
      return (code: error.code, detail: error.detail);
    }
    return (code: LanSyncErrorCode.protocolError, detail: error.toString());
  }

  void _handleVaultChanged() {
    if (!_vaultController.unlocked &&
        (isListening || stage != LanSyncStage.idle)) {
      unawaited(stop());
    }
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _vaultController.removeListener(_handleVaultChanged);
    unawaited(_peersSub?.cancel());
    unawaited(_service.dispose());
    super.dispose();
  }
}
