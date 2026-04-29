import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/security/password_tools.dart';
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
    final vault = ref.watch(vaultProvider);
    final strength = evaluatePassword(_password.text);
    final matches = _password.text == _confirm.text;
    return AuthScaffold(
      title: 'Secure your vault',
      subtitle: 'Create a master password. It protects your encryption key.',
      icon: Icons.shield,
      children: [
        TextField(
          controller: _password,
          obscureText: !_visible,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: 'Master password',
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
          decoration: const InputDecoration(labelText: 'Confirm password'),
        ),
        const SizedBox(height: 12),
        StrengthBar(strength: strength),
        if (!matches && _confirm.text.isNotEmpty)
          const Text('Passwords do not match.'),
        if (vault.error != null) ErrorText(vault.error!),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: vault.loading || !strength.isAcceptable || !matches
              ? null
              : () => ref.read(vaultProvider).createVault(_password.text),
          child: vault.loading
              ? const CircularProgressIndicator()
              : const Text('Create vault'),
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
  Widget build(BuildContext context) {
    final vault = ref.watch(vaultProvider);
    return AuthScaffold(
      title: 'Unlock vault',
      subtitle: 'Enter your master password or use biometrics if enabled.',
      icon: Icons.lock,
      children: [
        TextField(
          controller: _password,
          obscureText: !_visible,
          onSubmitted: (_) => ref.read(vaultProvider).unlock(_password.text),
          decoration: InputDecoration(
            labelText: 'Master password',
            suffixIcon: IconButton(
              icon: Icon(_visible ? Icons.visibility_off : Icons.visibility),
              onPressed: () => setState(() => _visible = !_visible),
            ),
          ),
        ),
        if (vault.error != null) ErrorText(vault.error!),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: vault.loading
              ? null
              : () => ref.read(vaultProvider).unlock(_password.text),
          child: vault.loading
              ? const CircularProgressIndicator()
              : const Text('Unlock'),
        ),
        TextButton.icon(
          onPressed: () => ref.read(vaultProvider).unlockWithBiometrics(),
          icon: const Icon(Icons.fingerprint),
          label: const Text('Use biometric unlock'),
        ),
        TextButton(
          onPressed: () => showDialog<void>(
            context: context,
            builder: (_) => AlertDialog(
              title: const Text('Forgot master password?'),
              content: const Text(
                'Secure Vault cannot recover a forgotten master password. '
                'You can reset this local vault, which erases all saved entries.',
              ),
              actions: [
                TextButton(
                  onPressed: Navigator.of(context).pop,
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    ref.read(vaultProvider).resetVault();
                  },
                  child: const Text('Reset vault'),
                ),
              ],
            ),
          ),
          child: const Text('Forgot password?'),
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LinearProgressIndicator(value: strength.score / 5),
        const SizedBox(height: 6),
        Text('Strength: ${strength.label}'),
        for (final issue in strength.issues) Text(issue),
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
