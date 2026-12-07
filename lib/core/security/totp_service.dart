import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

enum TotpAlgorithm {
  sha1('SHA1', 'SHA-1'),
  sha256('SHA256', 'SHA-256'),
  sha512('SHA512', 'SHA-512');

  const TotpAlgorithm(this.wireName, this.displayName);

  final String wireName;
  final String displayName;

  static TotpAlgorithm? tryParse(String? raw) {
    if (raw == null) return null;
    final normalized = raw.trim().toUpperCase().replaceAll('-', '');
    return switch (normalized) {
      'SHA1' => TotpAlgorithm.sha1,
      'SHA256' => TotpAlgorithm.sha256,
      'SHA512' => TotpAlgorithm.sha512,
      _ => null,
    };
  }
}

enum TotpParseErrorCode {
  emptyInput,
  invalidBase32Secret,
  invalidUri,
  unsupportedHotp,
  unsupportedAlgorithm,
  invalidDigits,
  invalidPeriod,
  invalidMigrationPayload,
  noTotpAccountsInMigration,
}

class TotpFormatException implements Exception {
  const TotpFormatException(this.code, [this.detail]);

  final TotpParseErrorCode code;
  final String? detail;

  @override
  String toString() =>
      detail == null ? 'TotpFormatException(${code.name})' : 'TotpFormatException(${code.name}: $detail)';
}

class TotpConfig {
  const TotpConfig({
    required this.secret,
    this.algorithm = TotpAlgorithm.sha1,
    this.digits = 6,
    this.period = 30,
    this.issuer = '',
    this.account = '',
  });

  final String secret;
  final TotpAlgorithm algorithm;
  final int digits;
  final int period;
  final String issuer;
  final String account;

  TotpConfig copyWith({
    String? secret,
    TotpAlgorithm? algorithm,
    int? digits,
    int? period,
    String? issuer,
    String? account,
  }) {
    return TotpConfig(
      secret: secret ?? this.secret,
      algorithm: algorithm ?? this.algorithm,
      digits: digits ?? this.digits,
      period: period ?? this.period,
      issuer: issuer ?? this.issuer,
      account: account ?? this.account,
    );
  }

  /// Groups the Base32 secret into 4-character blocks for readable display.
  String get formattedSecret {
    final buffer = StringBuffer();
    for (var i = 0; i < secret.length; i += 4) {
      if (i > 0) buffer.write(' ');
      final end = (i + 4 < secret.length) ? i + 4 : secret.length;
      buffer.write(secret.substring(i, end));
    }
    return buffer.toString();
  }

  Map<String, Object?> toJson() => {
    'secret': secret,
    'algorithm': algorithm.wireName,
    'digits': digits,
    'period': period,
    'issuer': issuer,
    'account': account,
  };

  /// Deterministic canonical JSON map used for LAN sync content hashing.
  Map<String, Object?> toCanonicalJson() => {
    'account': account,
    'algorithm': algorithm.wireName,
    'digits': digits,
    'issuer': issuer,
    'period': period,
    'secret': secret,
  };

  factory TotpConfig.fromJson(Map<String, Object?> json) {
    final rawSecret = json['secret'] as String? ?? '';
    final normalizedSecret = TotpService.normalizeSecret(rawSecret);
    final algorithm =
        TotpAlgorithm.tryParse(json['algorithm'] as String?) ??
        TotpAlgorithm.sha1;
    final rawDigits = (json['digits'] as num?)?.toInt() ?? 6;
    final digits = (rawDigits == 6 || rawDigits == 8) ? rawDigits : 6;
    final rawPeriod = (json['period'] as num?)?.toInt() ?? 30;
    final period = (rawPeriod >= 5 && rawPeriod <= 300) ? rawPeriod : 30;
    return TotpConfig(
      secret: normalizedSecret,
      algorithm: algorithm,
      digits: digits,
      period: period,
      issuer: (json['issuer'] as String? ?? '').trim(),
      account: (json['account'] as String? ?? '').trim(),
    );
  }

