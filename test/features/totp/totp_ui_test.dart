import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:password_manager/core/security/totp_service.dart';
import 'package:password_manager/core/theme/app_theme.dart';
import 'package:password_manager/features/bootstrap/application/vault_controller.dart';
import 'package:password_manager/features/entries/data/vault_repository.dart';
import 'package:password_manager/features/entries/domain/vault_entry.dart';
import 'package:password_manager/features/totp/presentation/authenticator_screen.dart';
import 'package:password_manager/features/totp/presentation/totp_widgets.dart';
import 'package:password_manager/l10n/app_localizations.dart';
import 'package:password_manager/main.dart';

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

List<VaultEntry> _sampleTotpEntries() {
  final now = DateTime(2026, 12, 6, 12, 0);
  final rfcSecret = TotpService.base32Encode(
    Uint8List.fromList(utf8.encode('12345678901234567890')),
  );
  return [
    VaultEntry(
      id: 't1',
      siteName: 'GitHub',
      username: 'alice@github.com',
      password: 'Gx9#mK2\$vLp8@qR4!zW7',
      website: 'https://github.com',
      notes: '',
      category: 'Dev',
      isFavorite: true,
      strengthScore: 5,
      createdAt: now,
      updatedAt: now,
      totp: TotpConfig(
        secret: rfcSecret,
        algorithm: TotpAlgorithm.sha1,
        digits: 6,
        period: 30,
        issuer: 'GitHub',
        account: 'alice@github.com',
      ),
    ),
    VaultEntry(
      id: 't2',
      siteName: 'Pure 2FA Account',
      username: 'ops@example.com',
      password: '',
      website: '',
      notes: '',
      category: 'General',
      isFavorite: false,
      strengthScore: 0,
      createdAt: now,
      updatedAt: now,
      totp: const TotpConfig(
        secret: 'JBSWY3DPEHPK3PXP',
        algorithm: TotpAlgorithm.sha256,
        digits: 8,
        period: 60,
      ),
    ),
  ];
}

class _FakeVaultController extends VaultController {
  _FakeVaultController({required List<VaultEntry> entries})
    : super(VaultRepository()) {
    initialized = true;
    hasVault = true;
    unlocked = true;
    allEntries = entries;
    this.entries = entries;
  }

  final List<VaultEntry> savedBatches = [];

  @override
  Future<void> saveEntriesBatch(List<VaultEntry> upserts) async {
    savedBatches.addAll(upserts);
    final byId = {for (final e in allEntries) e.id: e};
    for (final e in upserts) {
      byId[e.id] = e;
    }
    allEntries = byId.values.toList();
    entries = allEntries;
    notifyListeners();
  }
}

