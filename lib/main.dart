import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import 'core/theme/app_theme.dart';
import 'features/bootstrap/application/vault_controller.dart';
import 'features/bootstrap/presentation/auth_screens.dart';
import 'features/entries/data/vault_repository.dart';
import 'features/entries/presentation/entry_screens.dart';
import 'features/generator/presentation/generator_screen.dart';
import 'features/settings/presentation/settings_screen.dart';

final vaultProvider = ChangeNotifierProvider<VaultController>((ref) {
  final controller = VaultController(VaultRepository());
  controller.initialize();
  return controller;
});

void main() {
  runApp(const ProviderScope(child: SecureVaultApp()));
}

class SecureVaultApp extends ConsumerWidget {
  const SecureVaultApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vault = ref.watch(vaultProvider);
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Secure Vault',
      theme: AppTheme.dark(),
      home: switch ((vault.initialized, vault.hasVault, vault.unlocked)) {
        (false, _, _) => const LoadingScreen(),
        (true, false, _) => const SetMasterPasswordScreen(),
        (true, true, false) => const UnlockScreen(),
        _ => const VaultShell(),
      },
    );
  }
}

class LoadingScreen extends StatelessWidget {
  const LoadingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}

class VaultShell extends StatefulWidget {
  const VaultShell({super.key});

  @override
  State<VaultShell> createState() => _VaultShellState();
}

class _VaultShellState extends State<VaultShell> {
  var _index = 0;

  @override
  Widget build(BuildContext context) {
    final pages = [
      const EntryListScreen(),
      const PasswordGeneratorScreen(),
      const SettingsScreen(),
    ];
    return Scaffold(
      body: pages[_index],
      floatingActionButton: _index == 0
          ? FloatingActionButton.extended(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const EntryFormScreen(),
                ),
              ),
              icon: const Icon(Icons.add),
              label: const Text('Add'),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (value) => setState(() => _index = value),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.lock), label: 'Vault'),
          NavigationDestination(icon: Icon(Icons.password), label: 'Generator'),
          NavigationDestination(icon: Icon(Icons.settings), label: 'Settings'),
        ],
      ),
    );
  }
}
