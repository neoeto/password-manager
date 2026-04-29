import 'dart:convert';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:password_manager/core/security/password_tools.dart';

void main() {
  test(
    'vault setup, unlock, encrypted persistence, and rotation work',
    () async {
      final crypto = VaultCryptoService();
      final dek = crypto.randomBytes(32);
      final salt = crypto.randomBytes(16);
      final kek = await crypto.deriveKey('Master!Password1234', salt);
      final wrappedDek = await crypto.wrapDek(dek, kek);

      final unlockedDek = await crypto.unwrapDek(wrappedDek, kek);
      expect(unlockedDek, dek);

      final encryptedEntry = await crypto.encryptJson({
        'username': 'octo',
        'password': 'Repo!Password1234',
        'website': 'https://github.com',
        'notes': 'developer account',
      }, unlockedDek);

      final rawStorage = jsonEncode(encryptedEntry.toJson());
      expect(rawStorage, isNot(contains('Repo!Password1234')));
      expect(rawStorage, isNot(contains('developer account')));

      final restored = await crypto.decryptJson(encryptedEntry, unlockedDek);
      expect(restored['username'], 'octo');
      expect(restored['password'], 'Repo!Password1234');

      final nextSalt = crypto.randomBytes(16);
      final nextKek = await crypto.deriveKey(
        'New!MasterPassword1234',
        nextSalt,
      );
      final rewrappedDek = await crypto.wrapDek(
        Uint8List.fromList(unlockedDek),
        nextKek,
      );
      final rotatedDek = await crypto.unwrapDek(rewrappedDek, nextKek);
      expect(rotatedDek, dek);

      final afterRotation = await crypto.decryptJson(
        encryptedEntry,
        rotatedDek,
      );
      expect(afterRotation['password'], 'Repo!Password1234');
    },
  );
}
