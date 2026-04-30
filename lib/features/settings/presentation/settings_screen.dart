import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/i18n/locale_provider.dart';
import '../../../core/i18n/localize_helpers.dart';
import '../../../l10n/app_localizations.dart';
import '../../../main.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final vault = ref.watch(vaultProvider);
    final currentLocale = ref.watch(localeProvider);
    final localeCode = currentLocale?.languageCode ?? 'system';
    return Scaffold(
      appBar: AppBar(title: Text(l.settings)),
      body: ListView(
        children: [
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
          ListTile(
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
          ),
          ListTile(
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
          ),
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
    if (result != null &&
        result.json.trim().isNotEmpty &&
        result.password.isNotEmpty) {
      await ref
          .read(vaultProvider)
          .importVault(result.json, result.password);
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
