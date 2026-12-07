import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/localize_helpers.dart';
import '../../../core/security/secure_clipboard_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/update/update_models.dart';
import '../../../l10n/app_localizations.dart';
import '../../../main.dart';
import '../application/update_controller.dart';

Future<void> showUpdateDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (_) => const UpdateDialog(),
  );
}

class UpdateDialog extends ConsumerWidget {
  const UpdateDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = AppTheme.colorsOf(context);
    final state = ref.watch(updateProvider);
    final installer = ref.watch(platformUpdateInstallerProvider);
    final release = state.availableRelease;

    if (release == null) {
      return AlertDialog(
        title: Text(l.checkForUpdates),
        content: Text(l.upToDateStatus),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l.lanSyncDone),
          ),
        ],
      );
    }

    final currentTag = state.currentVersion?.tag ?? 'v1.0.0';
    final isBusy =
        state.status == UpdateStatus.downloading ||
        state.status == UpdateStatus.verifying ||
        state.status == UpdateStatus.installing;
    final showSkipButton =
        state.status == UpdateStatus.available ||
        state.status == UpdateStatus.error;

    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      title: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.system_update_rounded,
              size: 19,
              color: colors.primary,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(l.updateDialogTitle)),
          if (release.isPrerelease)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: theme.colorScheme.tertiaryContainer,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                l.updatePrereleaseBadge,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onTertiaryContainer,
                ),
              ),
            ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceHigh,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      l.updateVersionTransition(currentTag, release.tag),
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w700,
                        color: colors.primary,
                      ),
                    ),
                  ),
                  if (release.publishedAt != null)
                    Text(
                      l.updatePublishedAt(_formatDate(release.publishedAt!)),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  if (release.asset.size != null)
                    Text(
                      l.updatePackageSize(_formatBytes(release.asset.size!)),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                l.updateReleaseNotes,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                constraints: BoxConstraints(
                  maxHeight: state.status == UpdateStatus.completedManualAction
                      ? 96
                      : 150,
                ),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.sidebar,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: colors.border),
                ),
                child: SingleChildScrollView(
                  child: SelectableText(
                    release.releaseNotes.trim().isEmpty
                        ? l.updateNoReleaseNotes
                        : release.releaseNotes.trim(),
                    style: theme.textTheme.bodySmall?.copyWith(
                      height: 1.5,
                      color: colors.onBackground,
                    ),
                  ),
                ),
              ),
              if (!installer.supportsInAppDownload &&
                  state.status != UpdateStatus.completedManualAction) ...[
                const SizedBox(height: 12),
                _NoticeBox(
                  icon: Icons.info_outline_rounded,
                  text: l.updateIosSideloadHint,
                  background: colors.surfaceHigh,
                  borderColor: colors.borderStrong,
                  foreground: colors.onSurfaceVariant,
                ),
              ],
              if (state.status == UpdateStatus.downloading) ...[
                const SizedBox(height: 14),
                Text(
                  l.updateDownloading,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                LinearProgressIndicator(value: state.progress),
                const SizedBox(height: 6),
                Text(
                  _formatProgress(state.receivedBytes, state.totalBytes),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
              if (state.status == UpdateStatus.verifying) ...[
                const SizedBox(height: 14),
                Text(
                  l.updateVerifyingChecksum,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                const LinearProgressIndicator(),
              ],
              if (state.status == UpdateStatus.installing) ...[
                const SizedBox(height: 14),
                Text(
                  l.updateInstalling,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                const LinearProgressIndicator(),
              ],
              if (state.status == UpdateStatus.readyToInstall &&
                  state.installResult?.outcome ==
                      UpdateInstallOutcome.permissionRequested) ...[
                const SizedBox(height: 14),
                _NoticeBox(
                  icon: Icons.admin_panel_settings_outlined,
                  title: l.updateAndroidPermissionTitle,
                  text: l.updateAndroidPermissionBody,
                  background: colors.surfaceHigh,
                  borderColor: colors.primary.withValues(alpha: 0.4),
                  foreground: colors.onBackground,
                ),
              ],
              if (state.status == UpdateStatus.completedManualAction &&
                  state.installResult != null) ...[
                const SizedBox(height: 14),
                _CompletedActionGuidance(
                  result: state.installResult!,
                  onRevealInFinder: () =>
                      ref.read(updateProvider.notifier).revealDownloadedFile(),
                ),
              ],
              if (state.status == UpdateStatus.error &&
                  state.errorCode != null) ...[
                const SizedBox(height: 14),
                _NoticeBox(
                  icon: Icons.error_outline_rounded,
                  text: localizeUpdateError(
                    l,
                    state.errorCode!,
                    state.errorDetail,
                  ),
                  background: theme.colorScheme.errorContainer,
                  borderColor: theme.colorScheme.error.withValues(alpha: 0.4),
                  foreground: theme.colorScheme.onErrorContainer,
                ),
              ],
            ],
          ),
        ),
      ),
      actions: _buildActions(
        context,
        ref,
        l,
        state,
        installer.supportsInAppDownload,
        isBusy,
        showSkipButton,
      ),
    );
  }

  List<Widget> _buildActions(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l,
    UpdateState state,
    bool supportsInAppDownload,
    bool isBusy,
    bool showSkipButton,
  ) {
    if (state.status == UpdateStatus.downloading) {
      return [
        TextButton(
          onPressed: () => ref.read(updateProvider.notifier).cancelDownload(),
          child: Text(l.cancel),
        ),
      ];
    }

    if (isBusy) {
      return const [];
    }

    final controller = ref.read(updateProvider.notifier);
    final isCompleted = state.status == UpdateStatus.completedManualAction;

    final primaryLabel = switch (state.status) {
      UpdateStatus.readyToInstall => l.updateInstallNow,
      UpdateStatus.error => l.updateRetry,
      _ => supportsInAppDownload ? l.updateNow : l.updateDownloadIpa,
    };

    return [
      TextButton(
        onPressed: () => unawaited(controller.openReleasePage()),
        child: Text(l.updateViewOnGitHub),
      ),
      if (showSkipButton)
        TextButton(
          onPressed: () async {
            await controller.ignoreAvailableVersion();
            if (context.mounted) {
              Navigator.of(context).pop();
            }
          },
          child: Text(l.updateSkipVersion),
        ),
      if (isCompleted)
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.lanSyncDone),
        )
      else ...[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.updateLater),
        ),
        FilledButton.icon(
          onPressed: () => unawaited(
            controller.startUpdate(
              onBeforeExit: () async {
                ref.read(vaultProvider).lock();
              },
            ),
          ),
          icon: Icon(
            supportsInAppDownload
                ? Icons.download_rounded
                : Icons.open_in_new_rounded,
            size: 18,
          ),
          label: Text(primaryLabel),
        ),
      ],
    ];
  }

  static String _formatDate(DateTime dt) {
    final local = dt.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  static String _formatProgress(int received, int? total) {
    if (total == null || total <= 0) {
      return _formatBytes(received);
    }
    final pct = ((received / total) * 100).clamp(0, 100).toStringAsFixed(0);
    return '${_formatBytes(received)} / ${_formatBytes(total)} ($pct%)';
  }
}

