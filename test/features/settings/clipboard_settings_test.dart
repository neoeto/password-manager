import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:password_manager/core/security/clipboard_security_preferences.dart';
import 'package:password_manager/core/security/platform_secure_clipboard.dart';
import 'package:password_manager/core/theme/app_theme.dart';
import 'package:password_manager/features/bootstrap/application/vault_controller.dart';
import 'package:password_manager/features/entries/data/vault_repository.dart';
import 'package:password_manager/features/entries/domain/vault_entry.dart';
import 'package:password_manager/features/settings/presentation/settings_screen.dart';
import 'package:password_manager/l10n/app_localizations.dart';
import 'package:password_manager/main.dart';

class _MemoryClipboardPreferencesStore implements ClipboardPreferencesStore {
  ClipboardSecurityPreferences stored = const ClipboardSecurityPreferences();

  @override
  Future<ClipboardSecurityPreferences> read() async => stored;

  @override
  Future<void> write(ClipboardSecurityPreferences preferences) async {
    stored = preferences;
  }
}

class _FakePlatformSecureClipboard implements PlatformSecureClipboard {
  int nextToken = 1;
  String? currentText;
  String? currentToken;
  final List<({String text, bool sensitive, int? clearAfterSeconds})> writes =
      [];
  int clearCalls = 0;

  @override
  Future<ClipboardWriteResult> write({
    required String text,
    required bool sensitive,
    int? clearAfterSeconds,
  }) async {
    writes.add((
      text: text,
      sensitive: sensitive,
      clearAfterSeconds: clearAfterSeconds,
    ));
    currentText = text;
    currentToken = 'tok-${nextToken++}';
    return ClipboardWriteResult(
      token: currentToken,
      markedSensitive: sensitive,
      nativeAutoClear: false,
    );
  }

  @override
  Future<bool> clearIfMatches({String? token, String? expectedSha256}) async {
    clearCalls++;
    if (token != null && token == currentToken) {
      currentText = null;
      currentToken = null;
      return true;
    }
    return false;
  }
}

class _FakeVaultController extends VaultController {
  _FakeVaultController({List<VaultEntry> entries = const []})
    : super(VaultRepository()) {
    initialized = true;
    hasVault = true;
    unlocked = true;
    biometricAvailable = false;
    biometricsEnabled = false;
    allEntries = entries;
    this.entries = entries;
  }

  @override
  bool takeBiometricAutoPromptEligibility() => false;
}

List<VaultEntry> _sampleEntries() {
  final now = DateTime(2026, 12, 7, 12, 0);
  return [
    VaultEntry(
      id: 'e1',
      siteName: 'GitHub',
      username: 'alice@github.com',
      password: 'Gx9#mK2\$vLp8@qR4!zW7',
      website: 'https://github.com',
      notes: '',
      category: 'Dev',
      isFavorite: false,
      strengthScore: 5,
      createdAt: now,
      updatedAt: now,
    ),
  ];
}

Future<void> _setViewport(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

void main() {
  group('Clipboard security settings UI', () {
    testWidgets('mobile SettingsScreen updates and persists clipboard preferences', (
      tester,
    ) async {
      await _setViewport(tester, const Size(480, 800));
      final store = _MemoryClipboardPreferencesStore();
      final vault = _FakeVaultController();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            vaultProvider.overrideWith((ref) => vault),
            clipboardPreferencesStoreProvider.overrideWithValue(store),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Auto-clear clipboard'), findsOneWidget);
      expect(find.text('Mark clipboard as sensitive'), findsOneWidget);
      expect(find.text('Clear clipboard on lock'), findsOneWidget);

      await tester.tap(find.text('30 seconds'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('15 seconds').last);
      await tester.pumpAndSettle();
      expect(store.stored.autoClearSeconds, 15);

      await tester.tap(find.text('Mark clipboard as sensitive'));
      await tester.pumpAndSettle();
      expect(store.stored.markAsSensitive, isFalse);

      await tester.tap(find.text('Clear clipboard on lock'));
      await tester.pumpAndSettle();
      expect(store.stored.clearOnLock, isFalse);
    });

    testWidgets('desktop SettingsScreen updates clipboard preferences', (
      tester,
    ) async {
      await _setViewport(tester, const Size(1280, 800));
      final store = _MemoryClipboardPreferencesStore();
      final vault = _FakeVaultController();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            vaultProvider.overrideWith((ref) => vault),
            clipboardPreferencesStoreProvider.overrideWithValue(store),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const SettingsScreen(embedded: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Auto-clear clipboard'), findsOneWidget);
      expect(find.text('Mark clipboard as sensitive'), findsOneWidget);
      expect(find.text('Clear clipboard on lock'), findsOneWidget);

      await tester.tap(find.text('30 seconds'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2 minutes').last);
      await tester.pumpAndSettle();
      expect(store.stored.autoClearSeconds, 120);
    });
  });

  group('SecureVaultApp clipboard copy and lock integration', () {
    testWidgets(
      'copying password marks sensitive, shows auto-clear toast, and clears on lock',
      (tester) async {
        await _setViewport(tester, const Size(1280, 800));
        final store = _MemoryClipboardPreferencesStore();
        final platform = _FakePlatformSecureClipboard();
        final vault = _FakeVaultController(entries: _sampleEntries());

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              vaultProvider.overrideWith((ref) => vault),
              clipboardPreferencesStoreProvider.overrideWithValue(store),
              platformSecureClipboardProvider.overrideWithValue(platform),
            ],
            child: const SecureVaultApp(),
          ),
        );
        await tester.pumpAndSettle();

        // Copy username -> plain (sensitive: false)
        await tester.tap(find.text('Copy').first);
        await tester.pump();
        expect(platform.writes.length, 1);
        expect(platform.writes.last.text, 'alice@github.com');
        expect(platform.writes.last.sensitive, isFalse);

        // Copy password -> sensitive (sensitive: true, 30s) + toast with clears in 30s
        await tester.tap(find.text('Copy password'));
        await tester.pump();
        expect(platform.writes.length, 2);
        expect(platform.writes.last.text, 'Gx9#mK2\$vLp8@qR4!zW7');
        expect(platform.writes.last.sensitive, isTrue);
        expect(platform.writes.last.clearAfterSeconds, 30);
        expect(platform.currentText, 'Gx9#mK2\$vLp8@qR4!zW7');
        expect(find.textContaining('clears in 30s'), findsOneWidget);

        // Lock vault -> clears sensitive clipboard immediately
        vault.lock();
        await tester.pump();
        expect(platform.clearCalls, 1);
        expect(platform.currentText, isNull);

        // Let showTopToast 2s timers finish cleanly
        await tester.pump(const Duration(seconds: 3));
      },
    );
  });
}
