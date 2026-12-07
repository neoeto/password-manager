import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/localize_helpers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/update/update_models.dart';
import '../../../l10n/app_localizations.dart';
import '../application/update_controller.dart';
import 'update_dialog.dart';

/// Shared update & version tiles rendered in both mobile and desktop settings views.
class UpdateSettingsTiles extends ConsumerWidget {
  const UpdateSettingsTiles({this.contentPadding, super.key});

  final EdgeInsetsGeometry? contentPadding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final colors = AppTheme.colorsOf(context);
    final updateState = ref.watch(updateProvider);
    final controller = ref.read(updateProvider.notifier);

    final versionLabel = updateState.currentVersion?.displayVersion ?? 'v1.0.0';
    final availableRelease = updateState.availableRelease;

    final String? checkSubtitle = switch (updateState.status) {
      UpdateStatus.checking => l.checkingForUpdates,
      UpdateStatus.upToDate => l.upToDateStatus,
      UpdateStatus.available ||
      UpdateStatus.readyToInstall ||
      UpdateStatus.completedManualAction
          when availableRelease != null =>
        l.updateAvailableBadge(availableRelease.tag),
      UpdateStatus.downloading => l.updateDownloading,
      UpdateStatus.verifying => l.updateVerifyingChecksum,
      UpdateStatus.installing => l.updateInstalling,
      UpdateStatus.error when updateState.errorCode != null =>
        localizeUpdateError(
          l,
          updateState.errorCode!,
          updateState.errorDetail,
        ),
      _ => null,
    };

    Widget trailing;
    if (updateState.isBusy) {
      trailing = const SizedBox(
        width: 18,
        height: 18,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    } else if (availableRelease != null) {
      trailing = Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: colors.primary.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: colors.primary.withValues(alpha: 0.35)),
        ),
        child: Text(
          l.updateAvailableBadge(availableRelease.tag),
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: colors.primary,
          ),
        ),
      );
    } else {
      trailing = const Icon(Icons.chevron_right);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
          contentPadding: contentPadding,
          leading: const Icon(Icons.info_outline_rounded),
          title: Text(l.currentVersionLabel),
          trailing: Text(
            versionLabel,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
              fontFamily: 'monospace',
            ),
          ),
        ),
        SwitchListTile(
          contentPadding: contentPadding,
          value: updateState.preferences.autoCheckEnabled,
          onChanged: (enabled) =>
              unawaited(controller.setAutoCheckEnabled(enabled)),
          title: Text(l.autoCheckUpdates),
          subtitle: Text(l.autoCheckUpdatesSubtitle),
        ),
        SwitchListTile(
          contentPadding: contentPadding,
          value: updateState.preferences.includePrereleases,
          onChanged: (enabled) =>
              unawaited(controller.setIncludePrereleases(enabled)),
          title: Text(l.includePrereleases),
          subtitle: Text(l.includePrereleasesSubtitle),
        ),
        ListTile(
          contentPadding: contentPadding,
          leading: Icon(Icons.system_update_rounded, color: colors.primary),
          title: Text(l.checkForUpdates),
          subtitle: checkSubtitle != null ? Text(checkSubtitle) : null,
          trailing: trailing,
          onTap: () => _onCheckTapped(context, ref),
        ),
      ],
    );
  }

  Future<void> _onCheckTapped(BuildContext context, WidgetRef ref) async {
    final l = AppLocalizations.of(context)!;
    final current = ref.read(updateProvider);
    if (current.availableRelease != null &&
        (current.status == UpdateStatus.available ||
            current.status == UpdateStatus.readyToInstall ||
            current.status == UpdateStatus.downloading ||
            current.status == UpdateStatus.verifying ||
            current.status == UpdateStatus.completedManualAction)) {
      await showUpdateDialog(context);
      return;
    }

    await ref.read(updateProvider.notifier).checkForUpdatesManually();
    if (!context.mounted) return;

    final next = ref.read(updateProvider);
    if (next.availableRelease != null &&
        next.status == UpdateStatus.available) {
      await showUpdateDialog(context);
      return;
    }

    if (next.status == UpdateStatus.upToDate) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l.upToDateStatus)),
      );
    } else if (next.status == UpdateStatus.error && next.errorCode != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            localizeUpdateError(l, next.errorCode!, next.errorDetail),
          ),
        ),
      );
    }
  }
}
