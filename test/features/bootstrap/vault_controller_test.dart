import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:password_manager/features/bootstrap/application/vault_controller.dart';
import 'package:password_manager/features/entries/data/vault_repository.dart';
import 'package:password_manager/features/entries/domain/vault_entry.dart';

void main() {
  testWidgets('auto-lock resets after unlocked user activity', (tester) async {
    final repository = _FakeVaultRepository();
    final controller = VaultController(repository);

    await controller.unlock('correct-password');
    expect(controller.unlocked, isTrue);

    await tester.pump(const Duration(milliseconds: 700));
    controller.registerActivity();

    await tester.pump(const Duration(milliseconds: 700));
    expect(controller.unlocked, isTrue);

    await tester.pump(const Duration(milliseconds: 400));
    expect(controller.unlocked, isFalse);
  });

  test('fresh locks disable biometric auto-prompt eligibility', () {
    final controller = VaultController(VaultRepository())
      ..biometricsEnabled = true
      ..unlocked = true;

    controller.lock();

    expect(controller.takeBiometricAutoPromptEligibility(), isFalse);
  });
}

class _FakeVaultRepository extends VaultRepository {
  _FakeVaultRepository();

  final _dek = Uint8List.fromList(List<int>.generate(32, (index) => index));

  @override
  Future<Uint8List> unlockWithMasterPassword(String masterPassword) async =>
      _dek;

  @override
  Future<String?> setting(String key) async {
    return switch (key) {
      'biometric_enabled' => 'false',
      'auto_lock_seconds' => '1',
      _ => null,
    };
  }

  @override
  Future<List<VaultEntry>> entries(Uint8List dek, {String query = ''}) async =>
      const [];
}
