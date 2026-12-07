import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:password_manager/core/security/password_tools.dart';
import 'package:password_manager/core/sync/lan_sync_models.dart';
import 'package:password_manager/core/theme/app_theme.dart';
import 'package:password_manager/features/bootstrap/application/vault_controller.dart';
import 'package:password_manager/features/bootstrap/presentation/auth_screens.dart';
import 'package:password_manager/features/entries/data/vault_repository.dart';
import 'package:password_manager/features/entries/domain/vault_entry.dart';
import 'package:password_manager/features/generator/presentation/generator_screen.dart';
import 'package:password_manager/features/settings/presentation/settings_screen.dart';
import 'package:password_manager/features/sync/application/lan_sync_controller.dart';
import 'package:password_manager/features/sync/presentation/lan_sync_screen.dart';
import 'package:password_manager/l10n/app_localizations.dart';
import 'package:password_manager/main.dart';

void main() {
  testWidgets(
    'desktop VaultShell renders 3-column layout, filters, inline editor, and Ctrl+L lock',
    (tester) async {
      await _setViewport(tester, const Size(1280, 800));
      final controller = _FakeVaultController(entries: _sampleEntries());

      await tester.pumpWidget(_wrapApp(controller, const VaultShell()));
      await tester.pumpAndSettle();

      // Sidebar visible & mobile NavigationBar hidden on desktop
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.text('All passwords'), findsAtLeastNWidgets(1));
      expect(find.text('Favorites'), findsOneWidget);
      expect(find.text('Weak passwords'), findsOneWidget);
      expect(find.text('LAN sync'), findsOneWidget);
      expect(find.text('Lock now'), findsOneWidget);

      // First entry selected by default in detail pane
      expect(find.text('alice@github.com'), findsAtLeastNWidgets(1));

      // Clicking second entry updates detail pane
      await tester.tap(find.text('Test Admin'));
      await tester.pumpAndSettle();
      expect(find.text('Weak password · Consider updating'), findsOneWidget);
      expect(find.text('admin@internal.local'), findsAtLeastNWidgets(1));

      // Filtering by Favorites shows only GitHub
      await tester.tap(find.text('Favorites'));
      await tester.pumpAndSettle();
      expect(find.text('alice@github.com'), findsAtLeastNWidgets(1));
      expect(find.text('admin@internal.local'), findsNothing);

      // Filtering by Weak passwords shows only Test Admin
      await tester.tap(find.text('Weak passwords'));
      await tester.pumpAndSettle();
      expect(find.text('admin@internal.local'), findsAtLeastNWidgets(1));
      expect(find.text('alice@github.com'), findsNothing);

      // Filtering by Category shows entries in Finance
      await tester.tap(find.text('Finance'));
      await tester.pumpAndSettle();
      expect(find.text('corp_fin'), findsAtLeastNWidgets(1));

      // Clicking New password opens inline editor inside Column 3
      await tester.tap(find.text('New password'));
      await tester.pumpAndSettle();
      expect(find.text('Add password'), findsOneWidget);
      expect(find.text('Save encrypted entry'), findsOneWidget);

      // Ctrl+L locks the vault
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(controller.lockCalls, 1);
    },
  );

  testWidgets('compact viewport preserves mobile NavigationBar and FAB', (
    tester,
  ) async {
    await _setViewport(tester, const Size(480, 800));
    final controller = _FakeVaultController(entries: _sampleEntries());

    await tester.pumpWidget(_wrapApp(controller, const VaultShell()));
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsOneWidget);
    expect(find.text('All passwords'), findsNothing);
  });

  testWidgets('desktop UnlockScreen, Generator, Settings, and LAN Sync render cleanly', (
    tester,
  ) async {
    await _setViewport(tester, const Size(1280, 800));
    final controller = _FakeVaultController(entries: _sampleEntries());

    // 1. UnlockScreen split layout
    await tester.pumpWidget(_wrapApp(controller, const UnlockScreen()));
    await tester.pumpAndSettle();
    expect(find.text('SQLCipher full-database encryption'), findsOneWidget);
    expect(
      find.widgetWithText(TextButton, 'Use biometric unlock'),
      findsOneWidget,
    );

    // 2. PasswordGeneratorScreen desktop layout
    await tester.pumpWidget(
      _wrapApp(controller, const PasswordGeneratorScreen(embedded: true)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Quick presets'), findsOneWidget);
    expect(find.text('Character options'), findsOneWidget);

    await tester.tap(find.text('24'));
    await tester.pump();
    expect(controller.generatorOptions.length, 24);

    // 3. SettingsScreen desktop 2x2 grouped cards
    await tester.pumpWidget(
      _wrapApp(controller, const SettingsScreen(embedded: true)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Security & unlock'), findsOneWidget);
    expect(find.text('Backup & sync'), findsOneWidget);
    expect(find.text('General & shortcuts'), findsOneWidget);
    expect(find.text('Danger zone'), findsOneWidget);
    expect(find.text('Change master password'), findsOneWidget);

    // 4. LanSyncScreen desktop 2-column layout
    final syncController = _FakeLanSyncController(controller);
    await tester.pumpWidget(
      _wrapApp(
        controller,
        LanSyncScreen(controller: syncController, embedded: true),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('My Mac'), findsOneWidget);
    expect(find.text('Pixel Phone'), findsOneWidget);
    expect(find.text('Nearby devices'), findsOneWidget);
    expect(find.text('Trusted devices'), findsOneWidget);
  });

  testWidgets('minimum desktop breakpoint 840x640 renders without overflow', (
    tester,
  ) async {
    await _setViewport(tester, const Size(840, 640));
    final controller = _FakeVaultController(entries: _sampleEntries());

    await tester.pumpWidget(_wrapApp(controller, const VaultShell()));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('All passwords'), findsAtLeastNWidgets(1));

    await tester.pumpWidget(
      _wrapApp(controller, const SettingsScreen(embedded: true)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Security & unlock'), findsOneWidget);
    expect(find.text('Danger zone'), findsOneWidget);
  });

  testWidgets('desktop screens render cleanly in light mode without overflow', (
    tester,
  ) async {
    await _setViewport(tester, const Size(1280, 800));
    final controller = _FakeVaultController(entries: _sampleEntries());

    await tester.pumpWidget(
      _wrapApp(controller, const VaultShell(), theme: AppTheme.light()),
    );
    await tester.pumpAndSettle();
    expect(find.text('All passwords'), findsAtLeastNWidgets(1));
    expect(find.text('alice@github.com'), findsAtLeastNWidgets(1));

    await tester.pumpWidget(
      _wrapApp(controller, const UnlockScreen(), theme: AppTheme.light()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Unlock vault'), findsOneWidget);

    await tester.pumpWidget(
      _wrapApp(
        controller,
        const PasswordGeneratorScreen(embedded: true),
        theme: AppTheme.light(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Quick presets'), findsOneWidget);

    await tester.pumpWidget(
      _wrapApp(
        controller,
        const SettingsScreen(embedded: true),
        theme: AppTheme.light(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Theme mode'), findsOneWidget);

    final syncController = _FakeLanSyncController(controller);
    await tester.pumpWidget(
      _wrapApp(
        controller,
        LanSyncScreen(controller: syncController, embedded: true),
        theme: AppTheme.light(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('My Mac'), findsOneWidget);
  });
}

Future<void> _setViewport(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

Widget _wrapApp(
  _FakeVaultController controller,
  Widget home, {
  ThemeData? theme,
}) {
  return ProviderScope(
    overrides: [vaultProvider.overrideWith((ref) => controller)],
    child: MaterialApp(
      theme: theme ?? AppTheme.dark(),
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: home,
    ),
  );
}

List<VaultEntry> _sampleEntries() {
  final now = DateTime(2026, 12, 6, 12, 0);
  return [
    VaultEntry(
      id: 'e1',
      siteName: 'GitHub',
      username: 'alice@github.com',
      password: 'Gx9#mK2\$vLp8@qR4!zW7',
      website: 'https://github.com',
      notes: 'Primary code host',
      category: 'Dev',
      isFavorite: true,
      strengthScore: 5,
      createdAt: now,
      updatedAt: now,
    ),
    VaultEntry(
      id: 'e2',
      siteName: 'Test Admin',
      username: 'admin@internal.local',
      password: 'weak123',
      website: 'http://10.0.0.2',
      notes: '',
      category: 'General',
      isFavorite: false,
      strengthScore: 1,
      createdAt: now,
      updatedAt: now,
    ),
    VaultEntry(
      id: 'e3',
      siteName: 'Corp Bank',
      username: 'corp_fin',
      password: 'Cmb@9921#Secure!Vault\$74',
      website: 'https://bank.example.com',
      notes: '',
      category: 'Finance',
      isFavorite: false,
      strengthScore: 5,
      createdAt: now,
      updatedAt: now,
    ),
  ];
}

class _FakeVaultController extends VaultController {
  _FakeVaultController({required List<VaultEntry> entries})
    : super(VaultRepository()) {
    initialized = true;
    hasVault = true;
    unlocked = true;
    biometricAvailable = true;
    biometricsEnabled = true;
    allEntries = entries;
    this.entries = entries;
  }

  int lockCalls = 0;

  @override
  bool takeBiometricAutoPromptEligibility() => false;

  @override
  void lock({bool allowBiometricAutoPrompt = false}) {
    lockCalls += 1;
    super.lock(allowBiometricAutoPrompt: allowBiometricAutoPrompt);
  }

  @override
  Future<void> setSearchQuery(String query) async {
    searchQuery = query;
    final lower = query.trim().toLowerCase();
    entries = lower.isEmpty
        ? allEntries
        : allEntries
              .where((e) => e.siteName.toLowerCase().contains(lower))
              .toList();
    notifyListeners();
  }

  @override
  void updateGeneratorOptions(PasswordGeneratorOptions options) {
    generatorOptions = options;
    notifyListeners();
  }

  @override
  void regeneratePassword() {
    generatedPassword = PasswordGenerator().generate(generatorOptions);
    notifyListeners();
  }
}

class _FakeLanSyncController extends LanSyncController {
  _FakeLanSyncController(super.vaultController) {
    identity = const LanSyncIdentity(
      deviceId: 'local-1',
      deviceName: 'My Mac',
      platform: 'macos',
      publicKeyBase64: 'pub',
      privateKeySeedBase64: 'seed',
    );
    localAddresses = const ['192.168.1.10'];
    listenPort = 45822;
    discoveredPeers = [
      DiscoveredPeer(
        deviceId: 'peer-1',
        deviceName: 'Pixel Phone',
        platform: 'android',
        host: '192.168.1.42',
        tcpPort: 45822,
        pubKeyFingerprint: 'abcdef1234567890',
        lastSeen: DateTime.now().toUtc(),
      ),
    ];
  }

  @override
  bool get isListening => true;
}
