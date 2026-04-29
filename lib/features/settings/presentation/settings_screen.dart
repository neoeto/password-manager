import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../main.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vault = ref.watch(vaultProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          SwitchListTile(
            value: vault.biometricsEnabled,
            onChanged: (enabled) => enabled
                ? ref.read(vaultProvider).enableBiometrics()
                : ref.read(vaultProvider).disableBiometrics(),
            title: const Text('Enable biometric unlock'),
            subtitle: const Text(
              'Stores a device-protected wrapped vault key.',
            ),
          ),
          ListTile(
            title: const Text('Auto-lock'),
            subtitle: const Text('Require unlock after inactivity.'),
            trailing: DropdownButton<int>(
              value: 300,
              items: const [
                DropdownMenuItem(value: 60, child: Text('1 min')),
                DropdownMenuItem(value: 300, child: Text('5 min')),
                DropdownMenuItem(value: 900, child: Text('15 min')),
                DropdownMenuItem(value: 0, child: Text('Never')),
              ],
              onChanged: (value) {
                if (value != null) {
                  ref.read(vaultProvider).setAutoLockSeconds(value);
                }
              },
            ),
          ),
          ListTile(
            leading: const Icon(Icons.key),
            title: const Text('Change master password'),
            onTap: () => showDialog<void>(
              context: context,
              builder: (_) => const _ChangePasswordDialog(),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.ios_share),
            title: const Text('Export encrypted backup'),
            onTap: () => _export(context, ref),
          ),
          ListTile(
            leading: const Icon(Icons.file_open),
            title: const Text('Import encrypted backup'),
            onTap: () => _import(context, ref),
          ),
          ListTile(
            leading: Icon(
              Icons.delete_forever,
              color: Theme.of(context).colorScheme.error,
            ),
            title: const Text('Reset local vault'),
            subtitle: const Text(
              'Erases local vault data. This is not recovery.',
            ),
            onTap: () => _reset(context, ref),
          ),
          if (vault.error != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                vault.error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _export(BuildContext context, WidgetRef ref) async {
    final raw = await ref.read(vaultProvider).exportVault();
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/secure-vault-export.json');
    await file.writeAsString(raw);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        text: 'Secure Vault encrypted backup',
      ),
    );
  }

  Future<void> _import(BuildContext context, WidgetRef ref) async {
    final controller = TextEditingController();
    final raw = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Import encrypted backup'),
        content: TextField(
          controller: controller,
          minLines: 6,
          maxLines: 12,
          decoration: const InputDecoration(
            hintText: 'Paste the encrypted Secure Vault backup JSON here.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              final clipboard = await Clipboard.getData(Clipboard.kTextPlain);
              controller.text = clipboard?.text ?? controller.text;
            },
            child: const Text('Paste'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Import'),
          ),
        ],
      ),
    );
    if (raw != null && raw.trim().isNotEmpty) {
      await ref.read(vaultProvider).importVault(raw);
    }
  }

  Future<void> _reset(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Reset local vault?'),
        content: const Text('All local vault data will be erased permanently.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (confirmed == true) await ref.read(vaultProvider).resetVault();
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

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Change master password'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _current,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Current password'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _next,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'New password'),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: Navigator.of(context).pop,
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () async {
            await ref
                .read(vaultProvider)
                .changeMasterPassword(_current.text, _next.text);
            if (context.mounted) Navigator.pop(context);
          },
          child: const Text('Change'),
        ),
      ],
    );
  }
}