class _CompletedActionGuidance extends ConsumerWidget {
  const _CompletedActionGuidance({
    required this.result,
    required this.onRevealInFinder,
  });

  final UpdateInstallResult result;
  final VoidCallback onRevealInFinder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = AppTheme.colorsOf(context);

    switch (result.outcome) {
      case UpdateInstallOutcome.openedManualPackage:
        final command = result.guidanceCommand;
        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: colors.surfaceHigh,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: colors.primary.withValues(alpha: 0.4)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.check_circle_outline, size: 18, color: colors.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l.updateMacosGuidanceTitle,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                l.updateMacosGuidanceBody,
                style: theme.textTheme.bodySmall?.copyWith(height: 1.45),
              ),
              if (command != null) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: colors.sidebar,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: colors.border),
                  ),
                  child: SelectableText(
                    command,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () async {
                        await ref
                            .read(secureClipboardProvider)
                            .copyPlain(command);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(l.updateCommandCopied)),
                          );
                        }
                      },
                      icon: const Icon(Icons.copy_rounded, size: 15),
                      label: Text(l.updateCopyCommand),
                    ),
                    OutlinedButton.icon(
                      onPressed: onRevealInFinder,
                      icon: const Icon(Icons.folder_open_rounded, size: 15),
                      label: Text(l.updateShowInFinder),
                    ),
                  ],
                ),
              ],
            ],
          ),
        );
      case UpdateInstallOutcome.launchedInstaller:
        return _NoticeBox(
          icon: Icons.check_circle_outline,
          text: l.updateAndroidLaunched,
          background: colors.surfaceHigh,
          borderColor: colors.primary.withValues(alpha: 0.4),
          foreground: colors.onBackground,
        );
      case UpdateInstallOutcome.readOnlyDirectoryFallback:
        return _NoticeBox(
          icon: Icons.folder_open_rounded,
          text: l.updateWindowsReadOnlyBody,
          background: colors.surfaceHigh,
          borderColor: colors.borderStrong,
          foreground: colors.onBackground,
        );
      case UpdateInstallOutcome.openedExternalPage:
        return _NoticeBox(
          icon: Icons.open_in_new_rounded,
          text: l.updateIosSideloadHint,
          background: colors.surfaceHigh,
          borderColor: colors.borderStrong,
          foreground: colors.onBackground,
        );
      case UpdateInstallOutcome.permissionRequested:
      case UpdateInstallOutcome.restartingForUpdate:
        return const SizedBox.shrink();
    }
  }
}

class _NoticeBox extends StatelessWidget {
  const _NoticeBox({
    required this.icon,
    required this.text,
    required this.background,
    required this.borderColor,
    required this.foreground,
    this.title,
  });

  final IconData icon;
  final String? title;
  final String text;
  final Color background;
  final Color borderColor;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: foreground),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null) ...[
                  Text(
                    title!,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: foreground,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                ],
                Text(
                  text,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: foreground,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