  String toOtpAuthUri({String? fallbackIssuer, String? fallbackAccount}) {
    final effectiveIssuer = issuer.trim().isNotEmpty
        ? issuer.trim()
        : (fallbackIssuer ?? '').trim();
    final effectiveAccount = account.trim().isNotEmpty
        ? account.trim()
        : (fallbackAccount ?? '').trim();

    final label = switch ((
      effectiveIssuer.isNotEmpty,
      effectiveAccount.isNotEmpty,
    )) {
      (true, true) =>
        '${Uri.encodeComponent(effectiveIssuer)}:${Uri.encodeComponent(effectiveAccount)}',
      (true, false) => Uri.encodeComponent(effectiveIssuer),
      (false, true) => Uri.encodeComponent(effectiveAccount),
      (false, false) => 'Account',
    };

    final params = <String, String>{
      'secret': secret,
      if (effectiveIssuer.isNotEmpty) 'issuer': effectiveIssuer,
      'algorithm': algorithm.wireName,
      'digits': digits.toString(),
      'period': period.toString(),
    };
    final query = params.entries
        .map(
          (e) =>
              '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}',
        )
        .join('&');
    return 'otpauth://totp/$label?$query';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TotpConfig &&
        other.secret == secret &&
        other.algorithm == algorithm &&
        other.digits == digits &&
        other.period == period &&
        other.issuer == issuer &&
        other.account == account;
  }

  @override
  int get hashCode =>
      Object.hash(secret, algorithm, digits, period, issuer, account);
}

class ParsedOtpAccount {
  const ParsedOtpAccount({
    required this.config,
    required this.siteName,
    required this.username,
  });

  final TotpConfig config;
  final String siteName;
  final String username;
}

class OtpMigrationBatch {
  const OtpMigrationBatch({
    required this.accounts,
    this.skippedHotpCount = 0,
    this.skippedUnsupportedCount = 0,
    this.batchIndex = 0,
    this.batchSize = 1,
    this.batchId = 0,
  });

  final List<ParsedOtpAccount> accounts;
  final int skippedHotpCount;
  final int skippedUnsupportedCount;
  final int batchIndex;
  final int batchSize;
  final int batchId;
}

class TotpCodeSnapshot {
  const TotpCodeSnapshot({
    required this.code,
    required this.nextCode,
    required this.remainingSeconds,
    required this.period,
    required this.progress,
  });

  final String code;
  final String nextCode;
  final int remainingSeconds;
  final int period;
  final double progress;

  String get formattedCode => _formatGroupedCode(code);
  String get formattedNextCode => _formatGroupedCode(nextCode);

  static String _formatGroupedCode(String digits) {
    if (digits.length == 6) {
      return '${digits.substring(0, 3)} ${digits.substring(3)}';
    }
    if (digits.length == 8) {
      return '${digits.substring(0, 4)} ${digits.substring(4)}';
    }
    return digits;
  }
}

/// Pure-Dart RFC 6238 TOTP generator, Base32 codec, `otpauth://` parser,
/// and Google Authenticator `otpauth-migration://` Protobuf decoder.
class TotpService {
  TotpService._();

  static const _base32Alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
  static final RegExp _base32Pattern = RegExp(r'^[A-Z2-7]+$');

  static String normalizeSecret(String raw) {
    final cleaned = raw
        .replaceAll(RegExp(r'[\s-]+'), '')
        .toUpperCase()
        .replaceAll(RegExp(r'=+$'), '');
    if (cleaned.isEmpty) {
      throw const TotpFormatException(TotpParseErrorCode.invalidBase32Secret);
    }
    if (!_base32Pattern.hasMatch(cleaned)) {
      throw const TotpFormatException(TotpParseErrorCode.invalidBase32Secret);
    }
    // Decode once to verify bit-length validity (non-empty decoded bytes and no stray >=5-bit tail).
    base32Decode(cleaned);
    return cleaned;
  }

