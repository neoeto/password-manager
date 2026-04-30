import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

enum PasswordStrength { weak, fair, strong, excellent }

class PasswordStrengthResult {
  const PasswordStrengthResult(this.score, this.label, this.issues);

  final int score;
  final String label;
  final List<String> issues;

  bool get isAcceptable => score >= 3;
}

PasswordStrengthResult evaluatePassword(String password) {
  final issues = <String>[];
  var score = 0;
  if (password.length >= 12) {
    score++;
  } else {
    issues.add('Use at least 12 characters.');
  }
  if (RegExp('[a-z]').hasMatch(password)) score++;
  if (RegExp('[A-Z]').hasMatch(password)) score++;
  if (RegExp(r'\d').hasMatch(password)) score++;
  if (RegExp(r'[^\w\s]').hasMatch(password)) score++;
  if (password.length >= 16) score++;
  if (!RegExp('[a-z]').hasMatch(password) ||
      !RegExp('[A-Z]').hasMatch(password) ||
      !RegExp(r'\d').hasMatch(password) ||
      !RegExp(r'[^\w\s]').hasMatch(password)) {
    issues.add('Use uppercase, lowercase, numbers, and symbols.');
  }
  final clamped = score.clamp(0, 5);
  final label = switch (clamped) {
    <= 1 => 'Weak',
    2 => 'Fair',
    3 || 4 => 'Strong',
    _ => 'Excellent',
  };
  return PasswordStrengthResult(clamped, label, issues);
}

class PasswordGeneratorOptions {
  const PasswordGeneratorOptions({
    this.length = 20,
    this.uppercase = true,
    this.lowercase = true,
    this.numbers = true,
    this.symbols = true,
  });

  final int length;
  final bool uppercase;
  final bool lowercase;
  final bool numbers;
  final bool symbols;

  PasswordGeneratorOptions copyWith({
    int? length,
    bool? uppercase,
    bool? lowercase,
    bool? numbers,
    bool? symbols,
  }) {
    return PasswordGeneratorOptions(
      length: length ?? this.length,
      uppercase: uppercase ?? this.uppercase,
      lowercase: lowercase ?? this.lowercase,
      numbers: numbers ?? this.numbers,
      symbols: symbols ?? this.symbols,
    );
  }
}

class PasswordGenerator {
  PasswordGenerator({Random? random}) : _random = random ?? Random.secure();

  final Random _random;
  static const _upper = 'ABCDEFGHJKLMNPQRSTUVWXYZ';
  static const _lower = 'abcdefghijkmnopqrstuvwxyz';
  static const _numbers = '23456789';
  static const _symbols = r'!@#$%^&*()-_=+[]{};:,.?';

  String generate(PasswordGeneratorOptions options) {
    final groups = <String>[
      if (options.uppercase) _upper,
      if (options.lowercase) _lower,
      if (options.numbers) _numbers,
      if (options.symbols) _symbols,
    ];
    if (groups.isEmpty) {
      throw ArgumentError('At least one character class must be selected.');
    }
    final length = options.length.clamp(groups.length, 64);
    final password = <String>[
      for (final group in groups) group[_random.nextInt(group.length)],
    ];
    final all = groups.join();
    while (password.length < length) {
      password.add(all[_random.nextInt(all.length)]);
    }
    password.shuffle(_random);
    return password.join();
  }
}

class EncryptedPayload {
  const EncryptedPayload({
    required this.nonce,
    required this.cipherText,
    required this.mac,
  });

  final String nonce;
  final String cipherText;
  final String mac;

  Map<String, Object?> toJson() => {
    'nonce': nonce,
    'cipherText': cipherText,
    'mac': mac,
  };
}

class VaultCryptoService {
  VaultCryptoService();

  static const kdfIterations = 600000;
  final _aes = AesGcm.with256bits();
  final _kdf = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: kdfIterations,
    bits: 256,
  );
  final _random = Random.secure();

  Uint8List randomBytes(int count) {
    return Uint8List.fromList(
      List<int>.generate(count, (_) => _random.nextInt(256)),
    );
  }

  Future<Uint8List> deriveKey(
    String password,
    Uint8List salt, {
    int? iterations,
  }) async {
    final kdf =
        iterations != null && iterations != kdfIterations
            ? Pbkdf2(
              macAlgorithm: Hmac.sha256(),
              iterations: iterations,
              bits: 256,
            )
            : _kdf;
    final key = await kdf.deriveKey(
      secretKey: SecretKey(utf8.encode(password)),
      nonce: salt,
    );
    return Uint8List.fromList(await key.extractBytes());
  }

  Future<EncryptedPayload> encryptJson(
    Map<String, Object?> data,
    Uint8List key,
  ) async {
    final nonce = randomBytes(12);
    final box = await _aes.encrypt(
      utf8.encode(jsonEncode(data)),
      secretKey: SecretKey(key),
      nonce: nonce,
    );
    return EncryptedPayload(
      nonce: base64Encode(nonce),
      cipherText: base64Encode(box.cipherText),
      mac: base64Encode(box.mac.bytes),
    );
  }

  Future<Map<String, Object?>> decryptJson(
    EncryptedPayload payload,
    Uint8List key,
  ) async {
    final clear = await _aes.decrypt(
      SecretBox(
        base64Decode(payload.cipherText),
        nonce: base64Decode(payload.nonce),
        mac: Mac(base64Decode(payload.mac)),
      ),
      secretKey: SecretKey(key),
    );
    return (jsonDecode(utf8.decode(clear)) as Map).cast<String, Object?>();
  }

  Future<EncryptedPayload> wrapDek(Uint8List dek, Uint8List kek) {
    return encryptJson({'dek': base64Encode(dek)}, kek);
  }

  Future<Uint8List> unwrapDek(EncryptedPayload payload, Uint8List kek) async {
    final data = await decryptJson(payload, kek);
    return Uint8List.fromList(base64Decode(data['dek'] as String));
  }
}
