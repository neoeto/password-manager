import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/security/password_tools.dart';
import '../../../core/security/secure_clipboard_service.dart';
import '../../../core/security/totp_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../../main.dart';
import '../../totp/presentation/totp_widgets.dart';
import '../domain/vault_entry.dart';
import 'entry_screens.dart';

/// 桌面端左侧栏密码库筛选类型
enum VaultFilterType { all, favorites, weak, category }

/// 桌面端右侧栏展示模式
enum DesktopDetailMode { read, edit, create }

/// 规范化分类名称：空分类统一归为 General
String normalizeEntryCategory(String category) {
  final trimmed = category.trim();
  return trimmed.isEmpty ? 'General' : trimmed;
}

/// 桌面端密码库工作区（中间条目列表 + 右侧详情/内联编辑栏）
class DesktopVaultWorkspace extends ConsumerWidget {
  const DesktopVaultWorkspace({
    required this.filterType,
    required this.filterCategory,
    required this.selectedEntryId,
    required this.detailMode,
    this.expandTotpOnCreate = false,
    required this.searchController,
    required this.searchFocusNode,
    required this.onSelectEntry,
    required this.onStartCreate,
    required this.onStartEdit,
    required this.onCancelEdit,
    required this.onSavedEntry,
    required this.onDeletedEntry,
    required this.onResetFilters,
    super.key,
  });

  final VaultFilterType filterType;
  final String? filterCategory;
  final String? selectedEntryId;
  final DesktopDetailMode detailMode;
  final bool expandTotpOnCreate;
  final TextEditingController searchController;
  final FocusNode searchFocusNode;
  final ValueChanged<String> onSelectEntry;
  final VoidCallback onStartCreate;
  final VoidCallback onStartEdit;
  final VoidCallback onCancelEdit;
  final ValueChanged<String> onSavedEntry;
  final VoidCallback onDeletedEntry;
  final VoidCallback onResetFilters;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final colors = AppTheme.colorsOf(context);
    final vault = ref.watch(vaultProvider);

    final filtered = _applyFilter(vault.entries);
    final activeEntry = _resolveActiveEntry(
      filtered: filtered,
      allEntries: vault.sidebarEntries,
    );

    return Row(
      children: [
        _DesktopEntryListPane(
          entries: filtered,
          filterLabel: _resolveFilterLabel(l),
          selectedEntryId: detailMode == DesktopDetailMode.create
              ? null
              : activeEntry?.id,
          searchController: searchController,
          searchFocusNode: searchFocusNode,
          onSelectEntry: onSelectEntry,
          onResetFilters: onResetFilters,
        ),
        Expanded(
          child: Container(
            color: colors.background,
            child: switch (detailMode) {
              DesktopDetailMode.create => _DesktopEntryEditorPane(
                key: ValueKey('desktop-entry-create-$expandTotpOnCreate'),
                expandTotpInitially: expandTotpOnCreate,
                onCancel: onCancelEdit,
                onSaved: onSavedEntry,
              ),
              DesktopDetailMode.edit when activeEntry != null =>
                _DesktopEntryEditorPane(
                  key: ValueKey('desktop-entry-edit-${activeEntry.id}'),
                  existing: activeEntry,
                  onCancel: onCancelEdit,
                  onSaved: onSavedEntry,
                ),
              _ when activeEntry != null => _DesktopEntryDetailPane(
                entry: activeEntry,
                onEdit: onStartEdit,
                onDeleted: onDeletedEntry,
              ),
              _ => _DesktopEmptyDetailPane(onStartCreate: onStartCreate),
            },
          ),
        ),
      ],
    );
  }

  List<VaultEntry> _applyFilter(List<VaultEntry> entries) {
    return switch (filterType) {
      VaultFilterType.all => entries,
      VaultFilterType.favorites => entries.where((e) => e.isFavorite).toList(),
      VaultFilterType.weak => entries.where((e) => e.isWeakPassword).toList(),
      VaultFilterType.category =>
        entries
            .where((e) => normalizeEntryCategory(e.category) == filterCategory)
            .toList(),
    };
  }

  VaultEntry? _resolveActiveEntry({
    required List<VaultEntry> filtered,
    required List<VaultEntry> allEntries,
  }) {
    if (selectedEntryId != null) {
      for (final entry in filtered) {
        if (entry.id == selectedEntryId) return entry;
      }
      if (detailMode == DesktopDetailMode.edit) {
        for (final entry in allEntries) {
          if (entry.id == selectedEntryId) return entry;
        }
      }
    }
    return filtered.isEmpty ? null : filtered.first;
  }

  String _resolveFilterLabel(AppLocalizations l) {
    return switch (filterType) {
      VaultFilterType.all => l.allPasswords,
      VaultFilterType.favorites => l.favorites,
      VaultFilterType.weak => l.weakPasswords,
      VaultFilterType.category => filterCategory ?? l.categories,
    };
  }
}

