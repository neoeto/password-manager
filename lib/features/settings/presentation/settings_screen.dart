import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/i18n/locale_provider.dart';
import '../../../core/i18n/localize_helpers.dart';
import '../../../core/layout/responsive.dart';
import '../../../core/security/clipboard_security_preferences.dart';
import '../../../core/security/platform_secret_storage.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/theme_mode_provider.dart';
import '../../../core/webdav/webdav_service.dart';
import '../../../l10n/app_localizations.dart';
import '../../../main.dart';
import '../../bootstrap/application/vault_controller.dart';
import '../../sync/presentation/lan_sync_screen.dart';
import '../../update/presentation/update_settings_section.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({
    this.embedded = false,
    this.onOpenLanSync,
    super.key,
  });

  final bool embedded;
  final VoidCallback? onOpenLanSync;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final vault = ref.watch(vaultProvider);
    final clipboardPrefs = ref.watch(clipboardPreferencesProvider);
    final currentLocale = ref.watch(localeProvider);
    final localeCode = currentLocale?.languageCode ?? 'system';
    final themeMode = ref.watch(themeModeProvider);

    if (Responsive.isDesktop(context)) {
      return _buildDesktop(
        context,
        ref,
        l,
        vault,
        clipboardPrefs,
        localeCode,
        themeMode,
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(l.settings)),
      body: ListView(
        children: [
          if (vault.biometricAvailable)
            SwitchListTile(
              value: vault.biometricsEnabled,
              onChanged: (enabled) => enabled
                  ? ref
                        .read(vaultProvider)
                        .enableBiometrics(
                          localizedReason: l.biometricEnableReason,
                        )
                  : ref.read(vaultProvider).disableBiometrics(),
              title: Text(l.enableBiometricUnlock),
              subtitle: Text(l.biometricSubtitle),
            ),
          _buildAutoLockTile(ref, l, vault),
          _buildClipboardAutoClearTile(ref, l, clipboardPrefs),
          _buildClipboardSensitiveTile(ref, l, clipboardPrefs),
          _buildClipboardClearOnLockTile(ref, l, clipboardPrefs),
          _buildLanguageTile(ref, l, localeCode),
          _buildThemeModeTile(ref, l, themeMode),
          ListTile(
            leading: const Icon(Icons.key),
            title: Text(l.changeMasterPassword),
            onTap: () => showDialog<void>(
              context: context,
              builder: (_) => const _ChangePasswordDialog(),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.ios_share),
            title: Text(l.exportBackup),
            onTap: () => _export(context, ref),
          ),
          ListTile(
            leading: const Icon(Icons.file_open),
            title: Text(l.importBackup),
            onTap: () => _import(context, ref),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.wifi_tethering),
            title: Text(l.lanSync),
            subtitle: Text(l.lanSyncSubtitle),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _openLanSync(context),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.cloud_outlined),
            title: Text(l.webdavSettings),
            onTap: () => showDialog<void>(
              context: context,
              builder: (_) => _WebDavConfigDialog(ref: ref),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.cloud_upload_outlined),
            title: Text(l.webdavExportBackup),
            onTap: () => _webdavExport(context, ref),
          ),
          ListTile(
            leading: const Icon(Icons.cloud_download_outlined),
            title: Text(l.webdavImportBackup),
            onTap: () => _webdavImport(context, ref),
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Text(
              l.aboutAndUpdates,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: Theme.of(context).colorScheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const UpdateSettingsTiles(),
          const Divider(),
          ListTile(
            leading: Icon(
              Icons.delete_forever,
              color: Theme.of(context).colorScheme.error,
            ),
            title: Text(l.resetLocalVault),
            subtitle: Text(l.resetLocalVaultSubtitle),
            onTap: () => _reset(context, ref),
          ),
          if (vault.error != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                localizeVaultError(l, vault.error!),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
    );
  }

  void _openLanSync(BuildContext context) {
    if (onOpenLanSync != null) {
      onOpenLanSync!();
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const LanSyncScreen()),
    );
  }

  Widget _buildAutoLockTile(
    WidgetRef ref,
    AppLocalizations l,
    VaultController vault,
  ) {
    return ListTile(
      title: Text(l.autoLock),
      subtitle: Text(l.autoLockSubtitle),
      trailing: DropdownButton<int>(
        value: switch (vault.autoLockSeconds) {
          60 || 300 || 900 || 0 => vault.autoLockSeconds,
          _ => 300,
        },
        items: [
          DropdownMenuItem(value: 60, child: Text(l.oneMin)),
          DropdownMenuItem(value: 300, child: Text(l.fiveMin)),
          DropdownMenuItem(value: 900, child: Text(l.fifteenMin)),
          DropdownMenuItem(value: 0, child: Text(l.never)),
        ],
        onChanged: (value) {
          if (value != null) {
            ref.read(vaultProvider).setAutoLockSeconds(value);
          }
        },
      ),
    );
  }

  Widget _buildClipboardAutoClearTile(
    WidgetRef ref,
    AppLocalizations l,
    ClipboardSecurityPreferences prefs, {
    EdgeInsetsGeometry? contentPadding,
  }) {
    return ListTile(
      contentPadding: contentPadding,
      title: Text(l.clipboardAutoClear),
      subtitle: Text(l.clipboardAutoClearSubtitle),
      trailing: DropdownButton<int>(
        value: ClipboardSecurityPreferences.normalizeAutoClearSeconds(
          prefs.autoClearSeconds,
        ),
        items: [
          DropdownMenuItem(value: 15, child: Text(l.fifteenSec)),
          DropdownMenuItem(value: 30, child: Text(l.thirtySec)),
          DropdownMenuItem(value: 60, child: Text(l.oneMin)),
          DropdownMenuItem(value: 120, child: Text(l.twoMin)),
          DropdownMenuItem(value: 0, child: Text(l.never)),
        ],
        onChanged: (value) {
          if (value != null) {
            ref
                .read(clipboardPreferencesProvider.notifier)
                .setAutoClearSeconds(value);
          }
        },
      ),
    );
  }

  Widget _buildClipboardSensitiveTile(
    WidgetRef ref,
    AppLocalizations l,
    ClipboardSecurityPreferences prefs, {
    EdgeInsetsGeometry? contentPadding,
  }) {
    return SwitchListTile(
      contentPadding: contentPadding,
      value: prefs.markAsSensitive,
      onChanged: (enabled) => ref
          .read(clipboardPreferencesProvider.notifier)
          .setMarkAsSensitive(enabled),
      title: Text(l.clipboardSensitiveMarker),
      subtitle: Text(l.clipboardSensitiveMarkerSubtitle),
    );
  }

  Widget _buildClipboardClearOnLockTile(
    WidgetRef ref,
    AppLocalizations l,
    ClipboardSecurityPreferences prefs, {
    EdgeInsetsGeometry? contentPadding,
  }) {
    return SwitchListTile(
      contentPadding: contentPadding,
      value: prefs.clearOnLock,
      onChanged: (enabled) => ref
          .read(clipboardPreferencesProvider.notifier)
          .setClearOnLock(enabled),
      title: Text(l.clipboardClearOnLock),
      subtitle: Text(l.clipboardClearOnLockSubtitle),
    );
  }

  Widget _buildLanguageTile(
    WidgetRef ref,
    AppLocalizations l,
    String localeCode, {
    EdgeInsetsGeometry? contentPadding,
  }) {
    return ListTile(
      contentPadding: contentPadding,
      title: Text(l.language),
      trailing: DropdownButton<String>(
        value: localeCode,
        items: [
          DropdownMenuItem(value: 'system', child: Text(l.followSystem)),
          DropdownMenuItem(value: 'zh', child: Text(l.chinese)),
          DropdownMenuItem(value: 'en', child: Text(l.english)),
        ],
        onChanged: (value) {
          if (value == null) return;
          final locale = switch (value) {
            'zh' => const Locale('zh'),
            'en' => const Locale('en'),
            _ => null,
          };
          ref.read(localeProvider.notifier).setLocale(locale);
        },
      ),
    );
  }

  Widget _buildThemeModeTile(
    WidgetRef ref,
    AppLocalizations l,
    ThemeMode themeMode, {
    EdgeInsetsGeometry? contentPadding,
  }) {
    return ListTile(
      contentPadding: contentPadding,
      title: Text(l.themeMode),
      trailing: DropdownButton<ThemeMode>(
        value: themeMode,
        items: [
          DropdownMenuItem(
            value: ThemeMode.system,
            child: Text(l.followSystem),
          ),
          DropdownMenuItem(
            value: ThemeMode.light,
            child: Text(l.themeLight),
          ),
          DropdownMenuItem(
            value: ThemeMode.dark,
            child: Text(l.themeDark),
          ),
        ],
        onChanged: (value) {
          if (value != null) {
            ref.read(themeModeProvider.notifier).setThemeMode(value);
          }
        },
      ),
    );
  }

  Widget _buildDesktop(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l,
    VaultController vault,
    ClipboardSecurityPreferences clipboardPrefs,
    String localeCode,
    ThemeMode themeMode,
  ) {
    final theme = Theme.of(context);
    final colors = AppTheme.colorsOf(context);
    final isMac = theme.platform == TargetPlatform.macOS;
    final mod = isMac ? '⌘' : 'Ctrl+';

    return Scaffold(
      appBar: embedded ? null : AppBar(title: Text(l.settings)),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (embedded) ...[
                  Text(
                    l.settings,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _SettingsCard(
                        icon: Icons.shield_outlined,
                        title: l.securityAndUnlock,
                        children: [
                          if (vault.biometricAvailable)
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              value: vault.biometricsEnabled,
                              onChanged: (enabled) => enabled
                                  ? ref
                                        .read(vaultProvider)
                                        .enableBiometrics(
                                          localizedReason:
                                              l.biometricEnableReason,
                                        )
                                  : ref
                                        .read(vaultProvider)
                                        .disableBiometrics(),
                              title: Text(l.enableBiometricUnlock),
                              subtitle: Text(l.biometricSubtitle),
                            ),
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(l.autoLock),
                              subtitle: Text(l.autoLockSubtitle),
                              trailing: DropdownButton<int>(
                                value: switch (vault.autoLockSeconds) {
                                  60 || 300 || 900 || 0 =>
                                    vault.autoLockSeconds,
                                  _ => 300,
                                },
                                items: [
                                  DropdownMenuItem(
                                    value: 60,
                                    child: Text(l.oneMin),
                                  ),
                                  DropdownMenuItem(
                                    value: 300,
                                    child: Text(l.fiveMin),
                                  ),
                                  DropdownMenuItem(
                                    value: 900,
                                    child: Text(l.fifteenMin),
                                  ),
                                  DropdownMenuItem(
                                    value: 0,
                                    child: Text(l.never),
                                  ),
                                ],
                                onChanged: (value) {
                                  if (value != null) {
                                    ref
                                        .read(vaultProvider)
                                        .setAutoLockSeconds(value);
                                  }
                                },
                              ),
                            ),
                          ),
                          _buildClipboardAutoClearTile(
                            ref,
                            l,
                            clipboardPrefs,
                            contentPadding: EdgeInsets.zero,
                          ),
                          _buildClipboardSensitiveTile(
                            ref,
                            l,
                            clipboardPrefs,
                            contentPadding: EdgeInsets.zero,
                          ),
                          _buildClipboardClearOnLockTile(
                            ref,
                            l,
                            clipboardPrefs,
                            contentPadding: EdgeInsets.zero,
                          ),
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              Icons.key,
                              color: colors.primary,
                            ),
                            title: Text(l.changeMasterPassword),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => showDialog<void>(
                              context: context,
                              builder: (_) => const _ChangePasswordDialog(),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: _SettingsCard(
                        icon: Icons.cloud_sync_outlined,
                        title: l.backupAndSync,
                        children: [
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              Icons.wifi_tethering,
                              color: colors.primary,
                            ),
                            title: Text(l.lanSync),
                            subtitle: Text(l.lanSyncSubtitle),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => _openLanSync(context),
                          ),
                          const Divider(height: 16),
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.cloud_outlined),
                            title: Text(l.webdavSettings),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => showDialog<void>(
                              context: context,
                              builder: (_) => _WebDavConfigDialog(ref: ref),
                            ),
                          ),
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.cloud_upload_outlined),
                            title: Text(l.webdavExportBackup),
                            onTap: () => _webdavExport(context, ref),
                          ),
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(
                              Icons.cloud_download_outlined,
                            ),
                            title: Text(l.webdavImportBackup),
                            onTap: () => _webdavImport(context, ref),
                          ),
                          const Divider(height: 16),
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.ios_share),
                            title: Text(l.exportBackup),
                            onTap: () => _export(context, ref),
                          ),
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.file_open),
                            title: Text(l.importBackup),
                            onTap: () => _import(context, ref),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _SettingsCard(
                        icon: Icons.tune_rounded,
                        title: l.generalAndShortcuts,
                        children: [
                          _buildLanguageTile(
                            ref,
                            l,
                            localeCode,
                            contentPadding: EdgeInsets.zero,
                          ),
                          _buildThemeModeTile(
                            ref,
                            l,
                            themeMode,
                            contentPadding: EdgeInsets.zero,
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: _ShortcutBadge(
                                  label: l.shortcutSearch,
                                  keys: '${mod}F',
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _ShortcutBadge(
                                  label: l.shortcutNewEntry,
                                  keys: '${mod}N',
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: _ShortcutBadge(
                                  label: l.shortcutLock,
                                  keys: '${mod}L',
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _ShortcutBadge(
                                  label: l.shortcutCancelEdit,
                                  keys: 'Esc',
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: _SettingsCard(
                        icon: Icons.warning_amber_rounded,
                        title: l.dangerZone,
                        accentColor: colors.error,
                        borderColor: colors.error.withValues(alpha: 0.35),
                        children: [
                          Text(
                            l.resetLocalVault,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            l.resetLocalVaultSubtitle,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                              height: 1.5,
                            ),
                          ),
                          const SizedBox(height: 18),
                          Align(
                            alignment: Alignment.centerRight,
                            child: FilledButton.tonalIcon(
                              style: FilledButton.styleFrom(
                                backgroundColor:
                                    theme.colorScheme.errorContainer,
                                foregroundColor:
                                    theme.colorScheme.onErrorContainer,
                              ),
                              onPressed: () => _reset(context, ref),
                              icon: const Icon(Icons.delete_forever),
                              label: Text(l.resetLocalVault),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _SettingsCard(
                  icon: Icons.system_update_rounded,
                  title: l.aboutAndUpdates,
                  children: const [
                    UpdateSettingsTiles(contentPadding: EdgeInsets.zero),
                  ],
                ),
                if (vault.error != null) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.errorContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      localizeVaultError(l, vault.error!),
                      style: TextStyle(
                        color: theme.colorScheme.onErrorContainer,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _export(BuildContext context, WidgetRef ref) async {
    final l = AppLocalizations.of(context)!;
    final raw = await ref.read(vaultProvider).exportVault();
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/secure-vault-export.json');
    await file.writeAsString(raw);
    await SharePlus.instance.share(
      ShareParams(files: [XFile(file.path)], text: l.exportShareText),
    );
  }

  Future<void> _import(BuildContext context, WidgetRef ref) async {
    final l = AppLocalizations.of(context)!;
    final jsonController = TextEditingController();
    final passwordController = TextEditingController();
    final result = await showDialog<({String json, String password})>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(l.importBackup),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: jsonController,
                minLines: 6,
                maxLines: 12,
                decoration: InputDecoration(hintText: l.importBackupHint),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: passwordController,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: l.importPasswordLabel,
                  hintText: l.importPasswordHint,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              final clipboard = await Clipboard.getData(Clipboard.kTextPlain);
              jsonController.text = clipboard?.text ?? jsonController.text;
            },
            child: Text(l.paste),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(
              context,
              (json: jsonController.text, password: passwordController.text),
            ),
            child: Text(l.import),
          ),
        ],
      ),
    );
    if (result == null ||
        result.json.trim().isEmpty ||
        result.password.isEmpty) {
      return;
    }
    if (!context.mounted) return;

    await _executeImport(
      context,
      ref,
      jsonContent: result.json,
      password: result.password,
    );
  }

  /// 显示导入模式选择对话框（覆盖 / 合并），然后执行对应的导入逻辑
  static Future<void> _executeImport(
    BuildContext context,
    WidgetRef ref, {
    required String jsonContent,
    required String password,
  }) async {
    final l = AppLocalizations.of(context)!;

    // 弹出导入模式选择对话框
    final mode = await showDialog<_ImportMode>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(l.importModeTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.swap_horiz),
              title: Text(l.importModeOverwrite),
              subtitle: Text(
                l.importModeOverwriteDesc,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              onTap: () => Navigator.pop(context, _ImportMode.overwrite),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.merge),
              title: Text(l.importModeMerge),
              subtitle: Text(
                l.importModeMergeDesc,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              onTap: () => Navigator.pop(context, _ImportMode.merge),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l.cancel),
          ),
        ],
      ),
    );
    if (mode == null || !context.mounted) return;

    // 显示导入处理中 loading
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    try {
      if (mode == _ImportMode.overwrite) {
        await ref.read(vaultProvider).importVault(jsonContent, password);
        if (!context.mounted) return;
        Navigator.pop(context); // 关闭 loading
      } else {
        final result = await ref
            .read(vaultProvider)
            .mergeImportVault(jsonContent, password);
        if (!context.mounted) return;
        Navigator.pop(context); // 关闭 loading
        if (result != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content:
                  Text(l.importMergeResult(result.added, result.skipped)),
            ),
          );
        }
      }
      // 检查 controller 是否有错误（_guard 内部捕获异常不抛出）
      final vault = ref.read(vaultProvider);
      if (vault.error != null && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(localizeVaultError(l, vault.error!))),
        );
      }
    } catch (e) {
      if (!context.mounted) return;
      Navigator.pop(context); // 关闭 loading
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }

  Future<void> _reset(BuildContext context, WidgetRef ref) async {
    final l = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(l.resetLocalVaultQuestion),
        content: Text(l.resetLocalVaultConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.reset),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref
          .read(vaultProvider)
          .resetVault(localizedReason: l.biometricResetReason);
    }
  }

  /// 导出密码库到 WebDAV
  Future<void> _webdavExport(BuildContext context, WidgetRef ref) async {
    final l = AppLocalizations.of(context)!;
    final config = await ref.read(vaultProvider).loadWebDavConfig();
    if (config == null || !config.isValid) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l.webdavNotConfigured)),
      );
      return;
    }

    // 显示上传中 loading
    if (!context.mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final raw = await ref.read(vaultProvider).exportVault();
      final service = WebDavService(createPlatformSecretStorage());
      final fileName = await service.uploadBackup(config, raw);
      if (!context.mounted) return;
      Navigator.pop(context); // 关闭 loading
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l.webdavExportSuccess(fileName))),
      );
    } catch (e) {
      if (!context.mounted) return;
      Navigator.pop(context); // 关闭 loading
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l.webdavExportFailed(e.toString()))),
      );
    }
  }

  /// 从 WebDAV 选择并导入备份文件
  Future<void> _webdavImport(BuildContext context, WidgetRef ref) async {
    final l = AppLocalizations.of(context)!;
    final config = await ref.read(vaultProvider).loadWebDavConfig();
    if (config == null || !config.isValid) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l.webdavNotConfigured)),
      );
      return;
    }

    if (!context.mounted) return;

    final service = WebDavService(createPlatformSecretStorage());

    // 弹出 WebDAV 备份文件选择对话框
    final selectedPath = await showDialog<String>(
      context: context,
      builder: (_) => _WebDavBackupPicker(service: service, config: config),
    );
    if (selectedPath == null || !context.mounted) return;

    // 下载并弹出主密码输入对话框
    try {
      // 显示下载中 loading
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => const Center(child: CircularProgressIndicator()),
      );

      final jsonContent = await service.downloadBackup(config, selectedPath);
      if (!context.mounted) return;
      Navigator.pop(context); // 关闭 loading

      final passwordController = TextEditingController();
      final password = await showDialog<String>(
        context: context,
        builder: (_) => AlertDialog(
          title: Text(l.importBackup),
          content: TextField(
            controller: passwordController,
            obscureText: true,
            decoration: InputDecoration(
              labelText: l.importPasswordLabel,
              hintText: l.importPasswordHint,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(l.cancel),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(context, passwordController.text),
              child: Text(l.import),
            ),
          ],
        ),
      );
      if (password == null || password.isEmpty || !context.mounted) return;

      await _executeImport(
        context,
        ref,
        jsonContent: jsonContent,
        password: password,
      );
    } catch (e) {
      if (!context.mounted) return;
      // 确保 loading 对话框被关闭（若下载阶段出错）
      if (Navigator.canPop(context)) Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l.webdavImportFailed(e.toString()))),
      );
    }
  }
}

