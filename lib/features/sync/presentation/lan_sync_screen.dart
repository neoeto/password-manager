import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/layout/responsive.dart';
import '../../../core/security/secure_clipboard_service.dart';
import '../../../core/sync/lan_sync_models.dart';
import '../../../core/sync/lan_sync_service.dart';
import '../../../core/sync/lan_sync_transport.dart';
import '../../../core/theme/app_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../../main.dart';
import '../application/lan_sync_controller.dart';

class LanSyncScreen extends ConsumerStatefulWidget {
  const LanSyncScreen({
    this.controller,
    this.embedded = false,
    super.key,
  });

  final LanSyncController? controller;
  final bool embedded;

  @override
  ConsumerState<LanSyncScreen> createState() => _LanSyncScreenState();
}

class _LanSyncScreenState extends ConsumerState<LanSyncScreen> {
  late final LanSyncController _controller;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller =
        widget.controller ?? LanSyncController(ref.read(vaultProvider));
    _controller.addListener(_onControllerChanged);
    _controller.incomingApprovalDelegate = _showIncomingApprovalDialog;
    _controller.onIncomingSyncCompletedUi = _showIncomingSyncCompletedSnack;
    _controller.onIncomingSyncErrorUi = _showIncomingSyncErrorSnack;

    if (_ownsController) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(_controller.start());
        }
      });
    }
  }

  @override
  void dispose() {
    _controller.incomingApprovalDelegate = null;
    _controller.onIncomingSyncCompletedUi = null;
    _controller.onIncomingSyncErrorUi = null;
    _controller.removeListener(_onControllerChanged);
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final trustedIds = {
      for (final p in _controller.trustedPeers) p.deviceId,
    };

    if (Responsive.isDesktop(context)) {
      return _buildDesktop(context, l, trustedIds);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(l.lanSync),
        actions: [
          IconButton(
            tooltip: l.lanSyncConnectByIp,
            icon: const Icon(Icons.add_link),
            onPressed: _controller.busy ? null : _showManualConnectDialog,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _controller.refreshNetworkInfo,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            _buildLocalDeviceCard(l),
            if (_isActiveSyncStage(_controller.stage)) _buildProgressBanner(l),
            if (_controller.errorCode != null) _buildErrorBanner(l),
            if (_controller.lastSummary != null &&
                _controller.stage == LanSyncStage.completed)
              _buildSuccessBanner(l, _controller.lastSummary!),
            _buildSectionHeader(
              l.lanSyncNearbyDevices,
              trailing: TextButton.icon(
                onPressed: _controller.busy ? null : _showManualConnectDialog,
                icon: const Icon(Icons.edit_location_alt_outlined, size: 18),
                label: Text(l.lanSyncConnectByIp),
              ),
            ),
            if (_controller.discoveredPeers.isEmpty)
              _buildEmptyNearbyCard(l)
            else
              for (final peer in _controller.discoveredPeers)
                _buildDiscoveredPeerCard(
                  l,
                  peer,
                  isTrusted: trustedIds.contains(peer.deviceId),
                ),
            const SizedBox(height: 8),
            _buildSectionHeader(l.lanSyncTrustedDevices),
            if (_controller.trustedPeers.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 8,
                ),
                child: Text(
                  l.lanSyncNoTrustedDevices,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppTheme.colorsOf(context).onSurfaceVariant,
                      ),
                ),
              )
            else
              for (final peer in _controller.trustedPeers)
                _buildTrustedPeerCard(l, peer),
          ],
        ),
      ),
    );
  }

  Widget _buildDesktop(
    BuildContext context,
    AppLocalizations l,
    Set<String> trustedIds,
  ) {
    final theme = Theme.of(context);
    final colors = AppTheme.colorsOf(context);
    return Scaffold(
      appBar: widget.embedded
          ? null
          : AppBar(
              title: Text(l.lanSync),
              actions: [
                IconButton(
                  tooltip: l.lanSyncConnectByIp,
                  icon: const Icon(Icons.add_link),
                  onPressed:
                      _controller.busy ? null : _showManualConnectDialog,
                ),
              ],
            ),
      body: Theme(
        data: theme.copyWith(
          cardTheme: theme.cardTheme.copyWith(
            margin: const EdgeInsets.symmetric(vertical: 6),
          ),
        ),
        child: RefreshIndicator(
          onRefresh: _controller.refreshNetworkInfo,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(28),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 960),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (widget.embedded) ...[
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l.lanSync,
                                  style: theme.textTheme.headlineSmall
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  l.lanSyncSubtitle,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: colors.onBackground,
                              backgroundColor: colors.surfaceHigh,
                              side: BorderSide(
                                color: colors.borderStrong,
                              ),
                            ),
                            onPressed: _controller.busy
                                ? null
                                : _showManualConnectDialog,
                            icon: Icon(
                              Icons.add_link,
                              size: 18,
                              color: colors.primary,
                            ),
                            label: Text(l.lanSyncConnectByIp),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                    ],
                    _buildLocalDeviceCard(l),
                    if (_isActiveSyncStage(_controller.stage))
                      _buildProgressBanner(l),
                    if (_controller.errorCode != null) _buildErrorBanner(l),
                    if (_controller.lastSummary != null &&
                        _controller.stage == LanSyncStage.completed)
                      _buildSuccessBanner(l, _controller.lastSummary!),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Text(
                                  l.lanSyncNearbyDevices,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    color: colors.primary,
                                  ),
                                ),
                              ),
                              if (_controller.discoveredPeers.isEmpty)
                                _buildEmptyNearbyCard(l)
                              else
                                for (final peer
                                    in _controller.discoveredPeers)
                                  _buildDiscoveredPeerCard(
                                    l,
                                    peer,
                                    isTrusted: trustedIds.contains(
                                      peer.deviceId,
                                    ),
                                  ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 20),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Text(
                                  l.lanSyncTrustedDevices,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    color: colors.primary,
                                  ),
                                ),
                              ),
                              if (_controller.trustedPeers.isEmpty)
                                Card(
                                  child: Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Text(
                                      l.lanSyncNoTrustedDevices,
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            color: colors.onSurfaceVariant,
                                          ),
                                    ),
                                  ),
                                )
                              else
                                for (final peer in _controller.trustedPeers)
                                  _buildTrustedPeerCard(l, peer),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLocalDeviceCard(AppLocalizations l) {
    final colors = AppTheme.colorsOf(context);
    final identity = _controller.identity;
    final port = _controller.listenPort;
    final ips = _controller.localAddresses;
    final primaryAddress = (ips.isNotEmpty && port != null)
        ? '${ips.first}:$port'
        : (port != null ? '0.0.0.0:$port' : '—');

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.devices, color: colors.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    l.lanSyncDeviceCardTitle,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: l.lanSyncRenameDevice,
                  icon: const Icon(Icons.edit_outlined, size: 20),
                  onPressed: identity == null ? null : _showRenameDialog,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              identity?.deviceName ?? '...',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _controller.isListening,
              onChanged: (value) => _controller.toggleListening(value),
              title: Text(l.lanSyncListening),
              subtitle: Text(
                _controller.isListening
                    ? '${l.lanSyncAddressLabel}: $primaryAddress'
                    : l.lanSyncNotListening,
              ),
            ),
            if (_controller.isListening && ips.isNotEmpty && port != null)
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final ip in ips)
                    ActionChip(
                      avatar: const Icon(Icons.copy, size: 16),
                      label: Text('$ip:$port'),
                      onPressed: () async {
                        await ref
                            .read(secureClipboardProvider)
                            .copyPlain('$ip:$port');
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(l.lanSyncAddressCopied)),
                        );
                      },
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildProgressBanner(AppLocalizations l) {
    return Card(
      color: AppTheme.colorsOf(context).surfaceHigh,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 16),
            Expanded(child: Text(_localizeStage(l, _controller.stage))),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorBanner(AppLocalizations l) {
    final msg = _localizeError(l, _controller.errorCode!, _controller.errorDetail);
    return Card(
      color: Theme.of(context).colorScheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(
              Icons.error_outline,
              color: Theme.of(context).colorScheme.onErrorContainer,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                msg,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onErrorContainer,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSuccessBanner(AppLocalizations l, SyncSummary summary) {
    final colors = AppTheme.colorsOf(context);
    return Card(
      color: colors.surfaceHigh,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(Icons.check_circle_outline, color: colors.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                l.lanSyncResultSummary(
                  summary.peerDeviceName,
                  summary.added,
                  summary.updated,
                  summary.deleted,
                  summary.pushed,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, {Widget? trailing}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: AppTheme.colorsOf(context).primary,
                  ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }

  Widget _buildEmptyNearbyCard(AppLocalizations l) {
    final colors = AppTheme.colorsOf(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            if (_controller.isListening)
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else
              Icon(Icons.wifi_off, color: colors.onSurfaceVariant),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                _controller.isListening
                    ? '${l.lanSyncScanning}\n${l.lanSyncNoDevices}'
                    : l.lanSyncNotListening,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDiscoveredPeerCard(
    AppLocalizations l,
    DiscoveredPeer peer, {
    required bool isTrusted,
  }) {
    final colors = AppTheme.colorsOf(context);
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: colors.surfaceHigh,
          child: Icon(_platformIcon(peer.platform), color: colors.primary),
        ),
        title: Row(
          children: [
            Flexible(child: Text(peer.deviceName)),
            if (isTrusted) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: colors.primaryContainer.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  l.lanSyncTrustedBadge,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: colors.primary,
                      ),
                ),
              ),
            ],
          ],
        ),
        subtitle: Text('${peer.host}:${peer.tcpPort}'),
        trailing: const Icon(Icons.sync),
        onTap: _controller.busy
            ? null
            : () => _startOutgoingSync(peer.host, peer.tcpPort),
      ),
    );
  }

  Widget _buildTrustedPeerCard(AppLocalizations l, TrustedSyncPeer peer) {
    final colors = AppTheme.colorsOf(context);
    final lastSyncedText = peer.lastSyncAtMs > 0
        ? l.lanSyncLastSynced(_formatLocalTimestamp(peer.lastSyncAtMs))
        : l.lanSyncNeverSynced;
    final hostSubtitle = peer.lastHost != null && peer.lastPort != null
        ? '${peer.lastHost}:${peer.lastPort} • $lastSyncedText'
        : lastSyncedText;

    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: colors.surfaceHigh,
          child: Icon(_platformIcon(peer.platform)),
        ),
        title: Text(peer.deviceName),
        subtitle: Text(hostSubtitle),
        trailing: Wrap(
          spacing: 4,
          children: [
            if (peer.lastHost != null && peer.lastPort != null)
              IconButton(
                icon: const Icon(Icons.sync),
                onPressed: _controller.busy
                    ? null
                    : () => _startOutgoingSync(peer.lastHost!, peer.lastPort!),
              ),
            IconButton(
              tooltip: l.lanSyncRevokeTrust,
              icon: Icon(
                Icons.delete_outline,
                color: Theme.of(context).colorScheme.error,
              ),
              onPressed: _controller.busy
                  ? null
                  : () => _confirmRevokeTrust(l, peer),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _startOutgoingSync(String host, int port) async {
    ref.read(vaultProvider).registerActivity();
    await _controller.syncWithPeer(
      host: host,
      port: port,
      onVerifyPairing: _showOutgoingPairDialog,
      onConfirmPreview: _showPreviewDialog,
    );
  }

  Future<void> _showRenameDialog() async {
    final l = AppLocalizations.of(context)!;
    final textController = TextEditingController(
      text: _controller.identity?.deviceName ?? '',
    );
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.lanSyncRenameDevice),
        content: TextField(
          controller: textController,
          autofocus: true,
          decoration: InputDecoration(labelText: l.lanSyncDeviceName),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, textController.text.trim()),
            child: Text(l.save),
          ),
        ],
      ),
    );
    textController.dispose();
    if (newName != null && newName.isNotEmpty) {
      await _controller.renameDevice(newName);
    }
  }

  Future<void> _showManualConnectDialog() async {
    final l = AppLocalizations.of(context)!;
    final hostController = TextEditingController();
    final portController = TextEditingController(
      text: '${LanSyncServer.defaultPort}',
    );
    final target = await showDialog<({String host, int port})>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.lanSyncConnectByIp),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: hostController,
                autofocus: true,
                keyboardType: TextInputType.url,
                decoration: InputDecoration(
                  labelText: l.lanSyncHostLabel,
                  hintText: l.lanSyncHostHint,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: portController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: l.lanSyncPortLabel),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () {
              final host = hostController.text.trim();
              final port = int.tryParse(portController.text.trim());
              if (host.isEmpty || port == null || port <= 0 || port > 65535) {
                return;
              }
              Navigator.pop(ctx, (host: host, port: port));
            },
            child: Text(l.lanSyncConnect),
          ),
        ],
      ),
    );
    hostController.dispose();
    portController.dispose();
    if (target != null && mounted) {
      await _startOutgoingSync(target.host, target.port);
    }
  }

  Future<void> _confirmRevokeTrust(
    AppLocalizations l,
    TrustedSyncPeer peer,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.lanSyncRevokeTrust),
        content: Text(l.lanSyncRevokeTrustConfirm(peer.deviceName)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.delete),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _controller.removeTrustedPeer(peer.deviceId);
    }
  }

  Future<bool> _showIncomingApprovalDialog(SyncApprovalRequest request) async {
    if (!mounted) return false;
    ref.read(vaultProvider).registerActivity();
    final l = AppLocalizations.of(context)!;
    final showSasProminent = !request.isTrusted || request.keyChanged;

    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(l.lanSyncIncomingTitle),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (request.keyChanged) ...[
                _KeyChangedWarningBox(text: l.lanSyncKeyChangedWarning),
                const SizedBox(height: 12),
              ],
              Text(
                showSasProminent
                    ? l.lanSyncIncomingUntrustedBody(
                        request.peerDeviceName,
                        request.peerHost,
                      )
                    : l.lanSyncIncomingTrustedBody(
                        request.peerDeviceName,
                        request.peerHost,
                      ),
              ),
              const SizedBox(height: 16),
              _SasCodeDisplay(
                label: l.lanSyncVerifyCodeLabel,
                sasCode: request.sasCode,
                compact: !showSasProminent,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              showSasProminent ? l.lanSyncVerifyAndAllow : l.lanSyncAllow,
            ),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  Future<bool> _showOutgoingPairDialog(SyncApprovalRequest request) async {
    if (!mounted) return false;
    ref.read(vaultProvider).registerActivity();
    final l = AppLocalizations.of(context)!;

    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(l.lanSyncOutgoingVerifyTitle),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (request.keyChanged) ...[
                _KeyChangedWarningBox(text: l.lanSyncKeyChangedWarning),
                const SizedBox(height: 12),
              ],
              Text(l.lanSyncOutgoingVerifyBody(request.peerDeviceName)),
              const SizedBox(height: 16),
              _SasCodeDisplay(
                label: l.lanSyncVerifyCodeLabel,
                sasCode: request.sasCode,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.lanSyncCodesMatch),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  Future<List<SyncResolution>?> _showPreviewDialog(SyncPreview preview) async {
    if (!mounted) return null;
    ref.read(vaultProvider).registerActivity();
    return showDialog<List<SyncResolution>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _SyncPreviewDialog(preview: preview),
    );
  }

  void _showIncomingSyncCompletedSnack(SyncSummary summary) {
    if (!mounted) return;
    final l = AppLocalizations.of(context)!;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          l.lanSyncResultSummary(
            summary.peerDeviceName,
            summary.added,
            summary.updated,
            summary.deleted,
            summary.pushed,
          ),
        ),
      ),
    );
  }

  void _showIncomingSyncErrorSnack(LanSyncErrorCode code, String? detail) {
    if (!mounted) return;
    final l = AppLocalizations.of(context)!;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(_localizeError(l, code, detail))),
    );
  }

  bool _isActiveSyncStage(LanSyncStage s) {
    return switch (s) {
      LanSyncStage.connecting ||
      LanSyncStage.verifyingPeer ||
      LanSyncStage.waitingApproval ||
      LanSyncStage.exchanging ||
      LanSyncStage.previewing ||
      LanSyncStage.applying => true,
      _ => false,
    };
  }

  String _localizeStage(AppLocalizations l, LanSyncStage s) {
    return switch (s) {
      LanSyncStage.connecting => l.lanSyncStageConnecting,
      LanSyncStage.verifyingPeer => l.lanSyncStageVerifying,
      LanSyncStage.waitingApproval => l.lanSyncStageWaitingApproval,
      LanSyncStage.exchanging => l.lanSyncStageExchanging,
      LanSyncStage.previewing => l.lanSyncStagePreviewing,
      LanSyncStage.applying => l.lanSyncStageApplying,
      _ => '',
    };
  }

  String _localizeError(
    AppLocalizations l,
    LanSyncErrorCode code,
    String? detail,
  ) {
    return switch (code) {
      LanSyncErrorCode.connectionFailed => l.lanSyncErrConnection,
      LanSyncErrorCode.peerBusy => l.lanSyncErrBusy,
      LanSyncErrorCode.authFailed => l.lanSyncErrAuth,
      LanSyncErrorCode.rejectedByPeer => l.lanSyncErrRejected,
      LanSyncErrorCode.cancelled => l.lanSyncErrCancelled,
      LanSyncErrorCode.timeout => l.lanSyncErrTimeout,
      LanSyncErrorCode.vaultLocked => l.lanSyncErrLocked,
      LanSyncErrorCode.protocolError =>
        detail == null ? l.lanSyncErrProtocol : '${l.lanSyncErrProtocol} ($detail)',
    };
  }

  IconData _platformIcon(String platform) {
    return switch (platform) {
      'android' => Icons.android,
      'ios' => Icons.phone_iphone,
      'macos' => Icons.laptop_mac,
      'windows' => Icons.desktop_windows,
      'linux' => Icons.computer,
      _ => Icons.devices,
    };
  }
}

