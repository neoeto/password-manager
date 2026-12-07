import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/i18n/localize_helpers.dart';
import '../../../core/security/password_tools.dart';
import '../../../core/security/secure_clipboard_service.dart';
import '../../../core/security/totp_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../../main.dart';
import '../../totp/presentation/totp_widgets.dart';
import '../domain/vault_entry.dart';

class EntryListScreen extends ConsumerWidget {
  const EntryListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final vault = ref.watch(vaultProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(l.vault),
        actions: [
          IconButton(
            onPressed: () => ref.read(vaultProvider).lock(),
            icon: const Icon(Icons.lock_person),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              onChanged: (value) =>
                  ref.read(vaultProvider).setSearchQuery(value),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: l.searchBySiteName,
              ),
            ),
          ),
          Expanded(
            child: vault.entries.isEmpty
                ? Center(child: Text(l.noPasswordsSaved))
                : RefreshIndicator(
                    onRefresh: () => ref.read(vaultProvider).refreshEntries(),
                    child: ListView.builder(
                      itemCount: vault.entries.length,
                      itemBuilder: (context, index) {
                        final entry = vault.entries[index];
                        return Card(
                          child: ListTile(
                            leading: CircleAvatar(
                              child: Text(
                                entry.siteName.characters.first.toUpperCase(),
                              ),
                            ),
                            title: Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    entry.siteName,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (entry.hasTotp) ...[
                                  const SizedBox(width: 6),
                                  _TotpBadgePill(label: l.totpBadgeLabel),
                                ],
                              ],
                            ),
                            subtitle: Text(
                              '${entry.username} • ${entry.category}',
                            ),
                            trailing: Icon(
                              entry.isFavorite ? Icons.star : Icons.chevron_right,
                            ),
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    EntryDetailScreen(entryId: entry.id),
                              ),
                            ),
                            onLongPress: () async {
                              final outcome = await ref
                                  .read(secureClipboardProvider)
                                  .copySensitive(entry.password);
                              if (!context.mounted) return;
                              showTopToast(
                                context,
                                formatSensitiveCopiedMessage(
                                  l,
                                  l.passwordCopied,
                                  outcome,
                                ),
                              );
                            },
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class EntryDetailScreen extends ConsumerWidget {
  const EntryDetailScreen({required this.entryId, super.key});

  final String entryId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    return FutureBuilder<VaultEntry>(
      future: ref.read(vaultProvider).loadEntry(entryId),
      builder: (context, snapshot) {
        final entry = snapshot.data;
        return Scaffold(
          appBar: AppBar(
            title: Text(entry?.siteName ?? l.password),
            actions: [
              if (entry != null)
                IconButton(
                  icon: const Icon(Icons.edit),
                  onPressed: () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute<void>(
                      builder: (_) => EntryFormScreen(existing: entry),
                    ),
                  ),
                ),
            ],
          ),
          body: entry == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _CopyTile(
                      label: l.username,
                      value: entry.username,
                      copiedMessage: l.usernameCopied,
                    ),
                    if (entry.password.isNotEmpty || !entry.hasTotp)
                      _CopyTile(
                        label: l.password,
                        value: entry.password,
                        obscure: true,
                        sensitive: true,
                        copiedMessage: l.passwordCopied,
                      ),
                    if (entry.hasTotp)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppTheme.colorsOf(context).surface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: AppTheme.colorsOf(context).borderStrong,
                            ),
                          ),
                          child: TotpLiveCodePanel(
                            config: entry.totp!,
                            siteName: entry.siteName,
                            username: entry.username,
                          ),
                        ),
                      ),
                    ListTile(
                      title: Text(l.website),
                      subtitle: Text(
                        entry.website.isEmpty ? l.notSet : entry.website,
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.open_in_new),
                        onPressed: entry.website.isEmpty
                            ? null
                            : () => launchUrl(Uri.parse(entry.website)),
                      ),
                    ),
                    ListTile(
                      title: Text(l.notes),
                      subtitle: Text(entry.notes),
                    ),
                    if (entry.password.isNotEmpty || !entry.hasTotp)
                      ListTile(
                        title: Text(l.strength),
                        subtitle: Text(localizeStrengthLabel(
                          l,
                          evaluatePassword(entry.password).score,
                        )),
                      ),
                    const SizedBox(height: 24),
                    FilledButton.tonalIcon(
                      onPressed: () => _confirmDelete(context, ref, entry.id),
                      icon: const Icon(Icons.delete),
                      label: Text(l.deleteEntry),
                    ),
                  ],
                ),
        );
      },
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    String id,
  ) async {
    final l = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(l.deletePasswordTitle),
        content: Text(l.deleteEntryConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.delete),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await ref.read(vaultProvider).deleteEntry(id);
      if (context.mounted) Navigator.pop(context);
    }
  }
}

class EntryFormScreen extends ConsumerStatefulWidget {
  const EntryFormScreen({
    this.existing,
    this.expandTotpInitially = false,
    this.initialTotp,
    super.key,
  });

  final VaultEntry? existing;
  final bool expandTotpInitially;
  final ParsedOtpAccount? initialTotp;

