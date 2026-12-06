import 'dart:convert';
import 'dart:io';

import '../security/password_tools.dart';

/// 保险库明文引导头（`vault_header.json`）。
///
/// 仅包含派生 KEK 所需的公开 KDF 参数、由 KEK 包裹的 DEK / DB 密钥密文，
/// 以及解锁前界面所需的非敏感偏好（生物识别开关、自动锁定秒数）。
/// 不包含任何站点名称、账号、密码或未加密密钥材料。
class VaultHeader {
  const VaultHeader({
    required this.schemaVersion,
    required this.kdf,
    required this.kdfIterations,
    required this.kdfSalt,
    required this.wrappedDek,
    required this.wrappedDbKey,
    required this.biometricEnabled,
    required this.autoLockSeconds,
    required this.createdAt,
  });

  static const currentSchemaVersion = 2;

  final int schemaVersion;
  final String kdf;
  final int kdfIterations;
  final String kdfSalt;
  final EncryptedPayload wrappedDek;
  final EncryptedPayload wrappedDbKey;
  final bool biometricEnabled;
  final int autoLockSeconds;
  final String createdAt;

  VaultHeader copyWith({
    int? schemaVersion,
    String? kdf,
    int? kdfIterations,
    String? kdfSalt,
    EncryptedPayload? wrappedDek,
    EncryptedPayload? wrappedDbKey,
    bool? biometricEnabled,
    int? autoLockSeconds,
    String? createdAt,
  }) {
    return VaultHeader(
      schemaVersion: schemaVersion ?? this.schemaVersion,
      kdf: kdf ?? this.kdf,
      kdfIterations: kdfIterations ?? this.kdfIterations,
      kdfSalt: kdfSalt ?? this.kdfSalt,
      wrappedDek: wrappedDek ?? this.wrappedDek,
      wrappedDbKey: wrappedDbKey ?? this.wrappedDbKey,
      biometricEnabled: biometricEnabled ?? this.biometricEnabled,
      autoLockSeconds: autoLockSeconds ?? this.autoLockSeconds,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, Object?> toJson() => {
    'schema_version': schemaVersion,
    'kdf': kdf,
    'kdf_iterations': kdfIterations,
    'kdf_salt': kdfSalt,
    'wrapped_dek': wrappedDek.toJson(),
    'wrapped_db_key': wrappedDbKey.toJson(),
    'biometric_enabled': biometricEnabled,
    'auto_lock_seconds': autoLockSeconds,
    'created_at': createdAt,
  };

  factory VaultHeader.fromJson(Map<String, Object?> json) {
    final dekMap = (json['wrapped_dek'] as Map).cast<String, Object?>();
    final dbKeyMap = (json['wrapped_db_key'] as Map).cast<String, Object?>();
    return VaultHeader(
      schemaVersion: (json['schema_version'] as num?)?.toInt() ?? 2,
      kdf: json['kdf'] as String? ?? 'PBKDF2-HMAC-SHA256',
      kdfIterations:
          (json['kdf_iterations'] as num?)?.toInt() ??
          VaultCryptoService.kdfIterations,
      kdfSalt: json['kdf_salt'] as String,
      wrappedDek: EncryptedPayload(
        nonce: dekMap['nonce'] as String,
        cipherText: dekMap['cipherText'] as String,
        mac: dekMap['mac'] as String,
      ),
      wrappedDbKey: EncryptedPayload(
        nonce: dbKeyMap['nonce'] as String,
        cipherText: dbKeyMap['cipherText'] as String,
        mac: dbKeyMap['mac'] as String,
      ),
      biometricEnabled: json['biometric_enabled'] as bool? ?? false,
      autoLockSeconds: (json['auto_lock_seconds'] as num?)?.toInt() ?? 300,
      createdAt: json['created_at'] as String? ?? '',
    );
  }
}

/// 管理 `vault_header.json` 的原子读写与删除。
class VaultHeaderStore {
  VaultHeaderStore({required Future<String> Function() headerPathProvider})
    : _headerPathProvider = headerPathProvider;

  final Future<String> Function() _headerPathProvider;

  Future<bool> exists() async {
    final path = await _headerPathProvider();
    return File(path).existsSync();
  }

  Future<VaultHeader?> read() async {
    final path = await _headerPathProvider();
    final file = File(path);
    if (!file.existsSync()) return null;
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is! Map) {
      throw const FormatException('Invalid vault header format');
    }
    return VaultHeader.fromJson(decoded.cast<String, Object?>());
  }

  Future<void> write(VaultHeader header) async {
    final path = await _headerPathProvider();
    final file = File(path);
    await file.parent.create(recursive: true);

    final tmpFile = File('$path.tmp');
    final encoded = const JsonEncoder.withIndent('  ').convert(header.toJson());
    await tmpFile.writeAsString(encoded, flush: true);
    await tmpFile.rename(path);
  }

  Future<void> delete() async {
    final path = await _headerPathProvider();
    for (final candidate in [File(path), File('$path.tmp')]) {
      if (candidate.existsSync()) {
        await candidate.delete();
      }
    }
  }
}