  static Uint8List base32Decode(String input) {
    final cleaned = input
        .replaceAll(RegExp(r'[\s-]+'), '')
        .toUpperCase()
        .replaceAll(RegExp(r'=+$'), '');
    if (cleaned.isEmpty || !_base32Pattern.hasMatch(cleaned)) {
      throw const TotpFormatException(TotpParseErrorCode.invalidBase32Secret);
    }

    final output = <int>[];
    var buffer = 0;
    var bitsLeft = 0;

    for (var i = 0; i < cleaned.length; i++) {
      final index = _base32Alphabet.indexOf(cleaned[i]);
      if (index < 0) {
        throw const TotpFormatException(TotpParseErrorCode.invalidBase32Secret);
      }
      buffer = (buffer << 5) | index;
      bitsLeft += 5;
      if (bitsLeft >= 8) {
        output.add((buffer >> (bitsLeft - 8)) & 0xff);
        bitsLeft -= 8;
        buffer &= (1 << bitsLeft) - 1;
      }
    }

    if (output.isEmpty || bitsLeft >= 5) {
      throw const TotpFormatException(TotpParseErrorCode.invalidBase32Secret);
    }
    return Uint8List.fromList(output);
  }

  static String base32Encode(Uint8List bytes) {
    if (bytes.isEmpty) {
      throw const TotpFormatException(TotpParseErrorCode.invalidBase32Secret);
    }
    final buffer = StringBuffer();
    var value = 0;
    var bits = 0;
    for (final byte in bytes) {
      value = (value << 8) | byte;
      bits += 8;
      while (bits >= 5) {
        buffer.write(_base32Alphabet[(value >> (bits - 5)) & 0x1f]);
        bits -= 5;
      }
    }
    if (bits > 0) {
      buffer.write(_base32Alphabet[(value << (5 - bits)) & 0x1f]);
    }
    return buffer.toString();
  }

  static String generateCode(
    TotpConfig config, {
    DateTime? now,
    int stepOffset = 0,
  }) {
    if (config.digits != 6 && config.digits != 8) {
      throw const TotpFormatException(TotpParseErrorCode.invalidDigits);
    }
    if (config.period < 5 || config.period > 300) {
      throw const TotpFormatException(TotpParseErrorCode.invalidPeriod);
    }

    final keyBytes = base32Decode(config.secret);
    final timestampMs = (now ?? DateTime.now().toUtc()).millisecondsSinceEpoch;
    final unixSeconds = timestampMs ~/ 1000;
    final counter = (unixSeconds ~/ config.period) + stepOffset;

    final counterBytes = Uint8List(8);
    var v = counter;
    for (var i = 7; i >= 0; i--) {
      counterBytes[i] = v & 0xff;
      v >>= 8;
    }

    final hash = switch (config.algorithm) {
      TotpAlgorithm.sha1 => sha1,
      TotpAlgorithm.sha256 => sha256,
      TotpAlgorithm.sha512 => sha512,
    };
    final digest = Hmac(hash, keyBytes).convert(counterBytes).bytes;
    final offset = digest.last & 0x0f;
    final binary =
        ((digest[offset] & 0x7f) << 24) |
        ((digest[offset + 1] & 0xff) << 16) |
        ((digest[offset + 2] & 0xff) << 8) |
        (digest[offset + 3] & 0xff);

    var mod = 1;
    for (var i = 0; i < config.digits; i++) {
      mod *= 10;
    }
    final otp = binary % mod;
    return otp.toString().padLeft(config.digits, '0');
  }

  static TotpCodeSnapshot currentSnapshot(TotpConfig config, {DateTime? now}) {
    final utcNow = (now ?? DateTime.now()).toUtc();
    final unixSeconds = utcNow.millisecondsSinceEpoch ~/ 1000;
    final elapsed = unixSeconds % config.period;
    final remaining = config.period - elapsed;
    return TotpCodeSnapshot(
      code: generateCode(config, now: utcNow),
      nextCode: generateCode(config, now: utcNow, stepOffset: 1),
      remainingSeconds: remaining,
      period: config.period,
      progress: (remaining / config.period).clamp(0.0, 1.0),
    );
  }

