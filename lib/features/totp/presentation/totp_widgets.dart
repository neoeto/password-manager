import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/i18n/localize_helpers.dart';
import '../../../core/security/secure_clipboard_service.dart';
import '../../../core/security/totp_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../../main.dart';
import '../../entries/domain/vault_entry.dart';
import '../../entries/presentation/entry_screens.dart';
import 'qr_scanner_screen.dart';

/// Circular countdown ring showing remaining TOTP seconds.
class TotpCountdownRing extends StatelessWidget {
  const TotpCountdownRing({
    required this.remainingSeconds,
    required this.progress,
    this.size = 38,
    super.key,
  });

  final int remainingSeconds;
  final double progress;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = AppTheme.colorsOf(context);
    final ringColor = switch (remainingSeconds) {
      <= 3 => colors.error,
      <= 5 => colors.warning,
      _ => colors.primary,
    };

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size.square(size),
            painter: _CountdownRingPainter(
              progress: progress,
              color: ringColor,
              trackColor: colors.surfaceHighest,
            ),
          ),
          Text(
            '$remainingSeconds',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: ringColor,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _CountdownRingPainter extends CustomPainter {
  const _CountdownRingPainter({
    required this.progress,
    required this.color,
    required this.trackColor,
  });

  final double progress;
  final Color color;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    const strokeWidth = 3.0;
    final rect = Rect.fromLTWH(
      strokeWidth / 2,
      strokeWidth / 2,
      size.width - strokeWidth,
      size.height - strokeWidth,
    );

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawArc(rect, 0, math.pi * 2, false, trackPaint);

    final activePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 2 * progress.clamp(0.0, 1.0),
      false,
      activePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _CountdownRingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.color != color ||
        oldDelegate.trackColor != trackColor;
  }
}

/// Live TOTP verification code display for entry detail panes and standalone cards.
class TotpLiveCodePanel extends ConsumerStatefulWidget {
  const TotpLiveCodePanel({
    required this.config,
    this.siteName,
    this.username,
    this.currentTime,
    this.nowProvider,
    this.showExportAction = true,
    this.compact = false,
    super.key,
  });

  final TotpConfig config;
  final String? siteName;
  final String? username;
  final DateTime? currentTime;
  final DateTime Function()? nowProvider;
  final bool showExportAction;
  final bool compact;

  @override
  ConsumerState<TotpLiveCodePanel> createState() => _TotpLiveCodePanelState();
}

class _TotpLiveCodePanelState extends ConsumerState<TotpLiveCodePanel> {
  Timer? _alignTimer;
  Timer? _ticker;
  late DateTime _now;

  DateTime _readNow() =>
      widget.currentTime ?? (widget.nowProvider?.call() ?? DateTime.now().toUtc());

  @override
  void initState() {
    super.initState();
    _now = _readNow();
    if (widget.currentTime == null) {
      _startClock();
    }
  }