class _SasCodeDisplay extends StatelessWidget {
  const _SasCodeDisplay({
    required this.label,
    required this.sasCode,
    this.compact = false,
  });

  final String label;
  final String sasCode;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = AppTheme.colorsOf(context);
    final formatted = sasCode.length == 6
        ? '${sasCode.substring(0, 3)} ${sasCode.substring(3)}'
        : sasCode;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: 16,
        vertical: compact ? 10 : 16,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceHigh,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: colors.primary.withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: 6),
          Text(
            formatted,
            style: (compact
                    ? Theme.of(context).textTheme.titleLarge
                    : Theme.of(context).textTheme.headlineMedium)
                ?.copyWith(
              color: colors.primary,
              fontWeight: FontWeight.bold,
              letterSpacing: 4,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _KeyChangedWarningBox extends StatelessWidget {
  const _KeyChangedWarningBox({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.warning_amber_rounded, color: scheme.onErrorContainer),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onErrorContainer,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SyncPreviewDialog extends StatefulWidget {
  const _SyncPreviewDialog({required this.preview});

  final SyncPreview preview;

  @override
  State<_SyncPreviewDialog> createState() => _SyncPreviewDialogState();
}

class _SyncPreviewDialogState extends State<_SyncPreviewDialog> {
  late final Map<String, SyncConflictChoice> _choices;

  @override
  void initState() {
    super.initState();
    _choices = {
      for (final c in widget.preview.conflicts)
        c.conflictKey: c.reason == SyncConflictReason.duplicateAccountDifferentContent
            ? SyncConflictChoice.keepBoth
            : (c.remoteEntry.updatedAt.isAfter(c.localEntry.updatedAt)
                  ? SyncConflictChoice.keepRemote
                  : SyncConflictChoice.keepLocal),
    };
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final preview = widget.preview;
    final skewMinutes = (preview.clockSkewMs / 60000).round();

    return AlertDialog(
      title: Text(l.lanSyncPreviewTitle),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      content: SizedBox(
        width: 480,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 480),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (preview.hasClockSkewWarning) ...[
                  _KeyChangedWarningBox(
                    text: l.lanSyncClockSkewWarning(skewMinutes),
                  ),
                  const SizedBox(height: 12),
                ],
                if (preview.isEmpty)
                  Text(l.lanSyncAlreadyUpToDate)
                else ...[
                  Text(
                    l.lanSyncThisDeviceChanges(
                      preview.localAdds,
                      preview.localUpdates,
                      preview.localDeletes,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    l.lanSyncPeerDeviceChanges(
                      preview.remoteAdds,
                      preview.remoteUpdates,
                      preview.remoteDeletes,
                    ),
                  ),
                ],
                if (preview.conflicts.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    l.lanSyncConflictsHeader(preview.conflicts.length),
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: AppTheme.colorsOf(context).primary,
                        ),
                  ),
                  const SizedBox(height: 8),
                  for (final conflict in preview.conflicts) ...[
                    _buildConflictTile(context, l, conflict),
                    const SizedBox(height: 10),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        FilledButton(
          onPressed: () {
            final resolutions = [
              for (final conflict in preview.conflicts)
                SyncResolution(
                  localEntryId: conflict.localEntry.id,
                  remoteEntryId: conflict.remoteEntry.id,
                  choice: _choices[conflict.conflictKey]!,
                ),
            ];
            Navigator.pop(context, resolutions);
          },
          child: Text(preview.isEmpty ? l.lanSyncDone : l.lanSyncApplySync),
        ),
      ],
    );
  }

  Widget _buildConflictTile(
    BuildContext context,
    AppLocalizations l,
    SyncConflict conflict,
  ) {
    final colors = AppTheme.colorsOf(context);
    final choice = _choices[conflict.conflictKey]!;
    final reasonText = conflict.reason == SyncConflictReason.concurrentEdit
        ? l.lanSyncConflictConcurrent
        : l.lanSyncConflictDuplicate;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceHigh,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            conflict.localEntry.siteName,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          if (conflict.localEntry.username.isNotEmpty ||
              conflict.remoteEntry.username.isNotEmpty)
            Text(
              conflict.localEntry.username == conflict.remoteEntry.username
                  ? conflict.localEntry.username
                  : '${conflict.localEntry.username} / ${conflict.remoteEntry.username}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
            ),
          const SizedBox(height: 4),
          Text(
            reasonText,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: colors.primary,
                ),
          ),
          const SizedBox(height: 4),
          Text(
            '${l.lanSyncConflictLocalUpdated(_formatLocalTimestamp(conflict.localEntry.updatedAt.toUtc().millisecondsSinceEpoch))}\n'
            '${l.lanSyncConflictRemoteUpdated(_formatLocalTimestamp(conflict.remoteEntry.updatedAt.toUtc().millisecondsSinceEpoch))}',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<SyncConflictChoice>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: SyncConflictChoice.keepLocal,
                  label: Text(l.lanSyncKeepLocal),
                ),
                ButtonSegment(
                  value: SyncConflictChoice.keepRemote,
                  label: Text(l.lanSyncKeepRemote),
                ),
                ButtonSegment(
                  value: SyncConflictChoice.keepBoth,
                  label: Text(l.lanSyncKeepBoth),
                ),
              ],
              selected: {choice},
              onSelectionChanged: (selection) {
                setState(() {
                  _choices[conflict.conflictKey] = selection.first;
                });
              },
            ),
          ),
        ],
      ),
    );
  }
}

String _formatLocalTimestamp(int utcMs) {
  final dt = DateTime.fromMillisecondsSinceEpoch(utcMs, isUtc: true).toLocal();
  final y = dt.year.toString().padLeft(4, '0');
  final m = dt.month.toString().padLeft(2, '0');
  final d = dt.day.toString().padLeft(2, '0');
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  return '$y-$m-$d $hh:$mm';
}