  static ParsedOtpAccount parseOtpAuthUri(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      throw const TotpFormatException(TotpParseErrorCode.emptyInput);
    }

    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.scheme.toLowerCase() != 'otpauth') {
      throw const TotpFormatException(TotpParseErrorCode.invalidUri);
    }

    final type = uri.host.toLowerCase();
    if (type == 'hotp') {
      throw const TotpFormatException(TotpParseErrorCode.unsupportedHotp);
    }
    if (type != 'totp') {
      throw const TotpFormatException(TotpParseErrorCode.invalidUri);
    }

    final params = <String, String>{
      for (final entry in uri.queryParameters.entries)
        entry.key.toLowerCase(): entry.value,
    };

    final rawSecret = params['secret'] ?? '';
    final secret = normalizeSecret(rawSecret);

    var algorithm = TotpAlgorithm.sha1;
    final rawAlgo = params['algorithm'];
    if (rawAlgo != null && rawAlgo.trim().isNotEmpty) {
      final parsedAlgo = TotpAlgorithm.tryParse(rawAlgo);
      if (parsedAlgo == null) {
        throw TotpFormatException(
          TotpParseErrorCode.unsupportedAlgorithm,
          rawAlgo,
        );
      }
      algorithm = parsedAlgo;
    }

    var digits = 6;
    final rawDigits = params['digits'];
    if (rawDigits != null && rawDigits.trim().isNotEmpty) {
      final parsedDigits = int.tryParse(rawDigits.trim());
      if (parsedDigits != 6 && parsedDigits != 8) {
        throw TotpFormatException(TotpParseErrorCode.invalidDigits, rawDigits);
      }
      digits = parsedDigits!;
    }

    var period = 30;
    final rawPeriod = params['period'];
    if (rawPeriod != null && rawPeriod.trim().isNotEmpty) {
      final parsedPeriod = int.tryParse(rawPeriod.trim());
      if (parsedPeriod == null || parsedPeriod < 5 || parsedPeriod > 300) {
        throw TotpFormatException(TotpParseErrorCode.invalidPeriod, rawPeriod);
      }
      period = parsedPeriod;
    }

    final decodedLabel = _decodeOtpLabel(uri);
    final split = _splitIssuerAndAccount(
      label: decodedLabel,
      explicitIssuer: params['issuer'] ?? '',
    );

    final config = TotpConfig(
      secret: secret,
      algorithm: algorithm,
      digits: digits,
      period: period,
      issuer: split.issuer,
      account: split.account,
    );

    final siteName = split.issuer.isNotEmpty
        ? split.issuer
        : (split.account.isNotEmpty ? split.account : '2FA');
    return ParsedOtpAccount(
      config: config,
      siteName: siteName,
      username: split.account,
    );
  }

  static OtpMigrationBatch parseMigrationUri(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      throw const TotpFormatException(TotpParseErrorCode.emptyInput);
    }

    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.scheme.toLowerCase() != 'otpauth-migration') {
      throw const TotpFormatException(TotpParseErrorCode.invalidMigrationPayload);
    }

    final rawData = uri.queryParameters['data'];
    if (rawData == null || rawData.trim().isEmpty) {
      throw const TotpFormatException(TotpParseErrorCode.invalidMigrationPayload);
    }

    final Uint8List bytes;
    try {
      // Query decoding turns unescaped '+' into spaces; restore '+' and URL-safe variants.
      final normalizedB64 = base64.normalize(
        rawData.trim().replaceAll(' ', '+').replaceAll('-', '+').replaceAll('_', '/'),
      );
      bytes = Uint8List.fromList(base64Decode(normalizedB64));
    } catch (_) {
      throw const TotpFormatException(TotpParseErrorCode.invalidMigrationPayload);
    }

    if (bytes.isEmpty) {
      throw const TotpFormatException(TotpParseErrorCode.invalidMigrationPayload);
    }

    final reader = _ProtoReader(bytes);
    final accounts = <ParsedOtpAccount>[];
    var skippedHotp = 0;
    var skippedUnsupported = 0;
    var batchIndex = 0;
    var batchSize = 1;
    var batchId = 0;

    while (!reader.isAtEnd) {
      final tag = reader.readVarint();
      final fieldNumber = tag >> 3;
      final wireType = tag & 0x07;

      switch (fieldNumber) {
        case 1:
          if (wireType != 2) {
            throw const TotpFormatException(
              TotpParseErrorCode.invalidMigrationPayload,
            );
          }
          final paramBytes = reader.readBytes();
          final parsedParam = _parseMigrationOtpParameters(paramBytes);
          if (parsedParam.account != null) {
            accounts.add(parsedParam.account!);
          } else if (parsedParam.isHotp) {
            skippedHotp++;
          } else {
            skippedUnsupported++;
          }
        case 2:
          if (wireType != 0) {
            throw const TotpFormatException(
              TotpParseErrorCode.invalidMigrationPayload,
            );
          }
          reader.readVarint(); // version
        case 3:
          if (wireType != 0) {
            throw const TotpFormatException(
              TotpParseErrorCode.invalidMigrationPayload,
            );
          }
          batchSize = reader.readVarint();
        case 4:
          if (wireType != 0) {
            throw const TotpFormatException(
              TotpParseErrorCode.invalidMigrationPayload,
            );
          }
          batchIndex = reader.readVarint();
        case 5:
          if (wireType != 0) {
            throw const TotpFormatException(
              TotpParseErrorCode.invalidMigrationPayload,
            );
          }
          batchId = reader.readVarint();
        default:
          reader.skipField(wireType);
      }
    }

    if (accounts.isEmpty) {
      throw const TotpFormatException(
        TotpParseErrorCode.noTotpAccountsInMigration,
      );
    }

    return OtpMigrationBatch(
      accounts: accounts,
      skippedHotpCount: skippedHotp,
      skippedUnsupportedCount: skippedUnsupported,
      batchIndex: batchIndex,
      batchSize: batchSize < 1 ? 1 : batchSize,
      batchId: batchId,
    );
  }

  /// Parses user input or scanned QR payload:
  /// - `otpauth-migration://...` -> [OtpMigrationBatch]
  /// - `otpauth://...` -> [ParsedOtpAccount]
  /// - Raw Base32 secret -> [ParsedOtpAccount] with default SHA-1 / 6 digits / 30s
  static ({ParsedOtpAccount? single, OtpMigrationBatch? batch}) parseAnyInput(
    String raw,
  ) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      throw const TotpFormatException(TotpParseErrorCode.emptyInput);
    }
    final lower = trimmed.toLowerCase();
    if (lower.startsWith('otpauth-migration://')) {
      return (single: null, batch: parseMigrationUri(trimmed));
    }
    if (lower.startsWith('otpauth://')) {
      return (single: parseOtpAuthUri(trimmed), batch: null);
    }
    final secret = normalizeSecret(trimmed);
    return (
      single: ParsedOtpAccount(
        config: TotpConfig(secret: secret),
        siteName: '',
        username: '',
      ),
      batch: null,
    );
  }

  static String _decodeOtpLabel(Uri uri) {
    final path = uri.path;
    if (path.isEmpty) return '';
    final trimmed = path.startsWith('/') ? path.substring(1) : path;
    try {
      return Uri.decodeComponent(trimmed);
    } on ArgumentError {
      throw const TotpFormatException(TotpParseErrorCode.invalidUri);
    }
  }

  static ({String issuer, String account}) _splitIssuerAndAccount({
    required String label,
    required String explicitIssuer,
  }) {
    final trimmedIssuer = explicitIssuer.trim();
    final trimmedLabel = label.trim();
    final colonIndex = trimmedLabel.indexOf(':');

    if (colonIndex >= 0) {
      final labelIssuer = trimmedLabel.substring(0, colonIndex).trim();
      final labelAccount = trimmedLabel.substring(colonIndex + 1).trim();
      return (
        issuer: trimmedIssuer.isNotEmpty ? trimmedIssuer : labelIssuer,
        account: labelAccount,
      );
    }

    return (issuer: trimmedIssuer, account: trimmedLabel);
  }

  static ({ParsedOtpAccount? account, bool isHotp}) _parseMigrationOtpParameters(
    Uint8List bytes,
  ) {
    final reader = _ProtoReader(bytes);
    Uint8List? secretBytes;
    var name = '';
    var issuer = '';
    var algorithmCode = 1;
    var digitsCode = 1;
    var typeCode = 2;

    while (!reader.isAtEnd) {
      final tag = reader.readVarint();
      final fieldNumber = tag >> 3;
      final wireType = tag & 0x07;

      switch (fieldNumber) {
        case 1:
          if (wireType != 2) {
            throw const TotpFormatException(
              TotpParseErrorCode.invalidMigrationPayload,
            );
          }
          secretBytes = reader.readBytes();
        case 2:
          if (wireType != 2) {
            throw const TotpFormatException(
              TotpParseErrorCode.invalidMigrationPayload,
            );
          }
          name = utf8.decode(reader.readBytes(), allowMalformed: true);
        case 3:
          if (wireType != 2) {
            throw const TotpFormatException(
              TotpParseErrorCode.invalidMigrationPayload,
            );
          }
          issuer = utf8.decode(reader.readBytes(), allowMalformed: true);
        case 4:
          if (wireType != 0) {
            throw const TotpFormatException(
              TotpParseErrorCode.invalidMigrationPayload,
            );
          }
          algorithmCode = reader.readVarint();
        case 5:
          if (wireType != 0) {
            throw const TotpFormatException(
              TotpParseErrorCode.invalidMigrationPayload,
            );
          }
          digitsCode = reader.readVarint();
        case 6:
          if (wireType != 0) {
            throw const TotpFormatException(
              TotpParseErrorCode.invalidMigrationPayload,
            );
          }
          typeCode = reader.readVarint();
        case 7:
          if (wireType != 0) {
            throw const TotpFormatException(
              TotpParseErrorCode.invalidMigrationPayload,
            );
          }
          reader.readVarint(); // counter
        default:
          reader.skipField(wireType);
      }
    }

    if (typeCode == 1) {
      return (account: null, isHotp: true);
    }
    if (typeCode != 0 && typeCode != 2) {
      return (account: null, isHotp: false);
    }

    final algorithm = switch (algorithmCode) {
      0 || 1 => TotpAlgorithm.sha1,
      2 => TotpAlgorithm.sha256,
      3 => TotpAlgorithm.sha512,
      _ => null,
    };
    if (algorithm == null) {
      return (account: null, isHotp: false);
    }

    final digits = switch (digitsCode) {
      0 || 1 => 6,
      2 => 8,
      _ => null,
    };
    if (digits == null) {
      return (account: null, isHotp: false);
    }

    if (secretBytes == null || secretBytes.isEmpty) {
      return (account: null, isHotp: false);
    }

    final secret = base32Encode(secretBytes);
    final split = _splitIssuerAndAccount(label: name, explicitIssuer: issuer);
    final config = TotpConfig(
      secret: secret,
      algorithm: algorithm,
      digits: digits,
      period: 30,
      issuer: split.issuer,
      account: split.account,
    );
    final siteName = split.issuer.isNotEmpty
        ? split.issuer
        : (split.account.isNotEmpty ? split.account : '2FA');

    return (
      account: ParsedOtpAccount(
        config: config,
        siteName: siteName,
        username: split.account,
      ),
      isHotp: false,
    );
  }
}

