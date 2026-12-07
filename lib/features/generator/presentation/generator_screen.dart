import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/localize_helpers.dart';
import '../../../core/layout/responsive.dart';
import '../../../core/security/password_tools.dart';
import '../../../core/security/secure_clipboard_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../../main.dart';
import '../../bootstrap/application/vault_controller.dart';
import '../../entries/presentation/entry_screens.dart';

class PasswordGeneratorScreen extends ConsumerWidget {
  const PasswordGeneratorScreen({this.embedded = false, super.key});

  final bool embedded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final vault = ref.watch(vaultProvider);
    final options = vault.generatorOptions;
    final strength = evaluatePassword(vault.generatedPassword);
    final isDesktop = Responsive.isDesktop(context);

    if (isDesktop) {
      return _buildDesktop(context, ref, l, vault, options, strength);
    }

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
          const SizedBox(height: 6),
          Text(l.strengthLabel(localizeStrengthLabel(l, strength.score))),
          const SizedBox(height: 16),
          ListTile(title: Text(l.generatorLength(options.length.round()))),
          Slider(
            min: 8,
            max: 64,
            divisions: 56,
            value: options.length.toDouble(),
            onChanged: (value) {
              ref
                  .read(vaultProvider)
                  .updateGeneratorOptions(
                    options.copyWith(length: value.round()),
                  );
              ref.read(vaultProvider).regeneratePassword();
            },
          ),
          _OptionSwitch(
            label: l.uppercase,
            value: options.uppercase,
            onChanged: (value) => _toggleOption(
              context,
              ref,
              options,
              options.copyWith(uppercase: value),
            ),
          ),
          _OptionSwitch(
            label: l.lowercase,
            value: options.lowercase,
            onChanged: (value) => _toggleOption(
              context,
              ref,
              options,
              options.copyWith(lowercase: value),
            ),
          ),
          _OptionSwitch(
            label: l.numbers,
            value: options.numbers,
            onChanged: (value) => _toggleOption(
              context,
              ref,
              options,
              options.copyWith(numbers: value),
            ),
          ),
          _OptionSwitch(
            label: l.symbols,
            value: options.symbols,
            onChanged: (value) => _toggleOption(
              context,
              ref,
              options,
              options.copyWith(symbols: value),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => ref.read(vaultProvider).regeneratePassword(),
            icon: const Icon(Icons.refresh),
            label: Text(l.regenerate),
          ),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            onPressed: () async {
              final outcome = await ref
                  .read(secureClipboardProvider)
                  .copySensitive(vault.generatedPassword);
              if (!context.mounted) return;
              showTopToast(
                context,
                formatSensitiveCopiedMessage(l, l.passwordCopied, outcome),
              );
            },
            icon: const Icon(Icons.copy),
            label: Text(l.copyPassword),
          ),
        ],
      ),
    );
  }

  Widget _buildDesktop(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l,
    VaultController vault,
    PasswordGeneratorOptions options,
    PasswordStrengthResult strength,
  ) {
    final theme = Theme.of(context);
    final colors = AppTheme.colorsOf(context);
    const presets = [12, 16, 24, 32];

    return Scaffold(
      appBar: embedded ? null : AppBar(title: Text(l.generator)),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (embedded) ...[
                  Text(
                    l.generator,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: colors.borderStrong),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 22,
                        ),
                        decoration: BoxDecoration(
                          color: colors.sidebar,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: colors.border),
                        ),
                        child: ColoredPasswordText(
                          vault.generatedPassword,
                          fontSize: 22,
                          textAlign: TextAlign.center,
                        ),
                      ),
                      const SizedBox(height: 16),
                      SegmentedStrengthBar(
                        score: strength.score,
                        barHeight: 7,
                      ),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: colors.primary,
                                foregroundColor: colors.onPrimary,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                              ),
                              onPressed: () async {
                                final outcome = await ref
                                    .read(secureClipboardProvider)
                                    .copySensitive(vault.generatedPassword);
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
                              icon: const Icon(Icons.copy_rounded, size: 18),
                              label: Text(l.copyPassword),
                            ),
                          ),
                          const SizedBox(width: 12),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: colors.onBackground,
                              backgroundColor: colors.surfaceHigh,
                              side: BorderSide(
                                color: colors.borderStrong,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 14,
                              ),
                            ),
                            onPressed: () =>
                                ref.read(vaultProvider).regeneratePassword(),
                            icon: Icon(
                              Icons.refresh,
                              size: 18,
                              color: colors.primary,
                            ),
                            label: Text(l.regenerate),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: colors.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: colors.borderStrong),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment:
                                  MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  l.generatorLength(options.length),
                                  style: theme.textTheme.titleMedium
                                      ?.copyWith(fontWeight: FontWeight.w600),
                                ),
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
                                    '${options.length}',
                                    style: TextStyle(
                                      color: colors.primary,
                                      fontWeight: FontWeight.w700,
                                      fontFamily: 'monospace',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Slider(
                              min: 8,
                              max: 64,
                              divisions: 56,
                              value: options.length.toDouble(),
                              onChanged: (value) {
                                ref
                                    .read(vaultProvider)
                                    .updateGeneratorOptions(
                                      options.copyWith(length: value.round()),
                                    );
                                ref.read(vaultProvider).regeneratePassword();
                              },
                            ),
                            const SizedBox(height: 8),
                            Text(
                              l.lengthPresets,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.muted,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                for (var i = 0; i < presets.length; i++) ...[
                                  if (i > 0) const SizedBox(width: 8),
                                  Expanded(
                                    child: _PresetChip(
                                      label: '${presets[i]}',
                                      selected: options.length == presets[i],
                                      onTap: () {
                                        ref
                                            .read(vaultProvider)
                                            .updateGeneratorOptions(
                                              options.copyWith(
                                                length: presets[i],
                                              ),
                                            );
                                        ref
                                            .read(vaultProvider)
                                            .regeneratePassword();
                                      },
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: colors.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: colors.borderStrong),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l.characterOptions,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                Expanded(
                                  child: _CharOptionCard(
                                    label: l.uppercase,
                                    sample: 'A-Z',
                                    selected: options.uppercase,
                                    onTap: () => _toggleOption(
                                      context,
                                      ref,
                                      options,
                                      options.copyWith(
                                        uppercase: !options.uppercase,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _CharOptionCard(
                                    label: l.lowercase,
                                    sample: 'a-z',
                                    selected: options.lowercase,
                                    onTap: () => _toggleOption(
                                      context,
                                      ref,
                                      options,
                                      options.copyWith(
                                        lowercase: !options.lowercase,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: _CharOptionCard(
                                    label: l.numbers,
                                    sample: '0-9',
                                    selected: options.numbers,
                                    onTap: () => _toggleOption(
                                      context,
                                      ref,
                                      options,
                                      options.copyWith(
                                        numbers: !options.numbers,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _CharOptionCard(
                                    label: l.symbols,
                                    sample: '!@#\$',
                                    selected: options.symbols,
                                    onTap: () => _toggleOption(
                                      context,
                                      ref,
                                      options,
                                      options.copyWith(
                                        symbols: !options.symbols,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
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

  void _toggleOption(
    BuildContext context,
    WidgetRef ref,
    PasswordGeneratorOptions current,
    PasswordGeneratorOptions next,
  ) {
    final l = AppLocalizations.of(context)!;
    final hasAny =
        next.uppercase || next.lowercase || next.numbers || next.symbols;
    if (!hasAny) {
      showTopToast(context, l.atLeastOneCharClass);
      return;
    }
    ref.read(vaultProvider).updateGeneratorOptions(next);
    ref.read(vaultProvider).regeneratePassword();
  }
}

class _PresetChip extends StatelessWidget {
  const _PresetChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppTheme.colorsOf(context);
    return Material(
      color: selected
          ? colors.primary.withValues(alpha: 0.16)
          : colors.surfaceHigh,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: selected ? colors.primary : colors.borderStrong,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                color: selected ? colors.primary : colors.onBackground,
                fontWeight: FontWeight.w600,
                fontFamily: 'monospace',
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CharOptionCard extends StatelessWidget {
  const _CharOptionCard({
    required this.label,
    required this.sample,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String sample;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppTheme.colorsOf(context);
    return Material(
      color: selected ? colors.surfaceHigh : colors.sidebar,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: selected
              ? colors.primary.withValues(alpha: 0.6)
              : colors.border,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: selected
                            ? colors.onBackground
                            : colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      sample,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colors.muted,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked,
                size: 18,
                color: selected ? colors.primary : colors.muted,
              ),
            ],
          ),
        ),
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

