import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/security/password_tools.dart';
import '../../../l10n/app_localizations.dart';
import '../../../main.dart';

class PasswordGeneratorScreen extends ConsumerWidget {
  const PasswordGeneratorScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final vault = ref.watch(vaultProvider);
    final options = vault.generatorOptions;
    final strength = evaluatePassword(vault.generatedPassword);
    final localizedLabel = switch (strength.score) {
      <= 1 => l.strengthWeak,
      2 => l.strengthFair,
      3 || 4 => l.strengthStrong,
      _ => l.strengthExcellent,
    };
    return Scaffold(
      appBar: AppBar(title: Text(l.generator)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: SelectableText(
                vault.generatedPassword,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
          ),
          LinearProgressIndicator(value: strength.score / 5),
          Text(l.strengthLabel(localizedLabel)),
          const SizedBox(height: 16),
          ListTile(title: Text(l.generatorLength(options.length.round()))),
          Slider(
            min: 8,
            max: 64,
            divisions: 56,
            value: options.length.toDouble(),
            onChanged: (value) => ref
                .read(vaultProvider)
                .updateGeneratorOptions(
                  options.copyWith(length: value.round()),
                ),
          ),
          _OptionSwitch(
            label: l.uppercase,
            value: options.uppercase,
            onChanged: (value) => ref
                .read(vaultProvider)
                .updateGeneratorOptions(options.copyWith(uppercase: value)),
          ),
          _OptionSwitch(
            label: l.lowercase,
            value: options.lowercase,
            onChanged: (value) => ref
                .read(vaultProvider)
                .updateGeneratorOptions(options.copyWith(lowercase: value)),
          ),
          _OptionSwitch(
            label: l.numbers,
            value: options.numbers,
            onChanged: (value) => ref
                .read(vaultProvider)
                .updateGeneratorOptions(options.copyWith(numbers: value)),
          ),
          _OptionSwitch(
            label: l.symbols,
            value: options.symbols,
            onChanged: (value) => ref
                .read(vaultProvider)
                .updateGeneratorOptions(options.copyWith(symbols: value)),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => ref.read(vaultProvider).regeneratePassword(),
            icon: const Icon(Icons.refresh),
            label: Text(l.regenerate),
          ),
          FilledButton.tonalIcon(
            onPressed: () =>
                Clipboard.setData(ClipboardData(text: vault.generatedPassword)),
            icon: const Icon(Icons.copy),
            label: Text(l.copyPassword),
          ),
        ],
      ),
    );
  }
}

class _OptionSwitch extends StatelessWidget {
  const _OptionSwitch({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      value: value,
      onChanged: onChanged,
      title: Text(label),
    );
  }
}