void main() {
  testWidgets('AuthenticatorScreen renders live TOTP codes on mobile and desktop without overflow', (
    tester,
  ) async {
    final fixedNow = DateTime.fromMillisecondsSinceEpoch(59 * 1000, isUtc: true);
    final controller = _FakeVaultController(entries: _sampleTotpEntries());

    // Mobile layout
    await _setViewport(tester, const Size(480, 800));
    await tester.pumpWidget(
      _wrapApp(
        controller,
        AuthenticatorScreen(nowProvider: () => fixedNow),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('GitHub'), findsOneWidget);
    expect(find.text('Pure 2FA Account'), findsOneWidget);
    expect(find.text('287 082'), findsOneWidget);

    // Desktop embedded layout (light mode)
    await _setViewport(tester, const Size(1280, 800));
    await tester.pumpWidget(
      _wrapApp(
        controller,
        AuthenticatorScreen(embedded: true, nowProvider: () => fixedNow),
        theme: AppTheme.light(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Authenticator'), findsOneWidget);
    expect(find.text('287 082'), findsOneWidget);

    // Search filters down cleanly
    await tester.enterText(find.byType(TextField), 'GitHub');
    await tester.pumpAndSettle();
    expect(find.text('alice@github.com'), findsOneWidget);
    expect(find.text('Pure 2FA Account'), findsNothing);

    // QR export dialog renders and reveals secret
    await tester.tap(find.byTooltip('QR & Secret'));
    await tester.pumpAndSettle();
    expect(find.text('Export 2FA configuration'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.visibility));
    await tester.pumpAndSettle();
    expect(find.textContaining('GEZD GNBV'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
  });

  testWidgets('TotpFormSection parses otpauth URI, shows preview, and confirms removal', (
    tester,
  ) async {
    await _setViewport(tester, const Size(600, 900));
    final controller = _FakeVaultController(entries: const []);
    TotpConfig? latestConfig;
    var latestHasError = false;
    String? filledSite;
    String? filledUser;

    await tester.pumpWidget(
      _wrapApp(
        controller,
        Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: TotpFormSection(
              initialConfig: const TotpConfig(secret: 'JBSWY3DPEHPK3PXP'),
              onChanged: (config, hasError) {
                latestConfig = config;
                latestHasError = hasError;
              },
              onAutoFillFields: (site, user) {
                filledSite = site;
                filledUser = user;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Enter invalid secret shows error
    await tester.enterText(find.byType(TextField), 'BAD!123');
    await tester.pumpAndSettle();
    expect(latestHasError, isTrue);
    expect(latestConfig, isNull);

    // Enter otpauth URI updates config & autofill callback
    await tester.enterText(
      find.byType(TextField),
      'otpauth://totp/Cloudflare:ops%40example.com?secret=JBSWY3DPEHPK3PXP&issuer=Cloudflare&algorithm=SHA256&digits=8&period=60',
    );
    await tester.pumpAndSettle();
    expect(latestHasError, isFalse);
    expect(latestConfig?.algorithm, TotpAlgorithm.sha256);
    expect(latestConfig?.digits, 8);
    expect(latestConfig?.period, 60);
    expect(filledSite, 'Cloudflare');
    expect(filledUser, 'ops@example.com');
    expect(find.text('Live preview'), findsOneWidget);

    // Remove requires confirmation because initialConfig != null
    await tester.tap(find.text('Remove 2FA'));
    await tester.pumpAndSettle();
    expect(find.text('Remove two-factor authentication?'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Remove 2FA'));
    await tester.pumpAndSettle();
    expect(latestConfig, isNull);
    expect(latestHasError, isFalse);
  });

  testWidgets('Migration import dialog matches existing entry and imports new entry', (
    tester,
  ) async {
    await _setViewport(tester, const Size(800, 800));
    final existingNoTotp = VaultEntry(
      id: 'existing-1',
      siteName: 'GitHub',
      username: 'alice@github.com',
      password: 'Strong!Password1234',
      website: 'https://github.com',
      notes: '',
      category: 'Dev',
      isFavorite: false,
      strengthScore: 5,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );
    final controller = _FakeVaultController(entries: [existingNoTotp]);

    const batch = OtpMigrationBatch(
      accounts: [
        ParsedOtpAccount(
          config: TotpConfig(
            secret: 'JBSWY3DPEHPK3PXP',
            issuer: 'GitHub',
            account: 'alice@github.com',
          ),
          siteName: 'GitHub',
          username: 'alice@github.com',
        ),
        ParsedOtpAccount(
          config: TotpConfig(
            secret: 'GEZDGNBVGY3TQOJQ',
            issuer: 'Linear',
            account: 'alice@linear.app',
          ),
          siteName: 'Linear',
          username: 'alice@linear.app',
        ),
      ],
    );

    await tester.pumpWidget(
      _wrapApp(
        controller,
        Consumer(
          builder: (context, ref, _) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => showTotpImportBatchDialog(context, ref, batch),
                child: const Text('Open Import'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open Import'));
    await tester.pumpAndSettle();

    expect(find.text('Link to GitHub'), findsOneWidget);
    expect(find.text('Create new entry'), findsOneWidget);

    await tester.tap(find.text('Import (2)'));
    await tester.pumpAndSettle();

    expect(find.text('Imported 1 new and updated 1 entries'), findsOneWidget);
    // Advance fake clock past showTopToast's 2-second auto-dismiss timer.
    await tester.pump(const Duration(seconds: 3));

    expect(controller.savedBatches.length, 2);
    expect(controller.savedBatches[0].id, 'existing-1');
    expect(controller.savedBatches[0].totp?.secret, 'JBSWY3DPEHPK3PXP');
    expect(controller.savedBatches[1].siteName, 'Linear');
    expect(controller.savedBatches[1].totp?.secret, 'GEZDGNBVGY3TQOJQ');
  });
}
