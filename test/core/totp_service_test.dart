import 'dart:convert';
import 'dart:typed_data';

import 'package:password_manager/core/security/totp_service.dart';
import 'package:test/test.dart';

Uint8List _encodeVarint(int value) {
  final out = <int>[];
  var v = value;
  while (true) {
    if ((v & ~0x7f) == 0) {
      out.add(v);
      break;
    }
    out.add((v & 0x7f) | 0x80);
    v >>= 7;
  }
  return Uint8List.fromList(out);
}

Uint8List _fieldBytes(int fieldNumber, List<int> bytes) {
  return Uint8List.fromList([
    ..._encodeVarint((fieldNumber << 3) | 2),
    ..._encodeVarint(bytes.length),
    ...bytes,
  ]);
}

Uint8List _fieldVarint(int fieldNumber, int value) {
  return Uint8List.fromList([
    ..._encodeVarint((fieldNumber << 3) | 0),
    ..._encodeVarint(value),
  ]);
}

Uint8List _buildOtpParam({
  required List<int> secret,
  required String name,
  required String issuer,
  required int algorithm,
  required int digits,
  required int type,
  int counter = 0,
}) {
  return Uint8List.fromList([
    ..._fieldBytes(1, secret),
    if (name.isNotEmpty) ..._fieldBytes(2, utf8.encode(name)),
    if (issuer.isNotEmpty) ..._fieldBytes(3, utf8.encode(issuer)),
    ..._fieldVarint(4, algorithm),
    ..._fieldVarint(5, digits),
    ..._fieldVarint(6, type),
    if (counter != 0) ..._fieldVarint(7, counter),
  ]);
}

String _buildMigrationUri({
  required List<Uint8List> otpParams,
  int version = 1,
  int batchSize = 1,
  int batchIndex = 0,
  int batchId = 42,
}) {
  final payload = Uint8List.fromList([
    for (final param in otpParams) ..._fieldBytes(1, param),
    ..._fieldVarint(2, version),
    ..._fieldVarint(3, batchSize),
    ..._fieldVarint(4, batchIndex),
    ..._fieldVarint(5, batchId),
  ]);
  final encoded = Uri.encodeQueryComponent(base64Encode(payload));
  return 'otpauth-migration://offline?data=$encoded';
}

