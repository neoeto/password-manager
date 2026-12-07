import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/localize_helpers.dart';
import '../../../core/security/totp_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../../main.dart';
import '../../entries/domain/vault_entry.dart';
import '../../entries/presentation/entry_screens.dart';
import 'qr_scanner_screen.dart';
import 'totp_widgets.dart';

class AuthenticatorScreen extends ConsumerStatefulWidget {
  const AuthenticatorScreen({
    this.embedded = false,
    this.onOpenEntry,
    this.onAddManualEntry,
    this.nowProvider,
    super.key,
  });

  final bool embedded;
  final ValueChanged<String>? onOpenEntry;
  final VoidCallback? onAddManualEntry;
  final DateTime Function()? nowProvider;

  @override
  ConsumerState<AuthenticatorScreen> createState() =>
      _AuthenticatorScreenState();
}

class _AuthenticatorScreenState extends ConsumerState<AuthenticatorScreen> {
  final _searchController = TextEditingController();
  Timer? _alignTimer;
  Timer? _ticker;
  late DateTime _now;
  var _query = '';

  DateTime _readNow() =>
      widget.nowProvider?.call() ?? DateTime.now().toUtc();

  @override
  void initState() {
    super.initState();
    _now = _readNow();
    _startSharedClock();
  }

  void _startSharedClock() {
    _alignTimer?.cancel();
    _ticker?.cancel();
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

  @override
  void dispose() {
    _alignTimer?.cancel();
    _ticker?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _handleRawImport(String raw) async {
    final l = AppLocalizations.of(context)!;
    try {
      final parsed = TotpService.parseAnyInput(raw);
      if (!mounted) return;
      if (parsed.batch != null) {
        await showTotpImportBatchDialog(context, ref, parsed.batch!);
        return;
      }
      if (parsed.single != null) {
        final single = parsed.single!;
        if (single.siteName.isEmpty && single.username.isEmpty) {
          // Raw Base32 key without site/account metadata: open entry form directly.
          await _openManualForm(initialTotp: single);
        } else {
          await showTotpImportSingleDialog(context, ref, single);
        }
      }
    } on TotpFormatException catch (err) {
      if (mounted) {
        showTopToast(context, localizeTotpParseError(l, err.code));
      }
    }
  }

  Future<void> _scanQr() async {
    ref.read(vaultProvider).registerActivity();
    final raw = await scanTotpQrCode(context);
    if (raw == null || !mounted) return;
    await _handleRawImport(raw);
  }

  Future<void> _pasteUriOrSecret() async {
    ref.read(vaultProvider).registerActivity();
    final raw = await showTotpQuickPasteDialog(context);
    if (raw == null || !mounted) return;
    await _handleRawImport(raw);
  }

  Future<void> _openManualForm({ParsedOtpAccount? initialTotp}) async {
    ref.read(vaultProvider).registerActivity();
    if (initialTotp == null && widget.onAddManualEntry != null) {
      widget.onAddManualEntry!();
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => EntryFormScreen(
          expandTotpInitially: true,
          initialTotp: initialTotp,
        ),
      ),
    );
  }

  void _openEntryDetails(VaultEntry entry) {
    ref.read(vaultProvider).registerActivity();
    if (widget.onOpenEntry != null) {
      widget.onOpenEntry!(entry.id);
      return;
    }
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => EntryDetailScreen(entryId: entry.id),
      ),
    );
  }

  List<VaultEntry> _filterEntries(List<VaultEntry> entries) {
    final lower = _query.trim().toLowerCase();
    if (lower.isEmpty) return entries;
    return entries.where((entry) {
      final totp = entry.totp;
      return entry.siteName.toLowerCase().contains(lower) ||
          entry.username.toLowerCase().contains(lower) ||
          (totp?.issuer.toLowerCase().contains(lower) ?? false) ||
          (totp?.account.toLowerCase().contains(lower) ?? false);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final colors = AppTheme.colorsOf(context);
    final vault = ref.watch(vaultProvider);
    final allTotp = vault.totpEntries;
    final filtered = _filterEntries(allTotp);

    if (widget.embedded) {
      return Scaffold(
        body: _buildDesktopBody(context, l, colors, allTotp, filtered),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(l.authenticator),
        actions: [
          if (isQrCameraSupported())
            IconButton(
              tooltip: l.totpScanQr,
              icon: const Icon(Icons.qr_code_scanner_rounded),
              onPressed: _scanQr,
            ),
          IconButton(
            tooltip: l.totpPasteUriOrMigration,
            icon: const Icon(Icons.content_paste_go_rounded),
            onPressed: _pasteUriOrSecret,
          ),
          IconButton(
            tooltip: l.lockNow,
            icon: const Icon(Icons.lock_person),
            onPressed: () => ref.read(vaultProvider).lock(),
          ),
        ],
      ),
      body: Column(
        children: [
          if (allTotp.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: _buildSearchField(l),
            ),
          Expanded(
            child: allTotp.isEmpty
                ? _buildEmptyState(context, l, colors)
                : filtered.isEmpty
                ? Center(
                    child: Text(
                      l.totpNoMatching,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: colors.muted,
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 92),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) => _AuthenticatorEntryCard(
                      entry: filtered[index],
                      now: _now,
                      onOpenDetails: () => _openEntryDetails(filtered[index]),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopBody(
    BuildContext context,
    AppLocalizations l,
    AppColors colors,
    List<VaultEntry> allTotp,
    List<VaultEntry> filtered,
  ) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(28),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1040),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l.authenticator,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          l.authenticatorSubtitle,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (isQrCameraSupported())
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: colors.onBackground,
                            backgroundColor: colors.surfaceHigh,
                            side: BorderSide(color: colors.borderStrong),
                          ),
                          onPressed: _scanQr,
                          icon: Icon(
                            Icons.qr_code_scanner_rounded,
                            size: 18,
                            color: colors.primary,
                          ),
                          label: Text(l.totpScanQr),
                        ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: colors.onBackground,
                          backgroundColor: colors.surfaceHigh,
                          side: BorderSide(color: colors.borderStrong),
                        ),
                        onPressed: _pasteUriOrSecret,
                        icon: Icon(
                          Icons.content_paste_go_rounded,
                          size: 18,
                          color: colors.tertiary,
                        ),
                        label: Text(l.totpPasteUriOrMigration),
                      ),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: colors.primary,
                          foregroundColor: colors.onPrimary,
                        ),
                        onPressed: () => _openManualForm(),
                        icon: const Icon(Icons.add, size: 18),
                        label: Text(l.totpAddManually),
                      ),
                    ],
                  ),
                ],
              ),
              if (allTotp.isNotEmpty) ...[
                const SizedBox(height: 18),
                _buildSearchField(l),
              ],
              const SizedBox(height: 18),
              if (allTotp.isEmpty)
                _buildEmptyState(context, l, colors)
              else if (filtered.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 48),
                  child: Center(
                    child: Text(
                      l.totpNoMatching,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.muted,
                      ),
                    ),
                  ),
                )
              else
                LayoutBuilder(
                  builder: (context, constraints) {
                    const spacing = 14.0;
                    final width = constraints.maxWidth;
                    final columns = width >= 980
                        ? 3
                        : (width >= 600 ? 2 : 1);
                    final itemWidth =
                        (width - spacing * (columns - 1)) / columns;
                    return Wrap(
                      spacing: spacing,
                      runSpacing: spacing,
                      children: [
                        for (final entry in filtered)
                          SizedBox(
                            width: itemWidth,
                            child: _AuthenticatorEntryCard(
                              entry: entry,
                              now: _now,
                              onOpenDetails: () => _openEntryDetails(entry),
                            ),
                          ),
                      ],
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSearchField(AppLocalizations l) {
    return TextField(
      controller: _searchController,
      onChanged: (value) {
        ref.read(vaultProvider).registerActivity();
        setState(() => _query = value);
      },
      decoration: InputDecoration(
        isDense: true,
        prefixIcon: const Icon(Icons.search),
        hintText: l.totpSearchHint,
        suffixIcon: _query.isEmpty
            ? null
            : IconButton(
                icon: const Icon(Icons.close, size: 18),
                onPressed: () {
                  _searchController.clear();
                  setState(() => _query = '');
                },
              ),
      ),
    );
  }

  Widget _buildEmptyState(
    BuildContext context,
    AppLocalizations l,
    AppColors colors,
  ) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: colors.borderStrong),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: colors.primary.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Icon(
                    Icons.verified_user_outlined,
                    size: 28,
                    color: colors.primary,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  l.totpEmptyTitle,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  l.totpEmptySubtitle,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 18),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    if (isQrCameraSupported())
                      FilledButton.icon(
                        onPressed: _scanQr,
                        icon: const Icon(
                          Icons.qr_code_scanner_rounded,
                          size: 18,
                        ),
                        label: Text(l.totpScanQr),
                      ),
                    OutlinedButton.icon(
                      onPressed: _pasteUriOrSecret,
                      icon: const Icon(
                        Icons.content_paste_go_rounded,
                        size: 18,
                      ),
                      label: Text(l.totpPasteUriOrMigration),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _openManualForm(),
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: Text(l.totpAddManually),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AuthenticatorEntryCard extends StatelessWidget {
  const _AuthenticatorEntryCard({
    required this.entry,
    required this.now,
    required this.onOpenDetails,
  });

  final VaultEntry entry;
  final DateTime now;
  final VoidCallback onOpenDetails;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = AppTheme.colorsOf(context);
    final totp = entry.totp!;
    final subtitle = entry.username.isNotEmpty
        ? entry.username
        : (totp.account.isNotEmpty ? totp.account : l.totpSectionTitle);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.borderStrong),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              EntryMonogramAvatar(
                siteName: entry.siteName,
                size: 40,
                borderRadius: 12,
                fontSize: 16,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.siteName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: l.totpOpenEntryDetails,
                visualDensity: VisualDensity.compact,
                onPressed: onOpenDetails,
                icon: Icon(
                  Icons.open_in_new_rounded,
                  size: 18,
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Divider(height: 1, color: colors.border),
          const SizedBox(height: 10),
          TotpLiveCodePanel(
            config: totp,
            siteName: entry.siteName,
            username: entry.username,
            currentTime: now,
            compact: true,
          ),
        ],
      ),
    );
  }
}
