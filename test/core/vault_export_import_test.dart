import 'dart:convert';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:password_manager/core/security/password_tools.dart';

void main() {
  test('v2 export encrypts all entry data, import round-trips correctly',
      () async {
    final crypto = VaultCryptoService();
    const masterPassword = 'TestExport!Password1234';

    // Simulate vault creation: generate DEK, salt, wrap DEK with KEK
    final dek = crypto.randomBytes(32);
    final salt = crypto.randomBytes(16);
    final kek = await crypto.deriveKey(masterPassword, salt);
    final wrappedDek = await crypto.wrapDek(dek, kek);

    // Build a payload with entry data (simulating exportVault)
    final payloadMap = <String, Object?>{
      'entries': [
        {
          'id': 'entry-1',
          'siteName': 'GitHub',
          'username': 'octocat',
          'password': 'Secret!Password1234',
          'website': 'https://github.com',
          'notes': 'dev account',
          'category': 'Work',
          'isFavorite': true,
          'strengthScore': 4,
          'createdAt': '2024-01-01T00:00:00.000',
          'updatedAt': '2024-06-01T00:00:00.000',
        },
        {
          'id': 'entry-2',
          'siteName': 'Gmail',
          'username': 'user@gmail.com',
          'password': 'Another!Secret5678',
          'website': 'https://mail.google.com',
          'notes': '',
          'category': 'Personal',
          'isFavorite': false,
          'strengthScore': 3,
          'createdAt': '2024-02-01T00:00:00.000',
          'updatedAt': '2024-06-01T00:00:00.000',
        },
      ],
      'settings': {'auto_lock_seconds': '300'},
      'exportedAt': '2024-07-01T00:00:00.000',
    };

    // Encrypt the entire payload with DEK
    final encryptedPayload = await crypto.encryptJson(payloadMap, dek);

    // Build the export JSON
    final exportData = {
      'format': 'secure-vault-export-v2',
      'kdf': 'PBKDF2-HMAC-SHA256',
      'kdf_iterations': VaultCryptoService.kdfIterations,
      'kdf_salt': base64Encode(salt),
      'wrapped_dek_nonce': wrappedDek.nonce,
      'wrapped_dek_cipher_text': wrappedDek.cipherText,
      'wrapped_dek_mac': wrappedDek.mac,
      'payload': {
        'nonce': encryptedPayload.nonce,
        'cipherText': encryptedPayload.cipherText,
        'mac': encryptedPayload.mac,
      },
    };

    final exportJson = const JsonEncoder.withIndent('  ').convert(exportData);

    // Verify: no plaintext entry data in the export JSON
    expect(exportJson, isNot(contains('GitHub')));
    expect(exportJson, isNot(contains('octocat')));
    expect(exportJson, isNot(contains('Secret!Password1234')));
    expect(exportJson, isNot(contains('dev account')));
    expect(exportJson, isNot(contains('Gmail')));
    expect(exportJson, isNot(contains('Another!Secret5678')));
    expect(exportJson, isNot(contains('Work')));
    expect(exportJson, isNot(contains('Personal')));

    // Verify: format and KDF params are present
    expect(exportJson, contains('secure-vault-export-v2'));
    expect(exportJson, contains('PBKDF2-HMAC-SHA256'));

    // ---- Import side: simulate importVault ----
    final parsed =
        (jsonDecode(exportJson) as Map).cast<String, Object?>();
    expect(parsed['format'], 'secure-vault-export-v2');

    // Derive KEK from master password + exported salt
    final importSalt = base64Decode(parsed['kdf_salt'] as String);
    final importKek = await crypto.deriveKey(
      masterPassword,
      Uint8List.fromList(importSalt),
    );

    // Unwrap DEK
    final importDek = await crypto.unwrapDek(
      EncryptedPayload(
        nonce: parsed['wrapped_dek_nonce'] as String,
        cipherText: parsed['wrapped_dek_cipher_text'] as String,
        mac: parsed['wrapped_dek_mac'] as String,
      ),
      importKek,
    );
    expect(importDek, dek);

    // Decrypt payload
    final payloadData =
        (parsed['payload'] as Map).cast<String, Object?>();
    final decryptedPayload = await crypto.decryptJson(
      EncryptedPayload(
        nonce: payloadData['nonce'] as String,
        cipherText: payloadData['cipherText'] as String,
        mac: payloadData['mac'] as String,
      ),
      importDek,
    );

    // Verify round-trip: entries match original
    final entries =
        (decryptedPayload['entries'] as List).cast<Map<String, Object?>>();
    expect(entries.length, 2);
    expect(entries[0]['siteName'], 'GitHub');
    expect(entries[0]['username'], 'octocat');
    expect(entries[0]['password'], 'Secret!Password1234');
    expect(entries[0]['notes'], 'dev account');
    expect(entries[0]['category'], 'Work');
    expect(entries[0]['isFavorite'], true);
    expect(entries[1]['siteName'], 'Gmail');
    expect(entries[1]['password'], 'Another!Secret5678');

    // Verify settings round-trip
    final settings =
        (decryptedPayload['settings'] as Map).cast<String, Object?>();
    expect(settings['auto_lock_seconds'], '300');
  });

  test('v2 import rejects wrong master password', () async {
    final crypto = VaultCryptoService();
    const correctPassword = 'Correct!Password1234';
    const wrongPassword = 'Wrong!Password5678';

    final dek = crypto.randomBytes(32);
    final salt = crypto.randomBytes(16);
    final kek = await crypto.deriveKey(correctPassword, salt);
    final wrappedDek = await crypto.wrapDek(dek, kek);

    // Try to unwrap with wrong password
    final wrongKek = await crypto.deriveKey(wrongPassword, salt);
    expect(
      () => crypto.unwrapDek(wrappedDek, wrongKek),
      throwsA(isA<Exception>()),
    );
  });
}