void main() {
  group('Base32 normalization and codec', () {
    test('normalizes spaces, hyphens, case, and padding', () {
      expect(
        TotpService.normalizeSecret(' jbsw-y3dp ehpk 3pxp==== '),
        'JBSWY3DPEHPK3PXP',
      );
      final decoded = TotpService.base32Decode('JBSWY3DPEHPK3PXP');
      expect(decoded, [0x48, 0x65, 0x6c, 0x6c, 0x6f, 0x21, 0xde, 0xad, 0xbe, 0xef]);
      expect(TotpService.base32Encode(decoded), 'JBSWY3DPEHPK3PXP');
    });

    test('rejects invalid Base32 inputs', () {
      expect(
        () => TotpService.normalizeSecret(''),
        throwsA(
          isA<TotpFormatException>().having(
            (e) => e.code,
            'code',
            TotpParseErrorCode.invalidBase32Secret,
          ),
        ),
      );
      expect(
        () => TotpService.normalizeSecret('INVALID1890!'),
        throwsA(isA<TotpFormatException>()),
      );
      expect(
        () => TotpService.normalizeSecret('A'),
        throwsA(isA<TotpFormatException>()),
      );
    });
  });

  group('RFC 6238 Appendix B test vectors', () {
    final secretSha1 = TotpService.base32Encode(
      Uint8List.fromList(utf8.encode('12345678901234567890')),
    );
    final secretSha256 = TotpService.base32Encode(
      Uint8List.fromList(utf8.encode('12345678901234567890123456789012')),
    );
    final secretSha512 = TotpService.base32Encode(
      Uint8List.fromList(
        utf8.encode(
          '1234567890123456789012345678901234567890123456789012345678901234',
        ),
      ),
    );

    final vectors = [
      (59, '94287082', '46119246', '90693936'),
      (1111111109, '07081804', '68084774', '25091201'),
      (1111111111, '14050471', '67062674', '99943326'),
      (1234567890, '89005924', '91819424', '93441116'),
      (2000000000, '69279037', '90698825', '38618901'),
      (20000000000, '65353130', '77737706', '47863826'),
    ];

    for (final (seconds, expectedSha1, expectedSha256, expectedSha512)
        in vectors) {
      test('matches RFC 6238 vector at unix=$seconds', () {
        final now = DateTime.fromMillisecondsSinceEpoch(
          seconds * 1000,
          isUtc: true,
        );
        expect(
          TotpService.generateCode(
            TotpConfig(
              secret: secretSha1,
              algorithm: TotpAlgorithm.sha1,
              digits: 8,
            ),
            now: now,
          ),
          expectedSha1,
        );
        expect(
          TotpService.generateCode(
            TotpConfig(
              secret: secretSha256,
              algorithm: TotpAlgorithm.sha256,
              digits: 8,
            ),
            now: now,
          ),
          expectedSha256,
        );
        expect(
          TotpService.generateCode(
            TotpConfig(
              secret: secretSha512,
              algorithm: TotpAlgorithm.sha512,
              digits: 8,
            ),
            now: now,
          ),
          expectedSha512,
        );
      });
    }

    test('computes remaining seconds, progress, and nextCode cleanly', () {
      final config = TotpConfig(secret: secretSha1, digits: 6, period: 30);
      final snap = TotpService.currentSnapshot(
        config,
        now: DateTime.fromMillisecondsSinceEpoch(59 * 1000, isUtc: true),
      );
      expect(snap.code, '287082');
      expect(snap.formattedCode, '287 082');
      expect(snap.remainingSeconds, 1);
      expect(
        snap.nextCode,
        TotpService.generateCode(
          config,
          now: DateTime.fromMillisecondsSinceEpoch(60 * 1000, isUtc: true),
        ),
      );
    });
  });

  group('otpauth:// URI parsing & serialization', () {
    test('parses standard otpauth://totp URI and round-trips', () {
      const uri =
          'otpauth://totp/GitHub:alice%40example.com?secret=JBSWY3DPEHPK3PXP&issuer=GitHub&algorithm=SHA256&digits=8&period=60';
      final parsed = TotpService.parseOtpAuthUri(uri);
      expect(parsed.siteName, 'GitHub');
      expect(parsed.username, 'alice@example.com');
      expect(parsed.config.secret, 'JBSWY3DPEHPK3PXP');
      expect(parsed.config.algorithm, TotpAlgorithm.sha256);
      expect(parsed.config.digits, 8);
      expect(parsed.config.period, 60);
      expect(parsed.config.issuer, 'GitHub');
      expect(parsed.config.account, 'alice@example.com');

      final exported = parsed.config.toOtpAuthUri();
      final reparsed = TotpService.parseOtpAuthUri(exported);
      expect(reparsed.config, parsed.config);
    });

    test('rejects HOTP, unsupported algorithms, invalid digits/period', () {
      expect(
        () => TotpService.parseOtpAuthUri(
          'otpauth://hotp/Test:user?secret=JBSWY3DPEHPK3PXP&counter=1',
        ),
        throwsA(
          isA<TotpFormatException>().having(
            (e) => e.code,
            'code',
            TotpParseErrorCode.unsupportedHotp,
          ),
        ),
      );
      expect(
        () => TotpService.parseOtpAuthUri(
          'otpauth://totp/Test:user?secret=JBSWY3DPEHPK3PXP&algorithm=MD5',
        ),
        throwsA(
          isA<TotpFormatException>().having(
            (e) => e.code,
            'code',
            TotpParseErrorCode.unsupportedAlgorithm,
          ),
        ),
      );
      expect(
        () => TotpService.parseOtpAuthUri(
          'otpauth://totp/Test:user?secret=JBSWY3DPEHPK3PXP&digits=7',
        ),
        throwsA(
          isA<TotpFormatException>().having(
            (e) => e.code,
            'code',
            TotpParseErrorCode.invalidDigits,
          ),
        ),
      );
    });
  });

  group('Google Authenticator otpauth-migration:// decoding', () {
    test('decodes multiple TOTP entries and skips HOTP/unsupported entries', () {
      final secret1 = utf8.encode('12345678901234567890');
      final secret2 = utf8.encode('ABCDEFGHIJKLMNOP');
      final uri = _buildMigrationUri(
        batchSize: 2,
        batchIndex: 0,
        otpParams: [
          _buildOtpParam(
            secret: secret1,
            name: 'GitHub:octocat@github.com',
            issuer: 'GitHub',
            algorithm: 1, // SHA1
            digits: 1, // 6
            type: 2, // TOTP
          ),
          _buildOtpParam(
            secret: secret2,
            name: 'corp@work.com',
            issuer: 'Cloudflare',
            algorithm: 2, // SHA256
            digits: 2, // 8
            type: 2, // TOTP
          ),
          _buildOtpParam(
            secret: secret1,
            name: 'LegacyHOTP',
            issuer: 'Bank',
            algorithm: 1,
            digits: 1,
            type: 1, // HOTP -> skipped
            counter: 5,
          ),
          _buildOtpParam(
            secret: secret1,
            name: 'MD5Account',
            issuer: 'Legacy',
            algorithm: 4, // MD5 -> unsupported
            digits: 1,
            type: 2,
          ),
        ],
      );

      final parsed = TotpService.parseAnyInput(uri);
      expect(parsed.single, isNull);
      final batch = parsed.batch!;
      expect(batch.batchSize, 2);
      expect(batch.batchIndex, 0);
      expect(batch.skippedHotpCount, 1);
      expect(batch.skippedUnsupportedCount, 1);
      expect(batch.accounts.length, 2);

      expect(batch.accounts[0].siteName, 'GitHub');
      expect(batch.accounts[0].username, 'octocat@github.com');
      expect(batch.accounts[0].config.algorithm, TotpAlgorithm.sha1);
      expect(batch.accounts[0].config.digits, 6);

      expect(batch.accounts[1].siteName, 'Cloudflare');
      expect(batch.accounts[1].username, 'corp@work.com');
      expect(batch.accounts[1].config.algorithm, TotpAlgorithm.sha256);
      expect(batch.accounts[1].config.digits, 8);
    });

    test('handles unescaped + turned into space in query data', () {
      final secret = Uint8List.fromList(List.generate(20, (i) => i + 1));
      final param = _buildOtpParam(
        secret: secret,
        name: 'alice',
        issuer: 'Linear',
        algorithm: 3, // SHA512
        digits: 1,
        type: 2,
      );
      final payload = Uint8List.fromList([
        ..._fieldBytes(1, param),
        ..._fieldVarint(2, 1),
      ]);
      // Construct a URI with raw base64 directly (without percent-encoding +)
      final rawB64 = base64Encode(payload);
      final uri = 'otpauth-migration://offline?data=$rawB64';
      final batch = TotpService.parseMigrationUri(uri);
      expect(batch.accounts.length, 1);
      expect(batch.accounts.single.siteName, 'Linear');
      expect(batch.accounts.single.config.algorithm, TotpAlgorithm.sha512);
    });

    test('throws noTotpAccountsInMigration when only HOTP exists', () {
      final uri = _buildMigrationUri(
        otpParams: [
          _buildOtpParam(
            secret: utf8.encode('1234567890'),
            name: 'HOTPOnly',
            issuer: 'Legacy',
            algorithm: 1,
            digits: 1,
            type: 1,
            counter: 1,
          ),
        ],
      );
      expect(
        () => TotpService.parseMigrationUri(uri),
        throwsA(
          isA<TotpFormatException>().having(
            (e) => e.code,
            'code',
            TotpParseErrorCode.noTotpAccountsInMigration,
          ),
        ),
      );
    });
  });
}