class _ProtoReader {
  _ProtoReader(this._bytes);

  final Uint8List _bytes;
  var _offset = 0;

  bool get isAtEnd => _offset >= _bytes.length;

  int readVarint() {
    var result = 0;
    var shift = 0;
    for (var i = 0; i < 10; i++) {
      if (_offset >= _bytes.length) {
        throw const TotpFormatException(
          TotpParseErrorCode.invalidMigrationPayload,
        );
      }
      final byte = _bytes[_offset++];
      result |= (byte & 0x7f) << shift;
      if ((byte & 0x80) == 0) {
        return result;
      }
      shift += 7;
    }
    throw const TotpFormatException(TotpParseErrorCode.invalidMigrationPayload);
  }

  Uint8List readBytes() {
    final length = readVarint();
    if (length < 0 || _offset + length > _bytes.length) {
      throw const TotpFormatException(
        TotpParseErrorCode.invalidMigrationPayload,
      );
    }
    final slice = Uint8List.sublistView(_bytes, _offset, _offset + length);
    _offset += length;
    return slice;
  }

  void skipField(int wireType) {
    switch (wireType) {
      case 0:
        readVarint();
      case 1:
        _skipBytes(8);
      case 2:
        final length = readVarint();
        _skipBytes(length);
      case 5:
        _skipBytes(4);
      default:
        throw const TotpFormatException(
          TotpParseErrorCode.invalidMigrationPayload,
        );
    }
  }

  void _skipBytes(int count) {
    if (count < 0 || _offset + count > _bytes.length) {
      throw const TotpFormatException(
        TotpParseErrorCode.invalidMigrationPayload,
      );
    }
    _offset += count;
  }
}
