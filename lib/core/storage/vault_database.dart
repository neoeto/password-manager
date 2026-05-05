import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:sqflite_common/sqflite.dart';
import 'package:sqflite_sqlcipher/sqflite.dart' as sqlcipher;

import '../security/biometric_key_store.dart';

/// 保险库数据库：使用 SQLCipher 加密的 SQLite 数据库
/// 数据库加密密钥由系统安全存储管理（iOS Keychain / Android EncryptedSharedPreferences）
class VaultDatabase {
  VaultDatabase({Database? database, VaultSecretStorage? secretStorage})
    : _injected = database,
      _secretStorage = secretStorage;

  final Database? _injected;
  final VaultSecretStorage? _secretStorage;
  Database? _db;

  /// 数据库加密密钥在安全存储中的标识
  static const _dbEncryptionKeyId = 'vault_db_encryption_key';

  /// 获取数据库实例，首次调用时初始化 SQLCipher 加密
  Future<Database> get database async {
    if (_injected != null) return _injected;
    if (_db != null) return _db!;

    final dbPath = p.join(await getDatabasesPath(), 'secure_vault.db');
    final storage = _secretStorage;

    // 无安全存储（测试环境）时不加密
    if (storage == null) {
      _db = await openDatabase(dbPath, version: 1, onCreate: _create);
      return _db!;
    }

    var dbKey = await storage.read(
      key: _dbEncryptionKeyId,
      scope: VaultSecretScope.standard,
    );

    // 首次启动时生成随机数据库加密密钥并存入安全存储
    if (dbKey == null) {
      dbKey = _generateHexKey();
      await storage.write(
        key: _dbEncryptionKeyId,
        value: dbKey,
        scope: VaultSecretScope.standard,
      );
    }

    if (Platform.isWindows) {
      // On Windows, sqflite_sqlcipher's MethodChannel-based factory doesn't
      // exist. We use the global databaseFactory (set to FFI in main.dart)
      // and handle SQLCipher encryption via onConfigure + PRAGMA key.
      _db = await databaseFactory.openDatabase(
        dbPath,
        options: sqlcipher.SqlCipherOpenDatabaseOptions(
          version: 1,
          onCreate: _create,
          onConfigure: (db) async {
            await db.execute("PRAGMA key = '$dbKey'");
          },
          readOnly: false,
          singleInstance: true,
        ),
      );
    } else {
      _db = await sqlcipher.openDatabase(
        dbPath,
        password: dbKey,
        version: 1,
        onCreate: _create,
      );
    }
    return _db!;
  }

  /// 生成 256-bit 随机十六进制密钥，用于 SQLCipher 数据库加密
  static String _generateHexKey() {
    final random = Random.secure();
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  Future<void> _create(Database db, int version) async {
    await db.execute('''
      CREATE TABLE vault_metadata(
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE encrypted_entries(
        id TEXT PRIMARY KEY,
        site_name TEXT NOT NULL,
        normalized_site_name TEXT NOT NULL,
        category TEXT NOT NULL,
        is_favorite INTEGER NOT NULL DEFAULT 0,
        strength_score INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        nonce TEXT NOT NULL,
        cipher_text TEXT NOT NULL,
        mac TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE app_settings(
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE generator_preferences(
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_entries_search ON encrypted_entries(normalized_site_name)',
    );
  }

  Future<void> clearAll() async {
    final db = await database;
    await db.delete('encrypted_entries');
    await db.delete('vault_metadata');
    await db.delete('app_settings');
    await db.delete('generator_preferences');
  }
}