  @override
  ConsumerState<EntryFormScreen> createState() => _EntryFormScreenState();
}

class _EntryFormScreenState extends ConsumerState<EntryFormScreen> {
  late final _site = TextEditingController(
    text: widget.existing?.siteName ?? widget.initialTotp?.siteName ?? '',
  );
  late final _username = TextEditingController(
    text: widget.existing?.username ?? widget.initialTotp?.username ?? '',
  );
  late final _password = TextEditingController(
    text: widget.existing?.password ?? '',
  );
  late final _website = TextEditingController(
    text: widget.existing?.website ?? '',
  );
  late final _notes = TextEditingController(text: widget.existing?.notes ?? '');
  late final _category = TextEditingController(
    text: widget.existing?.category ?? 'General',
  );
  late var _favorite = widget.existing?.isFavorite ?? false;
  late TotpConfig? _totpConfig =
      widget.existing?.totp ?? widget.initialTotp?.config;
  var _totpHasError = false;

  @override
  void dispose() {
    _site.dispose();
    _username.dispose();
    _password.dispose();
    _website.dispose();
    _notes.dispose();
    _category.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final strength = evaluatePassword(_password.text);
    final canSave = _site.text.trim().isNotEmpty && !_totpHasError;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? l.addPassword : l.editPassword),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _site,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: l.siteName),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _username,
            decoration: InputDecoration(labelText: l.username),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _password,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: l.password,
              suffixIcon: IconButton(
                icon: const Icon(Icons.auto_fix_high),
                onPressed: () {
                  ref.read(vaultProvider).regeneratePassword();
                  _password.text = ref.read(vaultProvider).generatedPassword;
                  setState(() {});
                },
              ),
            ),
          ),
          if (_password.text.isNotEmpty || _totpConfig == null) ...[
            const SizedBox(height: 8),
            LinearProgressIndicator(value: strength.score / 5),
            Text(l.strengthLabel(localizeStrengthLabel(l, strength.score))),
          ],
          const SizedBox(height: 14),
          TotpFormSection(
            initialConfig: _totpConfig,
            initiallyExpanded:
                widget.expandTotpInitially || widget.initialTotp != null,
            onChanged: (config, hasError) => setState(() {
              _totpConfig = config;
              _totpHasError = hasError;
            }),
            onAutoFillFields: (siteName, username) {
              if (_site.text.trim().isEmpty && siteName.isNotEmpty) {
                _site.text = siteName;
              }
              if (_username.text.trim().isEmpty && username.isNotEmpty) {
                _username.text = username;
              }
              setState(() {});
            },
            onMigrationBatchScanned: (batch) async {
              final imported = await showTotpImportBatchDialog(
                context,
                ref,
                batch,
              );
              if (imported && context.mounted) {
                Navigator.of(context).pop();
              }
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _website,
            decoration: InputDecoration(labelText: l.website),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _category,
            decoration: InputDecoration(labelText: l.category),
          ),
          SwitchListTile(
            value: _favorite,
            onChanged: (value) => setState(() => _favorite = value),
            title: Text(l.favorite),
          ),
          TextField(
            controller: _notes,
            minLines: 3,
            maxLines: 6,
            decoration: InputDecoration(labelText: l.notes),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: !canSave
                ? null
                : () async {
                    final entry = ref
                        .read(vaultProvider)
                        .buildEntry(
                          existing: widget.existing,
                          siteName: _site.text,
                          username: _username.text,
                          password: _password.text,
                          website: _website.text,
                          notes: _notes.text,
                          category: _category.text,
                          isFavorite: _favorite,
                          totp: _totpConfig,
                          clearTotp:
                              widget.existing?.totp != null &&
                              _totpConfig == null,
                        );
                    await ref.read(vaultProvider).saveEntry(entry);
                    if (context.mounted) Navigator.pop(context);
                  },
            child: Text(l.saveEncryptedEntry),
          ),
        ],
      ),
    );
  }
}

class _TotpBadgePill extends StatelessWidget {
  const _TotpBadgePill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = AppTheme.colorsOf(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: colors.primary.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: colors.primary.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: colors.primary,
        ),
      ),
    );
  }
}

class _CopyTile extends ConsumerStatefulWidget {
  const _CopyTile({
    required this.label,
    required this.value,
    required this.copiedMessage,
    this.obscure = false,
    this.sensitive = false,
  });

  final String label;
  final String value;
  final String copiedMessage;
  final bool obscure;
  final bool sensitive;

  @override
  ConsumerState<_CopyTile> createState() => _CopyTileState();
}

class _CopyTileState extends ConsumerState<_CopyTile> {
  var _visible = false;

  Future<void> _handleCopy() async {
    final l = AppLocalizations.of(context)!;
    final clipboard = ref.read(secureClipboardProvider);
    if (widget.sensitive) {
      final outcome = await clipboard.copySensitive(widget.value);
      if (!mounted) return;
      showTopToast(
        context,
        formatSensitiveCopiedMessage(l, widget.copiedMessage, outcome),
      );
    } else {
      await clipboard.copyPlain(widget.value);
      if (!mounted) return;
      showTopToast(context, widget.copiedMessage);
    }
  }

