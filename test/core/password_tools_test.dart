import 'dart:convert';

import 'package:test/test.dart';
import 'package:password_manager/core/security/password_tools.dart';

void main() {
  test('generator satisfies selected character rules', () {
    final password = PasswordGenerator().generate(
      const PasswordGeneratorOptions(length: 24),
    );

    expect(password, hasLength(24));
    expect(RegExp('[A-Z]').hasMatch(password), isTrue);
    expect(RegExp('[a-z]').hasMatch(password), isTrue);
    expect(RegExp(r'\d').hasMatch(password), isTrue);
    expect(RegExp(r'[^\w\s]').hasMatch(password), isTrue);
    expect(evaluatePassword(password).isAcceptable, isTrue);
  });

  test(
    'crypto encrypts and decrypts payloads without plaintext leakage',
    () async {
      final crypto = VaultCryptoService();
      final key = crypto.randomBytes(32);
      final encrypted = await crypto.encryptJson({
        'password': 'S3cret!Password',
        'notes': 'private note',
      }, key);

      expect(
        utf8.decode(base64Decode(encrypted.cipherText), allowMalformed: true),
        isNot(contains('S3cret!Password')),
      );

      final decrypted = await crypto.decryptJson(encrypted, key);
      expect(decrypted['password'], 'S3cret!Password');
      expect(decrypted['notes'], 'private note');
    },
  );
}