class _ChangePasswordDialog extends ConsumerStatefulWidget {
  const _ChangePasswordDialog();

  @override
  ConsumerState<_ChangePasswordDialog> createState() =>
      _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends ConsumerState<_ChangePasswordDialog> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();

  bool get _passwordsMatch => _next.text == _confirm.text;
  bool get _showMismatch => _confirm.text.isNotEmpty && !_passwordsMatch;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final vault = ref.watch(vaultProvider);
    final canSubmit =
        !vault.loading &&
        _current.text.isNotEmpty &&
        _next.text.isNotEmpty &&
        _confirm.text.isNotEmpty &&
        _passwordsMatch;

    return AlertDialog(
      title: Text(l.changeMasterPassword),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _current,
              obscureText: true,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: l.currentPassword),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _next,
              obscureText: true,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: l.newPassword),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _confirm,
              obscureText: true,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: l.confirmPassword),
            ),
            if (_showMismatch)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  l.passwordsDoNotMatch,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (vault.error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  localizeVaultError(l, vault.error!),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: Navigator.of(context).pop, child: Text(l.cancel)),
        FilledButton(
          onPressed: !canSubmit
              ? null
              : () async {
                  await ref
                      .read(vaultProvider)
                      .changeMasterPassword(_current.text, _next.text);
                  if (!context.mounted) return;
                  if (ref.read(vaultProvider).error == null) {
                    Navigator.pop(context);
                  }
                },
          child: vault.loading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(l.change),
        ),
      ],
    );
  }
}