  @override
  Widget build(BuildContext context) {
    final value = widget.obscure && !_visible ? '••••••••••••' : widget.value;
    return ListTile(
      title: Text(widget.label),
      subtitle: Text(value),
      trailing: Wrap(
        children: [
          if (widget.obscure)
            IconButton(
              onPressed: () => setState(() => _visible = !_visible),
              icon: Icon(_visible ? Icons.visibility_off : Icons.visibility),
            ),
          IconButton(onPressed: _handleCopy, icon: const Icon(Icons.copy)),
        ],
      ),
    );
  }
}

/// 顶部浮动提示：使用 Overlay 实现，2 秒后自动消失
void showTopToast(BuildContext context, String message) {
  final overlay = Overlay.maybeOf(context);
  if (overlay == null) return;
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (ctx) {
      final colors = AppTheme.colorsOf(ctx);
      final toastBg = Theme.of(ctx).brightness == Brightness.dark
          ? colors.surfaceHigh
          : colors.surface;
      return Positioned(
        top: MediaQuery.of(ctx).padding.top + 16,
        left: 24,
        right: 24,
        child: IgnorePointer(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Material(
                elevation: 6,
                color: toastBg,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color: colors.primary.withValues(alpha: 0.45),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.check_circle_outline,
                        size: 18,
                        color: colors.primary,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          message,
                          style: TextStyle(color: colors.onBackground),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
  overlay.insert(entry);
  Future.delayed(const Duration(seconds: 2), () {
    if (entry.mounted) {
      entry.remove();
    }
  });
}

/// 四段式密码强度指示条
class SegmentedStrengthBar extends StatelessWidget {
  const SegmentedStrengthBar({
    required this.score,
    this.showLabel = true,
    this.barHeight = 6,
    super.key,
  });

  final int score;
  final bool showLabel;
  final double barHeight;

  static int segmentCount(int score) {
    if (score <= 1) return 1;
    if (score == 2) return 2;
    if (score <= 4) return 3;
    return 4;
  }

  static Color segmentColor(int score, [AppColors colors = AppColors.dark]) {
    if (score <= 1) return colors.error;
    if (score == 2) return colors.warning;
    if (score <= 4) return colors.tertiary;
    return colors.primary;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final colors = AppTheme.colorsOf(context);
    final activeBars = segmentCount(score);
    final activeColor = segmentColor(score, colors);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (var i = 1; i <= 4; i++) ...[
              if (i > 1) const SizedBox(width: 6),
              Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  height: barHeight,
                  decoration: BoxDecoration(
                    color: i <= activeBars ? activeColor : colors.surfaceHigh,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
            ],
          ],
        ),
        if (showLabel) ...[
          const SizedBox(height: 6),
          Text(
            l.strengthLabel(localizeStrengthLabel(l, score)),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: activeColor,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ],
    );
  }
}

/// 等宽着色密码文本：区分字母、数字与符号，提升桌面核对可读性
class ColoredPasswordText extends StatelessWidget {
  const ColoredPasswordText(
    this.password, {
    this.fontSize = 16,
    this.textAlign = TextAlign.start,
    super.key,
  });

  final String password;
  final double fontSize;
  final TextAlign textAlign;

  @override
  Widget build(BuildContext context) {
    final colors = AppTheme.colorsOf(context);
    final baseStyle = TextStyle(
      fontFamily: 'monospace',
      fontFamilyFallback: const ['Menlo', 'Consolas', 'Courier New'],
      fontSize: fontSize,
      fontWeight: FontWeight.w600,
      letterSpacing: 1.1,
      height: 1.45,
    );
    final spans = <TextSpan>[
      for (final ch in password.characters)
        TextSpan(
          text: ch,
          style: TextStyle(color: _colorForChar(ch, colors)),
        ),
    ];
    return SelectableText.rich(
      TextSpan(style: baseStyle, children: spans),
      textAlign: textAlign,
    );
  }

  Color _colorForChar(String ch, AppColors colors) {
    if (RegExp(r'^[0-9]$').hasMatch(ch)) return colors.tertiary;
    if (RegExp(r'^[A-Za-z]$').hasMatch(ch)) return colors.onBackground;
    return colors.primary;
  }
}

/// 站点首字母徽章：按站点名称稳定分配柔和色调
class EntryMonogramAvatar extends StatelessWidget {
  const EntryMonogramAvatar({
    required this.siteName,
    this.size = 38,
    this.borderRadius = 11,
    this.fontSize = 15,
    super.key,
  });

  final String siteName;
  final double size;
  final double borderRadius;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final colors = AppTheme.colorsOf(context);
    final palette = [
      colors.primary,
      colors.tertiary,
      colors.avatarAccent,
      colors.warning,
    ];
    final trimmed = siteName.trim();
    final initial = trimmed.isEmpty
        ? '?'
        : trimmed.characters.first.toUpperCase();
    var sum = 0;
    for (final unit in trimmed.codeUnits) {
      sum += unit;
    }
    final accent = palette[sum % palette.length];
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Text(
        initial,
        style: TextStyle(
          color: accent,
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