  @override
  void didUpdateWidget(covariant TotpLiveCodePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.currentTime != null) {
      _cancelTimers();
      _now = widget.currentTime!;
    } else if (oldWidget.currentTime != null && widget.currentTime == null) {
      _now = _readNow();
      _startClock();
    }
  }

  void _startClock() {
    _cancelTimers();
    final current = _readNow();
    final msToNextSecond = (1000 - current.millisecond).clamp(50, 1000);
    _alignTimer = Timer(Duration(milliseconds: msToNextSecond + 10), () {
      if (!mounted) return;
      setState(() => _now = _readNow());
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _now = _readNow());
      });
    });
  }

  void _cancelTimers() {
    _alignTimer?.cancel();
    _alignTimer = null;
    _ticker?.cancel();
    _ticker = null;
  }

  @override
  void dispose() {
    _cancelTimers();
    super.dispose();
  }

  Future<void> _copyCode(TotpCodeSnapshot snapshot) async {
    final l = AppLocalizations.of(context)!;
    ref.read(vaultProvider).registerActivity();
    final outcome = await ref
        .read(secureClipboardProvider)
        .copySensitive(snapshot.code);
    if (!mounted) return;
    showTopToast(
      context,
      formatSensitiveCopiedMessage(l, l.totpCopied, outcome),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = AppTheme.colorsOf(context);
    final snapshot = TotpService.currentSnapshot(widget.config, now: _now);
    final isExpiring = snapshot.remainingSeconds <= 5;
    final codeColor = switch (snapshot.remainingSeconds) {
      <= 3 => colors.error,
      <= 5 => colors.warning,
      _ => colors.primary,
    };

    return Row(
      children: [
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => _copyCode(snapshot),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!widget.compact) ...[
                    Text(
                      l.totpCodeLabel,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.muted,
                      ),
                    ),
                    const SizedBox(height: 6),
                  ],
                  Text(
                    snapshot.formattedCode,
                    style:
                        (widget.compact
                                ? theme.textTheme.headlineSmall
                                : theme.textTheme.headlineMedium)
                            ?.copyWith(
                              fontFamily: 'monospace',
                              fontFamilyFallback: const [
                                'Menlo',
                                'Consolas',
                                'Courier New',
                              ],
                              fontWeight: FontWeight.w700,
                              letterSpacing: 2.0,
                              color: codeColor,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                  ),
                  if (isExpiring) ...[
                    const SizedBox(height: 4),
                    Text(
                      l.totpNextCodeHint(snapshot.formattedNextCode),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.muted,
                        fontFamily: 'monospace',
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        TotpCountdownRing(
          remainingSeconds: snapshot.remainingSeconds,
          progress: snapshot.progress,
        ),
        const SizedBox(width: 8),
        if (widget.showExportAction) ...[
          IconButton.outlined(
            tooltip: l.totpShowQrExport,
            style: IconButton.styleFrom(
              backgroundColor: colors.surfaceHigh,
              side: BorderSide(color: colors.borderStrong),
            ),
            onPressed: () => showTotpQrExportDialog(
              context,
              config: widget.config,
              siteName: widget.siteName,
              username: widget.username,
            ),
            icon: Icon(
              Icons.qr_code_2_rounded,
              size: 18,
              color: colors.tertiary,
            ),
          ),
          const SizedBox(width: 4),
        ],
        IconButton.filledTonal(
          tooltip: l.copy,
          onPressed: () => _copyCode(snapshot),
          icon: Icon(Icons.copy_rounded, size: 18, color: colors.primary),
        ),
      ],
    );
  }
}

/// Shows an export QR code & Base32 secret dialog for an existing [TotpConfig].
Future<void> showTotpQrExportDialog(
  BuildContext context, {
  required TotpConfig config,
  String? siteName,
  String? username,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _TotpQrExportDialog(
      config: config,
      siteName: siteName,
      username: username,
    ),
  );
}

class _TotpQrExportDialog extends ConsumerStatefulWidget {
  const _TotpQrExportDialog({
    required this.config,
    this.siteName,
    this.username,
  });

  final TotpConfig config;
  final String? siteName;
  final String? username;

  @override
  ConsumerState<_TotpQrExportDialog> createState() =>
      _TotpQrExportDialogState();
}

class _TotpQrExportDialogState extends ConsumerState<_TotpQrExportDialog> {
  var _secretVisible = false;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = AppTheme.colorsOf(context);
    final uri = widget.config.toOtpAuthUri(
      fallbackIssuer: widget.siteName,
      fallbackAccount: widget.username,
    );
    final subtitle = [
      if ((widget.siteName ?? '').trim().isNotEmpty) widget.siteName!.trim(),
      if ((widget.username ?? '').trim().isNotEmpty) widget.username!.trim(),
    ].join(' · ');

    return AlertDialog(
      title: Text(l.totpExportTitle),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (subtitle.isNotEmpty) ...[
                Text(
                  subtitle,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 14),
              ],
              Center(
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: colors.borderStrong),
                  ),
                  child: QrImageView(
                    data: uri,
                    size: 196,
                    backgroundColor: Colors.white,
                    errorCorrectionLevel: QrErrorCorrectLevel.M,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.surfaceHigh,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: colors.borderStrong),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            l.totpSecretKeyLabel,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.muted,
                            ),
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: () => setState(
                            () => _secretVisible = !_secretVisible,
                          ),
                          icon: Icon(
                            _secretVisible
                                ? Icons.visibility_off
                                : Icons.visibility,
                            size: 18,
                          ),
                        ),
                      ],
                    ),
                    SelectableText(
                      _secretVisible
                          ? widget.config.formattedSecret
                          : '•••• •••• •••• ••••',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: colors.warning.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: colors.warning.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      size: 18,
                      color: colors.warning,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l.totpExportWarning,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () async {
                      final outcome = await ref
                          .read(secureClipboardProvider)
                          .copySensitive(widget.config.secret);
                      if (!context.mounted) return;
                      showTopToast(
                        context,
                        formatSensitiveCopiedMessage(
                          l,
                          l.totpSecretCopied,
                          outcome,
                        ),
                      );
                    },
                    icon: const Icon(Icons.key_rounded, size: 16),
                    label: Text(l.totpCopySecret),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final outcome = await ref
                          .read(secureClipboardProvider)
                          .copySensitive(uri);
                      if (!context.mounted) return;
                      showTopToast(
                        context,
                        formatSensitiveCopiedMessage(
                          l,
                          l.totpUriCopied,
                          outcome,
                        ),
                      );
                    },
                    icon: const Icon(Icons.link_rounded, size: 16),
                    label: Text(l.totpCopyOtpAuthUri),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.close),
        ),
      ],
    );
  }
}

