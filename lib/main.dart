import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite_sqlcipher/sqflite.dart' as sqlcipher;
import 'package:sqlcipher_library_windows/sqlcipher_library_windows.dart';
import 'package:sqlite3/open.dart' as sqlite3_open;

import 'core/i18n/locale_provider.dart';
import 'core/theme/app_theme.dart';
import 'features/bootstrap/application/vault_controller.dart';
import 'features/bootstrap/presentation/auth_screens.dart';
import 'features/entries/data/vault_repository.dart';
import 'features/entries/presentation/entry_screens.dart';
import 'features/generator/presentation/generator_screen.dart';
import 'features/settings/presentation/settings_screen.dart';
import 'l10n/app_localizations.dart';

/// 全局保险库状态 Provider
final vaultProvider = ChangeNotifierProvider<VaultController>((ref) {
  final controller = VaultController(VaultRepository());
  controller.initialize();
  return controller;
});

/// Initialize the database factory for the current platform.
///
/// On Windows, `sqflite_sqlcipher` does not work because it relies on platform
/// channels. We switch to `sqflite_common_ffi` with a SQLCipher DLL loaded
/// via `dart:ffi`. On other platforms (iOS, Android, macOS), we use
/// sqflite_sqlcipher's MethodChannel-based factory for native SQLCipher.
Future<void> _initializeDatabaseFactory() async {
  if (Platform.isWindows) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    // Override the SQLite library with SQLCipher DLL (bundled via
    // sqlcipher_library_windows). This also copies OpenSSL dependency DLLs
    // to the executable directory on first launch.
    sqlite3_open.open.overrideFor(
      sqlite3_open.OperatingSystem.windows,
      openSQLCipherOnWindows,
    );
  } else {
    // Use sqflite_sqlcipher's own MethodChannel-based factory for native
    // SQLCipher support on iOS, Android, and macOS.
    databaseFactory = sqlcipher.databaseFactory;
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await _initializeDatabaseFactory();
  runApp(const ProviderScope(child: SecureVaultApp()));
}

class SecureVaultApp extends ConsumerWidget {
  const SecureVaultApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vault = ref.watch(vaultProvider);
    final locale = ref.watch(localeProvider);
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      onGenerateTitle: (context) => AppLocalizations.of(context)!.appTitle,
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: AppTheme.dark(),
      // 全局手势监听：用户任何触摸或滚动操作都重置自动锁定计时器
      builder: (context, child) {
        final content = child ?? const SizedBox.shrink();
        if (!vault.unlocked) return content;
        return Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) => ref.read(vaultProvider).registerActivity(),
          onPointerSignal: (_) => ref.read(vaultProvider).registerActivity(),
          child: content,
        );
      },
      // 根据保险库状态决定显示哪个页面：加载中 → 创建密码 → 解锁 → 主界面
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
    final l = AppLocalizations.of(context)!;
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
              label: Text(l.add),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (value) => setState(() => _index = value),
        destinations: [
          NavigationDestination(icon: const Icon(Icons.lock), label: l.vault),
          NavigationDestination(
            icon: const Icon(Icons.password),
            label: l.generator,
          ),
          NavigationDestination(
            icon: const Icon(Icons.settings),
            label: l.settings,
          ),
        ],
      ),
    );
  }
}