/// WebDAV 配置对话框：服务器地址、用户名、密码、远程路径
/// Config is encrypted with DEK and stored in the vault database
class _WebDavConfigDialog extends StatefulWidget {
  const _WebDavConfigDialog({required this.ref});

  final WidgetRef ref;

  @override
  State<_WebDavConfigDialog> createState() => _WebDavConfigDialogState();
}

class _WebDavConfigDialogState extends State<_WebDavConfigDialog> {
  final _urlController = TextEditingController();
  final _userController = TextEditingController();
  final _passController = TextEditingController();
  final _pathController = TextEditingController(text: '/NeoPass/');
  bool _loading = false;
  String? _status;

  @override
  void initState() {
    super.initState();
    _loadExisting();
  }

  Future<void> _loadExisting() async {
    final config = await widget.ref.read(vaultProvider).loadWebDavConfig();
    if (config != null && mounted) {
      setState(() {
        _urlController.text = config.serverUrl;
        _userController.text = config.username;
        _passController.text = config.password;
        _pathController.text = config.remotePath;
      });
    }
  }

  @override
  void dispose() {
    _urlController.dispose();
    _userController.dispose();
    _passController.dispose();
    _pathController.dispose();
    super.dispose();
  }

  WebDavConfig get _config => WebDavConfig(
        serverUrl: _urlController.text.trim(),
        username: _userController.text.trim(),
        password: _passController.text,
        remotePath: _pathController.text.trim().isEmpty
            ? '/NeoPass/'
            : _pathController.text.trim(),
      );

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l.webdavSettings),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _urlController,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                labelText: l.webdavServerUrl,
                hintText: l.webdavServerUrlHint,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _userController,
              decoration: InputDecoration(labelText: l.webdavUsername),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _passController,
              obscureText: true,
              decoration: InputDecoration(labelText: l.webdavPassword),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _pathController,
              decoration: InputDecoration(labelText: l.webdavRemotePath),
            ),
            if (_status != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  _status!,
                  style: TextStyle(
                    color: _status == l.webdavConnectionSuccess
                        ? AppTheme.colorsOf(context).success
                        : Theme.of(context).colorScheme.error,
                  ),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _loading
              ? null
              : () async {
                  await widget.ref.read(vaultProvider).clearWebDavConfig();
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(l.webdavConfigCleared)),
                  );
                  Navigator.pop(context);
                },
          child: Text(l.webdavClearConfig),
        ),
        TextButton(
          onPressed: _loading
              ? null
              : () async {
                  setState(() {
                    _loading = true;
                    _status = null;
                  });
                  try {
                    final service = WebDavService(createPlatformSecretStorage());
                    await service.testConnection(_config);
                    if (mounted) {
                      setState(() => _status = l.webdavConnectionSuccess);
                    }
                  } catch (e) {
                    if (mounted) {
                      setState(
                        () => _status =
                            l.webdavConnectionFailed(e.toString()),
                      );
                    }
                  } finally {
                    if (mounted) setState(() => _loading = false);
                  }
                },
          child: _loading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(l.webdavTestConnection),
        ),
        FilledButton(
          onPressed: _loading
              ? null
              : () async {
                  await widget.ref.read(vaultProvider).saveWebDavConfig(_config);
                  if (context.mounted) Navigator.pop(context);
                },
          child: Text(l.save),
        ),
      ],
    );
  }
}