/// Embedded TOTP configuration section for mobile and desktop entry forms.
class TotpFormSection extends StatefulWidget {
  const TotpFormSection({
    required this.initialConfig,
    required this.onChanged,
    this.initiallyExpanded = false,
    this.onAutoFillFields,
    this.onMigrationBatchScanned,
    super.key,
  });

  final TotpConfig? initialConfig;
  final void Function(TotpConfig? config, bool hasError) onChanged;
  final bool initiallyExpanded;
  final void Function(String siteName, String username)? onAutoFillFields;
  final ValueChanged<OtpMigrationBatch>? onMigrationBatchScanned;

  @override
  State<TotpFormSection> createState() => _TotpFormSectionState();
}

class _TotpFormSectionState extends State<TotpFormSection> {
  late final TextEditingController _secretController;
  late TotpAlgorithm _algorithm;
  late int _digits;
  late int _period;
  late String _issuer;
  late String _account;
  var _secretVisible = false;
  late bool _expanded;
  TotpParseErrorCode? _errorCode;
  TotpConfig? _currentConfig;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialConfig;
    _secretController = TextEditingController(text: initial?.secret ?? '');
    _algorithm = initial?.algorithm ?? TotpAlgorithm.sha1;
    _digits = initial?.digits ?? 6;
    _period = initial?.period ?? 30;
    _issuer = initial?.issuer ?? '';
    _account = initial?.account ?? '';
    _expanded = widget.initiallyExpanded || initial != null;
    _currentConfig = initial;
  }

  @override
  void dispose() {
    _secretController.dispose();
    super.dispose();
  }

  void _emitState() {
    widget.onChanged(_currentConfig, _errorCode != null);
  }

  void _handleTextChanged(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _errorCode = null;
        _currentConfig = null;
      });
      _emitState();
      return;
    }

    try {
      final parsed = TotpService.parseAnyInput(trimmed);
      if (parsed.batch != null) {
        final batch = parsed.batch!;
        if (batch.accounts.length == 1 && batch.skippedHotpCount == 0) {
          _applyParsedAccount(batch.accounts.single);
        } else {
          // Restore previous secret text and delegate batch import to caller.
          _secretController.text = _currentConfig?.secret ?? '';
          setState(() {
            _errorCode = null;
          });
          _emitState();
          widget.onMigrationBatchScanned?.call(batch);
        }
        return;
      }

      if (parsed.single != null) {
        final account = parsed.single!;
        if (trimmed.toLowerCase().startsWith('otpauth://')) {
          _applyParsedAccount(account);
        } else {
          final updated = TotpConfig(
            secret: account.config.secret,
            algorithm: _algorithm,
            digits: _digits,
            period: _period,
            issuer: _issuer,
            account: _account,
          );
          setState(() {
            _errorCode = null;
            _currentConfig = updated;
          });
          _emitState();
        }
      }
    } on TotpFormatException catch (err) {
      setState(() {
        _errorCode = err.code;
        _currentConfig = null;
      });
      _emitState();
    }
  }

  void _applyParsedAccount(ParsedOtpAccount parsed) {
    _secretController.text = parsed.config.secret;
    _secretController.selection = TextSelection.collapsed(
      offset: _secretController.text.length,
    );
    setState(() {
      _algorithm = parsed.config.algorithm;
      _digits = parsed.config.digits;
      _period = parsed.config.period;
      _issuer = parsed.config.issuer;
      _account = parsed.config.account;
      _errorCode = null;
      _currentConfig = parsed.config;
      _expanded = true;
    });
    _emitState();
    if (parsed.siteName.isNotEmpty || parsed.username.isNotEmpty) {
      widget.onAutoFillFields?.call(parsed.siteName, parsed.username);
    }
  }

  void _updateAdvanced({
    TotpAlgorithm? algorithm,
    int? digits,
    int? period,
  }) {
    setState(() {
      _algorithm = algorithm ?? _algorithm;
      _digits = digits ?? _digits;
      _period = period ?? _period;
      if (_currentConfig != null) {
        _currentConfig = _currentConfig!.copyWith(
          algorithm: _algorithm,
          digits: _digits,
          period: _period,
        );
      }
    });
    _emitState();
  }

  Future<void> _scanQr() async {
    final scanned = await scanTotpQrCode(context);
    if (scanned == null || !mounted) return;
    _handleTextChanged(scanned);
  }

  Future<void> _pasteFromClipboard() async {
    final l = AppLocalizations.of(context)!;
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (!mounted) return;
    if (text.isEmpty) {
      showTopToast(context, l.totpClipboardEmpty);
      return;
    }
    _secretController.text = text;
    _handleTextChanged(text);
  }

  Future<void> _confirmRemoveTotp() async {
    final l = AppLocalizations.of(context)!;
    if (widget.initialConfig != null) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(l.totpRemoveConfirmTitle),
          content: Text(l.totpRemoveConfirmBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(l.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(l.totpRemove),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    _secretController.clear();
    setState(() {
      _errorCode = null;
      _currentConfig = null;
    });
    _emitState();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = AppTheme.colorsOf(context);
    final errorText =
        _errorCode == null ? null : localizeTotpParseError(l, _errorCode!);

    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceHigh.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.borderStrong),
      ),
      child: Theme(
        data: theme.copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: _expanded,
          onExpansionChanged: (value) => setState(() => _expanded = value),
          tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          leading: Icon(
            Icons.verified_user_outlined,
            color: _currentConfig != null ? colors.primary : colors.muted,
          ),
          title: Text(
            l.totpSectionTitle,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          subtitle: _currentConfig != null
              ? Text(
                  '${_currentConfig!.algorithm.displayName} · ${_currentConfig!.digits}d · ${_currentConfig!.period}s',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.primary,
                  ),
                )
              : null,
          children: [
            TextField(
              controller: _secretController,
              obscureText: !_secretVisible,
              onChanged: _handleTextChanged,
              decoration: InputDecoration(
                labelText: l.totpSecretOrUriLabel,
                hintText: l.totpSecretOrUriHint,
                errorText: errorText,
                suffixIcon: IconButton(
                  onPressed: () =>
                      setState(() => _secretVisible = !_secretVisible),
                  icon: Icon(
                    _secretVisible ? Icons.visibility_off : Icons.visibility,
                    color: colors.tertiary,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (isQrCameraSupported())
                  OutlinedButton.icon(
                    onPressed: _scanQr,
                    icon: const Icon(Icons.qr_code_scanner_rounded, size: 17),
                    label: Text(l.totpScanQr),
                  ),
                OutlinedButton.icon(
                  onPressed: _pasteFromClipboard,
                  icon: const Icon(Icons.content_paste_rounded, size: 17),
                  label: Text(l.totpPaste),
                ),
                if (_currentConfig != null || _secretController.text.isNotEmpty)
                  TextButton.icon(
                    style: TextButton.styleFrom(foregroundColor: colors.error),
                    onPressed: _confirmRemoveTotp,
                    icon: const Icon(Icons.delete_outline, size: 17),
                    label: Text(l.totpRemove),
                  ),
              ],
            ),
            if (_currentConfig != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: colors.borderStrong),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.totpLivePreview,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.muted,
                      ),
                    ),
                    const SizedBox(height: 4),
                    TotpLiveCodePanel(
                      config: _currentConfig!,
                      compact: true,
                      showExportAction: false,
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 8),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(top: 8),
              title: Text(
                l.totpAdvancedSettings,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      l.totpAlgorithmLabel,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.muted,
                      ),
                    ),
                    const SizedBox(height: 6),
                    SegmentedButton<TotpAlgorithm>(
                      showSelectedIcon: false,
                      segments: [
                        for (final algo in TotpAlgorithm.values)
                          ButtonSegment(
                            value: algo,
                            label: Text(algo.displayName),
                          ),
                      ],
                      selected: {_algorithm},
                      onSelectionChanged: (sel) =>
                          _updateAdvanced(algorithm: sel.first),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                l.totpDigitsLabel,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colors.muted,
                                ),
                              ),
                              const SizedBox(height: 6),
                              SegmentedButton<int>(
                                showSelectedIcon: false,
                                segments: [
                                  ButtonSegment(
                                    value: 6,
                                    label: Text(l.totpDigitsOption(6)),
                                  ),
                                  ButtonSegment(
                                    value: 8,
                                    label: Text(l.totpDigitsOption(8)),
                                  ),
                                ],
                                selected: {_digits},
                                onSelectionChanged: (sel) =>
                                    _updateAdvanced(digits: sel.first),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                l.totpPeriodLabel,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colors.muted,
                                ),
                              ),
                              const SizedBox(height: 6),
                              SegmentedButton<int>(
                                showSelectedIcon: false,
                                segments: [
                                  for (final p in const [15, 30, 60])
                                    ButtonSegment(
                                      value: p,
                                      label: Text(l.totpPeriodOption(p)),
                                    ),
                                ],
                                selected: {_period},
                                onSelectionChanged: (sel) =>
                                    _updateAdvanced(period: sel.first),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Interactive review dialog for importing one `otpauth://` account
/// or a Google Authenticator `otpauth-migration://` batch.
Future<bool> showTotpImportBatchDialog(
  BuildContext context,
  WidgetRef ref,
  OtpMigrationBatch batch, {
  bool isSingleAccount = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (_) => _TotpImportDialog(
      batch: batch,
      isSingleAccount: isSingleAccount,
    ),
  );
  return result == true;
}

/// Convenience helper for importing a single [ParsedOtpAccount].
Future<bool> showTotpImportSingleDialog(
  BuildContext context,
  WidgetRef ref,
  ParsedOtpAccount account,
) {
  return showTotpImportBatchDialog(
    context,
    ref,
    OtpMigrationBatch(accounts: [account]),
    isSingleAccount: true,
  );
}

enum _ImportActionKind { createNew, linkExisting, alreadyExists }

class _PlannedImportItem {
  _PlannedImportItem({
    required this.account,
    required this.kind,
    this.targetEntry,
    required this.selected,
  });

  final ParsedOtpAccount account;
  final _ImportActionKind kind;
  final VaultEntry? targetEntry;
  bool selected;
}

class _TotpImportDialog extends ConsumerStatefulWidget {
  const _TotpImportDialog({
    required this.batch,
    required this.isSingleAccount,
  });

  final OtpMigrationBatch batch;
  final bool isSingleAccount;

  @override
  ConsumerState<_TotpImportDialog> createState() => _TotpImportDialogState();
}

class _TotpImportDialogState extends ConsumerState<_TotpImportDialog> {
  late final List<_PlannedImportItem> _items;
  var _saving = false;

  @override
  void initState() {
    super.initState();
    final existingEntries = ref.read(vaultProvider).sidebarEntries;
    final seenSecrets = <String>{
      for (final e in existingEntries)
        if (e.totp != null) e.totp!.secret,
    };

    _items = widget.batch.accounts.map((account) {
      if (seenSecrets.contains(account.config.secret)) {
        return _PlannedImportItem(
          account: account,
          kind: _ImportActionKind.alreadyExists,
          selected: false,
        );
      }

      final match = _findMatchingEntry(existingEntries, account);
      seenSecrets.add(account.config.secret);
      if (match != null) {
        return _PlannedImportItem(
          account: account,
          kind: _ImportActionKind.linkExisting,
          targetEntry: match,
          selected: true,
        );
      }
      return _PlannedImportItem(
        account: account,
        kind: _ImportActionKind.createNew,
        selected: true,
      );
    }).toList();
  }

  VaultEntry? _findMatchingEntry(
    List<VaultEntry> existing,
    ParsedOtpAccount account,
  ) {
    final normSite = account.siteName.trim().toLowerCase();
    final normUser = account.username.trim().toLowerCase();
    if (normSite.isEmpty) return null;

    for (final entry in existing) {
      if (entry.hasTotp) continue;
      final entrySite = entry.siteName.trim().toLowerCase();
      final entryUser = entry.username.trim().toLowerCase();
      if (entrySite == normSite &&
          (normUser.isEmpty || entryUser == normUser)) {
        return entry;
      }
    }
    return null;
  }

  Future<void> _confirmImport() async {
    final l = AppLocalizations.of(context)!;
    final vault = ref.read(vaultProvider);
    final selectedItems = _items
        .where((i) => i.selected && i.kind != _ImportActionKind.alreadyExists)
        .toList();
    if (selectedItems.isEmpty) {
      Navigator.of(context).pop(false);
      return;
    }

    setState(() => _saving = true);
    var added = 0;
    var updated = 0;
    final upserts = <VaultEntry>[];

    for (final item in selectedItems) {
      if (item.kind == _ImportActionKind.linkExisting &&
          item.targetEntry != null) {
        upserts.add(
          item.targetEntry!.copyWith(
            totp: item.account.config,
            updatedAt: DateTime.now(),
          ),
        );
        updated++;
      } else {
        upserts.add(
          vault.buildEntry(
            siteName: item.account.siteName.isEmpty
                ? '2FA'
                : item.account.siteName,
            username: item.account.username,
            password: '',
            website: '',
            notes: '',
            category: 'General',
            isFavorite: false,
            totp: item.account.config,
          ),
        );
        added++;
      }
    }

    await vault.saveEntriesBatch(upserts);
    if (!mounted) return;
    Navigator.of(context).pop(true);
    showTopToast(context, l.totpImportSuccess(added, updated));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = AppTheme.colorsOf(context);
    final selectable = _items
        .where((i) => i.kind != _ImportActionKind.alreadyExists)
        .toList();
    final selectedCount = selectable.where((i) => i.selected).length;
    final hasSkipped =
        widget.batch.skippedHotpCount > 0 ||
        widget.batch.skippedUnsupportedCount > 0;

    return AlertDialog(
      title: Text(
        widget.isSingleAccount
            ? l.totpSingleImportTitle
            : l.totpMigrationTitle,
      ),
      content: SizedBox(
        width: 480,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 460),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.batch.batchSize > 1) ...[
                Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceHigh,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      l.totpMigrationBatchLabel(
                        widget.batch.batchIndex + 1,
                        widget.batch.batchSize,
                      ),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              if (hasSkipped) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colors.warning.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: colors.warning.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    l.totpMigrationSkippedNotice(
                      widget.batch.skippedHotpCount,
                      widget.batch.skippedUnsupportedCount,
                    ),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              if (selectable.length > 1) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      l.totpMigrationSelectedCount(
                        selectedCount,
                        selectable.length,
                      ),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.muted,
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        final allSelected =
                            selectedCount == selectable.length;
                        setState(() {
                          for (final item in selectable) {
                            item.selected = !allSelected;
                          }
                        });
                      },
                      child: Text(l.totpMigrationSelectAll),
                    ),
                  ],
                ),
              ],
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final item = _items[index];
                    final isExisting =
                        item.kind == _ImportActionKind.alreadyExists;
                    final statusLabel = switch (item.kind) {
                      _ImportActionKind.createNew => l.totpMigrationStatusNew,
                      _ImportActionKind.linkExisting =>
                        l.totpMigrationStatusLink(item.targetEntry!.siteName),
                      _ImportActionKind.alreadyExists =>
                        l.totpMigrationStatusExists,
                    };
                    final statusColor = switch (item.kind) {
                      _ImportActionKind.createNew => colors.primary,
                      _ImportActionKind.linkExisting => colors.tertiary,
                      _ImportActionKind.alreadyExists => colors.muted,
                    };

                    return Container(
                      decoration: BoxDecoration(
                        color: colors.surfaceHigh.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: colors.borderStrong),
                      ),
                      child: CheckboxListTile(
                        value: item.selected,
                        onChanged: isExisting
                            ? null
                            : (val) => setState(
                                () => item.selected = val ?? false,
                              ),
                        title: Text(
                          item.account.siteName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (item.account.username.isNotEmpty)
                              Text(
                                item.account.username,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            const SizedBox(height: 4),
                            Text(
                              statusLabel,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: statusColor,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: Text(l.cancel),
        ),
        FilledButton(
          onPressed: (_saving || selectedCount == 0) ? null : _confirmImport,
          child: Text(l.totpImportAction(selectedCount)),
        ),
      ],
    );
  }
}

