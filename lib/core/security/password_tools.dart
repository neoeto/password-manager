import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

enum PasswordStrength { weak, fair, strong, excellent }

/// 密码强度评估结果
class PasswordStrengthResult {
  const PasswordStrengthResult(this.score, this.label, this.issues);

  final int score;
  final String label;
  final List<String> issues;

  /// 评分 >= 3 时认为密码强度可接受，允许创建保险库
  bool get isAcceptable => score >= 3;
}

/// 评估密码强度，返回 0-5 分及改进建议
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

/// 密码生成器：使用加密安全随机数生成指定规则的随机密码
class PasswordGenerator {
  PasswordGenerator({Random? random}) : _random = random ?? Random.secure();

  final Random _random;
  // 移除了易混淆字符（I/l/O/0/1）
  static const _upper = 'ABCDEFGHJKLMNPQRSTUVWXYZ';
  static const _lower = 'abcdefghijkmnopqrstuvwxyz';
  static const _numbers = '23456789';
  static const _symbols = r'!@#$%^&*()-_=+[]{};:,.?';

  /// 生成密码：先确保每个启用的字符类至少出现一次，再随机填充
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

/// 加密载荷：包含 AES-GCM 加密后的 nonce、密文和 MAC（均为 base64）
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

/// 保险库加密服务：负责密钥派生 (KDF)、AES-GCM 加解密、DEK 包裹/解包
class VaultCryptoService {
  VaultCryptoService();

  /// PBKDF2 迭代次数，符合 OWASP 2023 对 SHA-256 的推荐值
  static const kdfIterations = 600000;
  final _aes = AesGcm.with256bits();
  final _kdf = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: kdfIterations,
    bits: 256,
  );
  final _random = Random.secure();

  /// 生成指定长度的加密安全随机字节
  Uint8List randomBytes(int count) {
    return Uint8List.fromList(
      List<int>.generate(count, (_) => _random.nextInt(256)),
    );
  }

  /// 使用 PBKDF2-HMAC-SHA256 从主密码和盐值派生 256-bit KEK
  Future<Uint8List> deriveKey(
    String password,
    Uint8List salt, {
    int iterations = kdfIterations,
  }) async {
    final kdf = iterations == kdfIterations
        ? _kdf
        : Pbkdf2(
            macAlgorithm: Hmac.sha256(),
            iterations: iterations,
            bits: 256,
          );
    final key = await kdf.deriveKey(
      secretKey: SecretKey(utf8.encode(password)),
      nonce: salt,
    );
    return Uint8List.fromList(await key.extractBytes());
  }

  /// 将 JSON 数据加密：序列化 → AES-256-GCM 加密，每次生成随机 12 字节 nonce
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

  /// 将加密载荷解密为 JSON：AES-256-GCM 解密 → 反序列化，MAC 校验失败会抛异常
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

  /// 用 KEK 包裹 DEK：将 DEK 作为 JSON 值加密存储
  Future<EncryptedPayload> wrapDek(Uint8List dek, Uint8List kek) {
    return encryptJson({'dek': base64Encode(dek)}, kek);
  }

  /// 用 KEK 解包 DEK：解密并提取 DEK 明文，密码错误时 MAC 校验失败
  Future<Uint8List> unwrapDek(EncryptedPayload payload, Uint8List kek) async {
    final data = await decryptJson(payload, kek);
    return Uint8List.fromList(base64Decode(data['dek'] as String));
  }

  /// 用 KEK 包裹 SQLCipher 数据库加密密钥（独立随机 Nonce）
  Future<EncryptedPayload> wrapDbKey(String dbKeyHex, Uint8List kek) {
    return encryptJson({'dbKey': dbKeyHex}, kek);
  }

  /// 用 KEK 解包 SQLCipher 数据库加密密钥，密码错误时 MAC 校验失败
  Future<String> unwrapDbKey(EncryptedPayload payload, Uint8List kek) async {
    final data = await decryptJson(payload, kek);
    final dbKey = data['dbKey'] as String?;
    if (dbKey == null || dbKey.isEmpty) {
      throw const FormatException('Missing dbKey in wrapped payload');
    }
    return dbKey;
  }
}
