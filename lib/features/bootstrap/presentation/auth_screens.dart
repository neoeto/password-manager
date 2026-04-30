import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/localize_helpers.dart';
import '../../../core/security/password_tools.dart';
import '../../../l10n/app_localizations.dart';
import '../../../main.dart';

class SetMasterPasswordScreen extends ConsumerStatefulWidget {
  const SetMasterPasswordScreen({super.key});

  @override
  ConsumerState<SetMasterPasswordScreen> createState() =>
      _SetMasterPasswordScreenState();
}

class _SetMasterPasswordScreenState
    extends ConsumerState<SetMasterPasswordScreen> {
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  var _visible = false;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final vault = ref.watch(vaultProvider);
    final strength = evaluatePassword(_password.text);
    final matches = _password.text == _confirm.text;
    return AuthScaffold(
      title: l.secureYourVault,
      subtitle: l.createMasterPasswordSubtitle,
      icon: Icons.shield,
      children: [
        TextField(
          controller: _password,
          obscureText: !_visible,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: l.masterPassword,
            suffixIcon: IconButton(
              icon: Icon(_visible ? Icons.visibility_off : Icons.visibility),
              onPressed: () => setState(() => _visible = !_visible),
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _confirm,
          obscureText: !_visible,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(labelText: l.confirmPassword),
        ),
        const SizedBox(height: 12),
        StrengthBar(strength: strength),
        if (!matches && _confirm.text.isNotEmpty) Text(l.passwordsDoNotMatch),
        if (vault.error != null) ErrorText(localizeVaultError(l, vault.error!)),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: vault.loading || !strength.isAcceptable || !matches
              ? null
              : () => ref.read(vaultProvider).createVault(_password.text),
          child: vault.loading
              ? const CircularProgressIndicator()
              : Text(l.createVault),
        ),
      ],
    );
  }
}

class UnlockScreen extends ConsumerStatefulWidget {
  const UnlockScreen({super.key});

  @override
  ConsumerState<UnlockScreen> createState() => _UnlockScreenState();
}

class _UnlockScreenState extends ConsumerState<UnlockScreen> {
  final _password = TextEditingController();
  var _visible = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _maybeAutoPromptBiometrics();
    });
  }

  /// 解锁页进入时，若生物识别已开启且平台支持则自动弹出认证
  void _maybeAutoPromptBiometrics() {
    if (!mounted) return;
    final vault = ref.read(vaultProvider);
    if (!vault.biometricAvailable) return;
    if (!vault.biometricsEnabled || vault.loading || vault.unlocked) return;
    if (!vault.takeBiometricAutoPromptEligibility()) return;
    final l = AppLocalizations.of(context)!;
    ref
        .read(vaultProvider)
        .unlockWithBiometrics(localizedReason: l.biometricUnlockReason);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final vault = ref.watch(vaultProvider);
    return AuthScaffold(
      title: l.unlockVault,
      subtitle: l.unlockVaultSubtitle,
      icon: Icons.lock,
      children: [
        TextField(
          controller: _password,
          obscureText: !_visible,
          onSubmitted: (_) => ref.read(vaultProvider).unlock(_password.text),
          decoration: InputDecoration(
            labelText: l.masterPassword,
            suffixIcon: IconButton(
              icon: Icon(_visible ? Icons.visibility_off : Icons.visibility),
              onPressed: () => setState(() => _visible = !_visible),
            ),
          ),
        ),
        if (vault.error != null) ErrorText(localizeVaultError(l, vault.error!)),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: vault.loading
              ? null
              : () => ref.read(vaultProvider).unlock(_password.text),
          child: vault.loading
              ? const CircularProgressIndicator()
              : Text(l.unlock),
        ),
        if (vault.biometricAvailable)
          TextButton.icon(
            onPressed: () => ref
                .read(vaultProvider)
                .unlockWithBiometrics(localizedReason: l.biometricUnlockReason),
            icon: const Icon(Icons.fingerprint),
            label: Text(l.useBiometricUnlock),
          ),
        TextButton(
          onPressed: () => showDialog<void>(
            context: context,
            builder: (_) => AlertDialog(
              title: Text(l.forgotMasterPassword),
              content: Text(l.forgotPasswordBody),
              actions: [
                TextButton(
                  onPressed: Navigator.of(context).pop,
                  child: Text(l.cancel),
                ),
                FilledButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    ref
                        .read(vaultProvider)
                        .resetVault(localizedReason: l.biometricResetReason);
                  },
                  child: Text(l.resetVault),
                ),
              ],
            ),
          ),
          child: Text(l.forgotPassword),
        ),
      ],
    );
  }
}

class AuthScaffold extends StatelessWidget {
  const AuthScaffold({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.children,
    super.key,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      icon,
                      size: 64,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      title,
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(subtitle, textAlign: TextAlign.center),
                    const SizedBox(height: 24),
                    ...children,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class StrengthBar extends StatelessWidget {
  const StrengthBar({required this.strength, super.key});

  final PasswordStrengthResult strength;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final localizedLabel = switch (strength.score) {
      <= 1 => l.strengthWeak,
      2 => l.strengthFair,
      3 || 4 => l.strengthStrong,
      _ => l.strengthExcellent,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LinearProgressIndicator(value: strength.score / 5),
        const SizedBox(height: 6),
        Text(l.strengthLabel(localizedLabel)),
        if (strength.score < 5 && strength.issues.any((i) => i.contains('12')))
          Text(l.hintMinLength),
        if (strength.score < 5 &&
            strength.issues.any((i) => i.contains('uppercase')))
          Text(l.hintCharacterVariety),
      ],
    );
  }
}

class ErrorText extends StatelessWidget {
  const ErrorText(this.message, {super.key});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Text(
        message,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    );
  }
}