/// Dialog prompting the user to paste an `otpauth://`, `otpauth-migration://`,
/// or Base32 secret string from the Authenticator view.
Future<String?> showTotpQuickPasteDialog(BuildContext context) async {
  return showDialog<String>(
    context: context,
    builder: (_) => const _TotpQuickPasteDialog(),
  );
}

class _TotpQuickPasteDialog extends StatefulWidget {
  const _TotpQuickPasteDialog();

  @override
  State<_TotpQuickPasteDialog> createState() => _TotpQuickPasteDialogState();
}

class _TotpQuickPasteDialogState extends State<_TotpQuickPasteDialog> {
  final _controller = TextEditingController();
  TotpParseErrorCode? _errorCode;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pasteClipboard() async {
    final l = AppLocalizations.of(context)!;
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (!mounted) return;
    if (text.isEmpty) {
      showTopToast(context, l.totpClipboardEmpty);
      return;
    }
    _controller.text = text;
    setState(() => _errorCode = null);
  }

  void _submit() {
    final raw = _controller.text.trim();
    try {
      TotpService.parseAnyInput(raw);
      Navigator.of(context).pop(raw);
    } on TotpFormatException catch (err) {
      setState(() => _errorCode = err.code);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l.totpQuickAddDialogTitle),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _controller,
              minLines: 2,
              maxLines: 4,
              onChanged: (_) {
                if (_errorCode != null) {
                  setState(() => _errorCode = null);
                }
              },
              decoration: InputDecoration(
                labelText: l.totpQuickAddInputLabel,
                errorText: _errorCode == null
                    ? null
                    : localizeTotpParseError(l, _errorCode!),
              ),
            ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: _pasteClipboard,
                icon: const Icon(Icons.content_paste_rounded, size: 17),
                label: Text(l.totpPaste),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.cancel),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(l.totpParseAction),
        ),
      ],
    );
  }
}
