import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:password_manager/core/security/vault_error_code.dart';
import 'package:password_manager/features/bootstrap/application/vault_controller.dart';
import 'package:password_manager/features/entries/data/vault_repository.dart';
import 'package:password_manager/features/settings/presentation/settings_screen.dart';
import 'package:password_manager/l10n/app_localizations.dart';
import 'package:password_manager/main.dart';

void main() {
  testWidgets(
    'change password dialog requires matching confirmation before submitting',
    (tester) async {
      final controller = _FakeVaultController();

      await tester.pumpWidget(_TestApp(controller: controller));

      await tester.tap(find.text('Change master password'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Current password'),
        'Current!Password1234',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'New password'),
        'New!Password1234',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Confirm password'),
        'Mismatch!Password1234',
      );
      await tester.pump();

      expect(find.text('Passwords do not match.'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Change'))
            .onPressed,
        isNull,
      );

      await tester.enterText(
        find.widgetWithText(TextField, 'Confirm password'),
        'New!Password1234',
      );
      await tester.pump();

      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Change'))
            .onPressed,
        isNotNull,
      );

      await tester.tap(find.widgetWithText(FilledButton, 'Change'));
      await tester.pumpAndSettle();

      expect(controller.changeCallCount, 1);
      expect(controller.currentPassword, 'Current!Password1234');
      expect(controller.newPassword, 'New!Password1234');
    },
  );

  testWidgets('change password dialog stays open when update fails', (
    tester,
  ) async {
    final controller = _FakeVaultController(errorOnChange: true);

    await tester.pumpWidget(_TestApp(controller: controller));

    await tester.tap(find.text('Change master password'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Current password'),
      'Current!Password1234',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'New password'),
      'New!Password1234',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Confirm password'),
      'New!Password1234',
    );
    await tester.pump();

    await tester.tap(find.widgetWithText(FilledButton, 'Change'));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(TextField, 'Confirm password'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Incorrect master password.'),
      ),
      findsOneWidget,
    );
  });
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
        home: const SettingsScreen(),
      ),
    );
  }
}

class _FakeVaultController extends VaultController {
  _FakeVaultController({this.errorOnChange = false})
    : super(VaultRepository()) {
    initialized = true;
    hasVault = true;
    unlocked = true;
  }

  final bool errorOnChange;
  int changeCallCount = 0;
  String? currentPassword;
  String? newPassword;

  @override
  Future<void> changeMasterPassword(String current, String next) async {
    changeCallCount += 1;
    currentPassword = current;
    newPassword = next;
    if (errorOnChange) {
      error = VaultErrorCode.incorrectPassword;
      notifyListeners();
      return;
    }
    error = null;
    notifyListeners();
  }
}