class _DesktopEntryListPane extends ConsumerWidget {
  const _DesktopEntryListPane({
    required this.entries,
    required this.filterLabel,
    required this.selectedEntryId,
    required this.searchController,
    required this.searchFocusNode,
    required this.onSelectEntry,
    required this.onResetFilters,
  });

  final List<VaultEntry> entries;
  final String filterLabel;
  final String? selectedEntryId;
  final TextEditingController searchController;
  final FocusNode searchFocusNode;
  final ValueChanged<String> onSelectEntry;
  final VoidCallback onResetFilters;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final colors = AppTheme.colorsOf(context);
    final isMac = Theme.of(context).platform == TargetPlatform.macOS;
    final shortcutHint = isMac ? '⌘F' : 'Ctrl+F';

    final listWidth = MediaQuery.sizeOf(context).width >= 1040 ? 300.0 : 256.0;

    return Container(
      width: listWidth,
      decoration: BoxDecoration(
        color: colors.listPane,
        border: Border(right: BorderSide(color: colors.border)),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: colors.border)),
            ),
            child: Column(
              children: [
                TextField(
                  controller: searchController,
                  focusNode: searchFocusNode,
                  onChanged: (value) =>
                      ref.read(vaultProvider).setSearchQuery(value),
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 11,
                    ),
                    prefixIcon: Icon(
                      Icons.search,
                      size: 18,
                      color: colors.muted,
                    ),
                    hintText: l.searchBySiteName,
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (searchController.text.isNotEmpty)
                          IconButton(
                            icon: const Icon(Icons.close, size: 16),
                            onPressed: () {
                              searchController.clear();
                              ref.read(vaultProvider).setSearchQuery('');
                            },
                          ),
                        Container(
                          margin: const EdgeInsets.only(right: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: colors.surface,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: colors.borderStrong),
                          ),
                          child: Text(
                            shortcutHint,
                            style: TextStyle(
                              fontSize: 11,
                              color: colors.muted,
                              fontFamily: 'monospace',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          filterLabel,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(color: colors.onSurfaceVariant),
                        ),
                      ),
                      Text(
                        l.totalEntriesCount(entries.length),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: entries.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.search_off_rounded,
                            size: 36,
                            color: colors.muted,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            l.noMatchingEntries,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: colors.muted),
                          ),
                          const SizedBox(height: 12),
                          FilledButton.tonal(
                            onPressed: () {
                              searchController.clear();
                              ref.read(vaultProvider).setSearchQuery('');
                              onResetFilters();
                            },
                            child: Text(l.viewAllPasswords),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(8),
                    itemCount: entries.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 4),
                    itemBuilder: (context, index) {
                      final entry = entries[index];
                      return _DesktopEntryRow(
                        entry: entry,
                        selected: entry.id == selectedEntryId,
                        onTap: () => onSelectEntry(entry.id),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _DesktopEntryRow extends ConsumerStatefulWidget {
  const _DesktopEntryRow({
    required this.entry,
    required this.selected,
    required this.onTap,
  });

  final VaultEntry entry;
  final bool selected;
  final VoidCallback onTap;

  @override
  ConsumerState<_DesktopEntryRow> createState() => _DesktopEntryRowState();
}

class _DesktopEntryRowState extends ConsumerState<_DesktopEntryRow> {
  var _hovered = false;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final colors = AppTheme.colorsOf(context);
    final entry = widget.entry;
    final isWeak = entry.isWeakPassword;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Material(
        color: widget.selected
            ? colors.surfaceHigh
            : _hovered
            ? colors.surface
            : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: widget.selected ? colors.borderStrong : Colors.transparent,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            height: 62,
            child: Row(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  width: 3,
                  height: widget.selected ? 36 : 0,
                  decoration: BoxDecoration(
                    color: colors.primary,
                    borderRadius: const BorderRadius.horizontal(
                      right: Radius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(width: 9),
                EntryMonogramAvatar(siteName: entry.siteName),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              entry.siteName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: colors.onBackground,
                                  ),
                            ),
                          ),
                          if (entry.hasTotp) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: colors.primary.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(5),
                                border: Border.all(
                                  color: colors.primary.withValues(alpha: 0.35),
                                ),
                              ),
                              child: Text(
                                l.totpBadgeLabel,
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                  color: colors.primary,
                                ),
                              ),
                            ),
                          ],
                          if (isWeak) ...[
                            const SizedBox(width: 6),
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: colors.error,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        entry.username.isEmpty ? l.notSet : entry.username,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(
                          context,
                        ).textTheme.bodySmall?.copyWith(color: colors.muted),
                      ),
                    ],
                  ),
                ),
                if (entry.isFavorite)
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Icon(
                      Icons.star_rounded,
                      size: 16,
                      color: colors.star,
                    ),
                  ),
                if (_hovered || widget.selected)
                  IconButton(
                    tooltip: l.quickCopyPassword,
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      Icons.copy_rounded,
                      size: 16,
                      color: colors.primary,
                    ),
                    onPressed: () async {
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
                  )
                else
                  const SizedBox(width: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DesktopEntryDetailPane extends ConsumerStatefulWidget {
  const _DesktopEntryDetailPane({
    required this.entry,
    required this.onEdit,
    required this.onDeleted,
  });

  final VaultEntry entry;
  final VoidCallback onEdit;
  final VoidCallback onDeleted;

  @override
  ConsumerState<_DesktopEntryDetailPane> createState() =>
      _DesktopEntryDetailPaneState();
}

class _DesktopEntryDetailPaneState
    extends ConsumerState<_DesktopEntryDetailPane> {
  var _passwordVisible = false;

  @override
  void didUpdateWidget(covariant _DesktopEntryDetailPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entry.id != widget.entry.id) {
      _passwordVisible = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = AppTheme.colorsOf(context);
    final entry = widget.entry;
    final strength = evaluatePassword(entry.password);
    final isWeak = entry.isWeakPassword;

    return SingleChildScrollView(
      padding: EdgeInsets.all(
        MediaQuery.sizeOf(context).width >= 1040 ? 28 : 20,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _AdaptiveHeaderLayout(
                identity: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    EntryMonogramAvatar(
                      siteName: entry.siteName,
                      size: 56,
                      borderRadius: 16,
                      fontSize: 22,
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            entry.siteName,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: colors.onBackground,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              _InfoPill(
                                label: normalizeEntryCategory(entry.category),
                                color: colors.primary,
                                background: colors.surfaceHigh,
                                borderColor: colors.borderStrong,
                              ),
                              if (isWeak)
                                _InfoPill(
                                  label: l.weakPasswordHint,
                                  color: colors.error,
                                  background: theme.colorScheme.errorContainer
                                      .withValues(alpha: 0.45),
                                  borderColor: colors.error.withValues(
                                    alpha: 0.35,
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                actions: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    IconButton.outlined(
                      tooltip: l.favorite,
                      style: IconButton.styleFrom(
                        side: BorderSide(color: colors.borderStrong),
                        backgroundColor: colors.surface,
                      ),
                      onPressed: () =>
                          ref.read(vaultProvider).toggleFavorite(entry),
                      icon: Icon(
                        entry.isFavorite
                            ? Icons.star_rounded
                            : Icons.star_outline_rounded,
                        color: entry.isFavorite
                            ? colors.star
                            : colors.muted,
                      ),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colors.onBackground,
                        backgroundColor: colors.surfaceHigh,
                        side: BorderSide(color: colors.borderStrong),
                      ),
                      onPressed: widget.onEdit,
                      icon: Icon(
                        Icons.edit_outlined,
                        size: 16,
                        color: colors.primary,
                      ),
                      label: Text(l.edit),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colors.error,
                        backgroundColor: colors.surface,
                        side: BorderSide(
                          color: colors.error.withValues(alpha: 0.35),
                        ),
                      ),
                      onPressed: () => _confirmDelete(context, entry.id),
                      icon: const Icon(Icons.delete_outline, size: 16),
                      label: Text(l.delete),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Container(
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: colors.borderStrong),
                ),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: _AdaptiveFieldRow(
                        info: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l.username,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.muted,
                              ),
                            ),
                            const SizedBox(height: 4),
                            SelectableText(
                              entry.username.isEmpty
                                  ? l.notSet
                                  : entry.username,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                color: entry.username.isEmpty
                                    ? colors.muted
                                    : colors.onBackground,
                              ),
                            ),
                          ],
                        ),
                        actions: entry.username.isNotEmpty
                            ? OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: colors.onBackground,
                                  backgroundColor: colors.surfaceHigh,
                                  side: BorderSide(
                                    color: colors.borderStrong,
                                  ),
                                ),
                                onPressed: () async {
                                  await ref
                                      .read(secureClipboardProvider)
                                      .copyPlain(entry.username);
                                  if (!context.mounted) return;
                                  showTopToast(context, l.usernameCopied);
                                },
                                icon: Icon(
                                  Icons.copy_rounded,
                                  size: 16,
                                  color: colors.primary,
                                ),
                                label: Text(l.copy),
                              )
                            : null,
                      ),
                    ),
                    Divider(height: 1, color: colors.border),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _AdaptiveFieldRow(
                            info: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l.password,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.muted,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                _passwordVisible
                                    ? ColoredPasswordText(
                                        entry.password,
                                        fontSize: 17,
                                      )
                                    : Text(
                                        '••••••••••••••',
                                        style: TextStyle(
                                          fontSize: 17,
                                          letterSpacing: 2.2,
                                          color: colors.onSurfaceVariant,
                                        ),
                                      ),
                              ],
                            ),
                            actions: Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                IconButton.outlined(
                                  style: IconButton.styleFrom(
                                    backgroundColor: colors.surfaceHigh,
                                    side: BorderSide(
                                      color: colors.borderStrong,
                                    ),
                                  ),
                                  onPressed: () => setState(
                                    () => _passwordVisible = !_passwordVisible,
                                  ),
                                  icon: Icon(
                                    _passwordVisible
                                        ? Icons.visibility_off
                                        : Icons.visibility,
                                    size: 18,
                                    color: colors.tertiary,
                                  ),
                                ),
                                FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: colors.primary,
                                    foregroundColor: colors.onPrimary,
                                  ),
                                  onPressed: () async {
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
                                  icon: const Icon(
                                    Icons.copy_rounded,
                                    size: 16,
                                  ),
                                  label: Text(l.copyPassword),
                                ),
                              ],
                            ),
                          ),
                          if (entry.password.isNotEmpty || !entry.hasTotp) ...[
                            const SizedBox(height: 14),
                            SegmentedStrengthBar(score: strength.score),
                          ],
                        ],
                      ),
                    ),
                    if (entry.hasTotp) ...[
                      Divider(height: 1, color: colors.border),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: TotpLiveCodePanel(
                          config: entry.totp!,
                          siteName: entry.siteName,
                          username: entry.username,
                        ),
                      ),
                    ],
                    Divider(height: 1, color: colors.border),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: _AdaptiveFieldRow(
                        info: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l.website,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.muted,
                              ),
                            ),
                            const SizedBox(height: 4),
                            SelectableText(
                              entry.website.isEmpty
                                  ? l.notSet
                                  : entry.website,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                color: entry.website.isEmpty
                                    ? colors.muted
                                    : colors.tertiary,
                              ),
                            ),
                          ],
                        ),
                        actions: entry.website.isNotEmpty
                            ? Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  OutlinedButton(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: colors.onBackground,
                                      backgroundColor: colors.surfaceHigh,
                                      side: BorderSide(
                                        color: colors.borderStrong,
                                      ),
                                    ),
                                    onPressed: () async {
                                      await ref
                                          .read(secureClipboardProvider)
                                          .copyPlain(entry.website);
                                      if (!context.mounted) return;
                                      showTopToast(context, l.websiteCopied);
                                    },
                                    child: Text(l.copy),
                                  ),
                                  IconButton.outlined(
                                    tooltip: l.openInBrowser,
                                    style: IconButton.styleFrom(
                                      backgroundColor: colors.surfaceHigh,
                                      side: BorderSide(
                                        color: colors.borderStrong,
                                      ),
                                    ),
                                    onPressed: () {
                                      final uri = Uri.tryParse(
                                        entry.website.trim(),
                                      );
                                      if (uri != null) {
                                        launchUrl(uri);
                                      }
                                    },
                                    icon: Icon(
                                      Icons.open_in_new,
                                      size: 18,
                                      color: colors.tertiary,
                                    ),
                                  ),
                                ],
                              )
                            : null,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: colors.borderStrong),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.notes,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.muted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SelectableText(
                      entry.notes.isEmpty ? l.notSet : entry.notes,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: entry.notes.isEmpty
                            ? colors.muted
                            : colors.onBackground,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 16,
                  runSpacing: 6,
                  children: [
                    Text(
                      l.createdAtLabel(_formatDateTime(entry.createdAt)),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.muted,
                      ),
                    ),
                    Text(
                      l.updatedAtLabel(_formatDateTime(entry.updatedAt)),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatDateTime(DateTime dt) {
    final local = dt.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  Future<void> _confirmDelete(BuildContext context, String id) async {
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
      if (context.mounted) {
        widget.onDeleted();
      }
    }
  }
}

class _DesktopEntryEditorPane extends ConsumerStatefulWidget {
  const _DesktopEntryEditorPane({
    this.existing,
    this.expandTotpInitially = false,
    required this.onCancel,
    required this.onSaved,
    super.key,
  });

  final VaultEntry? existing;
  final bool expandTotpInitially;
  final VoidCallback onCancel;
  final ValueChanged<String> onSaved;

  @override
  ConsumerState<_DesktopEntryEditorPane> createState() =>
      _DesktopEntryEditorPaneState();
}

class _DesktopEntryEditorPaneState
    extends ConsumerState<_DesktopEntryEditorPane> {
  late final _site = TextEditingController(
    text: widget.existing?.siteName ?? '',
  );
  late final _username = TextEditingController(
    text: widget.existing?.username ?? '',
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
  late var _passwordVisible = widget.existing == null;
  late TotpConfig? _totpConfig = widget.existing?.totp;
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
    final theme = Theme.of(context);
    final colors = AppTheme.colorsOf(context);
    final vault = ref.watch(vaultProvider);
    final strength = evaluatePassword(_password.text);
    final canSave =
        _site.text.trim().isNotEmpty && !_totpHasError && !vault.loading;

    return SingleChildScrollView(
      padding: EdgeInsets.all(
        MediaQuery.sizeOf(context).width >= 1040 ? 28 : 20,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.existing == null
                              ? l.addPassword
                              : l.editPassword,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          l.desktopInlineEditHint,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: colors.onSurfaceVariant,
                      backgroundColor: colors.surfaceHigh,
                      side: BorderSide(color: colors.borderStrong),
                    ),
                    onPressed: widget.onCancel,
                    child: Text(l.cancel),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: colors.borderStrong),
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final twoColumn = constraints.maxWidth >= 380;
                    final siteField = TextField(
                      controller: _site,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(labelText: l.siteName),
                    );
                    final categoryField = TextField(
                      controller: _category,
                      decoration: InputDecoration(labelText: l.category),
                    );
                    final usernameField = TextField(
                      controller: _username,
                      decoration: InputDecoration(labelText: l.username),
                    );
                    final websiteField = TextField(
                      controller: _website,
                      decoration: InputDecoration(labelText: l.website),
                    );
                    final passwordField = TextField(
                      controller: _password,
                      obscureText: !_passwordVisible,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: l.password,
                        suffixIcon: IconButton(
                          icon: Icon(
                            _passwordVisible
                                ? Icons.visibility_off
                                : Icons.visibility,
                            color: colors.tertiary,
                          ),
                          onPressed: () => setState(
                            () => _passwordVisible = !_passwordVisible,
                          ),
                        ),
                      ),
                    );
                    final generateButton = SizedBox(
                      height: 52,
                      child: FilledButton.tonalIcon(
                        onPressed: () {
                          ref.read(vaultProvider).regeneratePassword();
                          _password.text = ref
                              .read(vaultProvider)
                              .generatedPassword;
                          setState(() {});
                        },
                        icon: const Icon(Icons.auto_fix_high, size: 18),
                        label: Text(l.quickGenerate),
                      ),
                    );

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (twoColumn)
                          Row(
                            children: [
                              Expanded(child: siteField),
                              const SizedBox(width: 16),
                              Expanded(child: categoryField),
                            ],
                          )
                        else ...[
                          siteField,
                          const SizedBox(height: 14),
                          categoryField,
                        ],
                        const SizedBox(height: 16),
                        if (twoColumn)
                          Row(
                            children: [
                              Expanded(child: usernameField),
                              const SizedBox(width: 16),
                              Expanded(child: websiteField),
                            ],
                          )
                        else ...[
                          usernameField,
                          const SizedBox(height: 14),
                          websiteField,
                        ],
                        const SizedBox(height: 16),
                        if (twoColumn)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: passwordField),
                              const SizedBox(width: 12),
                              generateButton,
                            ],
                          )
                        else ...[
                          passwordField,
                          const SizedBox(height: 10),
                          generateButton,
                        ],
                        if (_password.text.isNotEmpty || _totpConfig == null) ...[
                          const SizedBox(height: 12),
                          SegmentedStrengthBar(score: strength.score),
                        ],
                        const SizedBox(height: 14),
                        TotpFormSection(
                          initialConfig: _totpConfig,
                          initiallyExpanded: widget.expandTotpInitially,
                          onChanged: (config, hasError) => setState(() {
                            _totpConfig = config;
                            _totpHasError = hasError;
                          }),
                          onAutoFillFields: (siteName, username) {
                            if (_site.text.trim().isEmpty &&
                                siteName.isNotEmpty) {
                              _site.text = siteName;
                            }
                            if (_username.text.trim().isEmpty &&
                                username.isNotEmpty) {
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
                              widget.onCancel();
                            }
                          },
                        ),
                        const SizedBox(height: 12),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          value: _favorite,
                          onChanged: (value) =>
                              setState(() => _favorite = value),
                          title: Text(l.favorite),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _notes,
                          minLines: 3,
                          maxLines: 6,
                          decoration: InputDecoration(labelText: l.notes),
                        ),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 20),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 12,
                runSpacing: 10,
                children: [
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: colors.onBackground,
                      backgroundColor: colors.surfaceHigh,
                      side: BorderSide(color: colors.borderStrong),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 14,
                      ),
                    ),
                    onPressed: widget.onCancel,
                    child: Text(l.cancel),
                  ),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: colors.primary,
                      foregroundColor: colors.onPrimary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 22,
                        vertical: 14,
                      ),
                    ),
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
                            if (context.mounted) {
                              widget.onSaved(entry.id);
                            }
                          },
                    child: Text(l.saveEncryptedEntry),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DesktopEmptyDetailPane extends StatelessWidget {
  const _DesktopEmptyDetailPane({required this.onStartCreate});

  final VoidCallback onStartCreate;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = AppTheme.colorsOf(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: colors.borderStrong),
              ),
              child: Icon(
                Icons.lock_outline_rounded,
                size: 28,
                color: colors.primary,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              l.selectEntryHint,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              l.selectEntrySubhint,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: colors.primary,
                foregroundColor: colors.onPrimary,
              ),
              onPressed: onStartCreate,
              icon: const Icon(Icons.add, size: 18),
              label: Text(l.newEntry),
            ),
          ],
        ),
      ),
    );
  }
}

class _AdaptiveHeaderLayout extends StatelessWidget {
  const _AdaptiveHeaderLayout({
    required this.identity,
    required this.actions,
  });

  final Widget identity;
  final Widget actions;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 440) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: identity),
              const SizedBox(width: 12),
              actions,
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            identity,
            const SizedBox(height: 14),
            actions,
          ],
        );
      },
    );
  }
}

class _AdaptiveFieldRow extends StatelessWidget {
  const _AdaptiveFieldRow({required this.info, this.actions});

  final Widget info;
  final Widget? actions;

  @override
  Widget build(BuildContext context) {
    if (actions == null) return info;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 340) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: info),
              const SizedBox(width: 12),
              actions!,
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            info,
            const SizedBox(height: 12),
            actions!,
          ],
        );
      },
    );
  }
}

class _InfoPill extends StatelessWidget {
  const _InfoPill({
    required this.label,
    required this.color,
    required this.background,
    required this.borderColor,
  });

  final String label;
  final Color color;
  final Color background;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: borderColor),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