/// WebDAV 备份文件选择对话框：列出远程备份目录中的文件供用户选择
class _WebDavBackupPicker extends StatefulWidget {
  const _WebDavBackupPicker({required this.service, required this.config});

  final WebDavService service;
  final WebDavConfig config;

  @override
  State<_WebDavBackupPicker> createState() => _WebDavBackupPickerState();
}

class _WebDavBackupPickerState extends State<_WebDavBackupPicker> {
  List<WebDavBackupFile>? _files;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadFiles();
  }

  Future<void> _loadFiles() async {
    try {
      final files = await widget.service.listBackups(widget.config);
      if (mounted) setState(() => _files = files);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;

    Widget body;
    if (_error != null) {
      body = Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          _error!,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      );
    } else if (_files == null) {
      body = Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(l.webdavLoadingBackups),
          ],
        ),
      );
    } else if (_files!.isEmpty) {
      body = Padding(
        padding: const EdgeInsets.all(24),
        child: Text(l.webdavNoBackups),
      );
    } else {
      body = SizedBox(
        width: 400,
        height: 300,
        child: ListView.builder(
          shrinkWrap: true,
          itemCount: _files!.length,
          itemBuilder: (context, index) {
            final file = _files![index];
            final dateStr = file.lastModified != null
                ? '${file.lastModified!.year}-'
                    '${file.lastModified!.month.toString().padLeft(2, '0')}-'
                    '${file.lastModified!.day.toString().padLeft(2, '0')} '
                    '${file.lastModified!.hour.toString().padLeft(2, '0')}:'
                    '${file.lastModified!.minute.toString().padLeft(2, '0')}'
                : '';
            return ListTile(
              leading: const Icon(Icons.description_outlined),
              title: Text(file.name),
              subtitle: Text('$dateStr  ${file.formattedSize}'),
              onTap: () => Navigator.pop(context, file.path),
            );
          },
        ),
      );
    }

    return AlertDialog(
      title: Text(l.webdavSelectBackup),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      content: body,
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
      ],
    );
  }
}

/// 导入模式枚举
enum _ImportMode { overwrite, merge }

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({
    required this.icon,
    required this.title,
    required this.children,
    this.accentColor,
    this.borderColor,
  });

  final IconData icon;
  final String title;
  final List<Widget> children;
  final Color? accentColor;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final colors = AppTheme.colorsOf(context);
    final resolvedAccent = accentColor ?? colors.primary;
    final resolvedBorder = borderColor ?? colors.borderStrong;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: resolvedBorder),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: resolvedAccent),
              const SizedBox(width: 8),
              Text(
                title,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: resolvedAccent,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }
}

class _ShortcutBadge extends StatelessWidget {
  const _ShortcutBadge({required this.label, required this.keys});

  final String label;
  final String keys;

  @override
  Widget build(BuildContext context) {
    final colors = AppTheme.colorsOf(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: colors.sidebar,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: colors.surfaceHigh,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              keys,
              style: TextStyle(
                fontSize: 11,
                color: colors.primary,
                fontFamily: 'monospace',
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
