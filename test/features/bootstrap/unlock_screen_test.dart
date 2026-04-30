import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:password_manager/features/bootstrap/application/vault_controller.dart';
import 'package:password_manager/features/bootstrap/presentation/auth_screens.dart';
import 'package:password_manager/features/entries/data/vault_repository.dart';
import 'package:password_manager/l10n/app_localizations.dart';
import 'package:password_manager/main.dart';

void main() {
  testWidgets('auto-prompts biometrics for eligible locked-screen entry', (
    tester,
  ) async {
    final controller = _FakeVaultController(autoPromptEligible: true);

    await tester.pumpWidget(_TestApp(controller: controller));
    await tester.pump();

    expect(controller.biometricUnlockCalls, 1);
  });

  testWidgets(
    'fresh locked state does not auto-prompt but manual action still works',
    (tester) async {
      final controller = _FakeVaultController(autoPromptEligible: false);

      await tester.pumpWidget(_TestApp(controller: controller));
      await tester.pump();

      expect(controller.biometricUnlockCalls, 0);

      await tester.tap(find.widgetWithText(TextButton, 'Use biometric unlock'));
      await tester.pump();

      expect(controller.biometricUnlockCalls, 1);
    },
  );
}

class _TestApp extends StatelessWidget {
  const _TestApp({required this.controller});

  final _FakeVaultController controller;

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      overrides: [vaultProvider.overrideWith((ref) => controller)],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const UnlockScreen(),
      ),
    );
  }
}

class _FakeVaultController extends VaultController {
  _FakeVaultController({required this.autoPromptEligible})
    : super(VaultRepository()) {
    initialized = true;
    hasVault = true;
    unlocked = false;
    biometricsEnabled = true;
  }

  final bool autoPromptEligible;
  int biometricUnlockCalls = 0;

  @override
  bool takeBiometricAutoPromptEligibility() => autoPromptEligible;

  @override
  Future<void> unlockWithBiometrics({required String localizedReason}) async {
    biometricUnlockCalls += 1;
  }
}
