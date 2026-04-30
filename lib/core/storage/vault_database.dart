import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:sqflite_sqlcipher/sqflite.dart';

import '../security/biometric_key_store.dart';

class VaultDatabase {
  VaultDatabase({Database? database, VaultSecretStorage? secretStorage})
    : _injected = database,
      _secretStorage = secretStorage;

  final Database? _injected;
  final VaultSecretStorage? _secretStorage;
  Database? _db;

  static const _dbEncryptionKeyId = 'vault_db_encryption_key';

  Future<Database> get database async {
    if (_injected != null) return _injected;
    if (_db != null) return _db!;

    final dbPath = p.join(await getDatabasesPath(), 'secure_vault.db');
    final storage = _secretStorage;

    if (storage == null) {
      _db = await openDatabase(dbPath, version: 1, onCreate: _create);
      return _db!;
    }

    var dbKey = await storage.read(
      key: _dbEncryptionKeyId,
      scope: VaultSecretScope.standard,
    );

    if (dbKey == null) {
      dbKey = _generateHexKey();
      if (File(dbPath).existsSync()) {
        await _migrateToEncrypted(dbPath, dbKey);
      }
      await storage.write(
        key: _dbEncryptionKeyId,
        value: dbKey,
        scope: VaultSecretScope.standard,
      );
    }

    _db = await openDatabase(
      dbPath,
      password: dbKey,
      version: 1,
      onCreate: _create,
    );
    return _db!;
  }

  static String _generateHexKey() {
    final random = Random.secure();
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  Future<void> _migrateToEncrypted(String dbPath, String password) async {
    final oldDb = await openDatabase(dbPath);
    final tables = await oldDb.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' "
      "AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'android_%'",
    );

    if (tables.isEmpty) {
      await oldDb.close();
      await deleteDatabase(dbPath);
      return;
    }

    final data = <String, List<Map<String, Object?>>>{};
    for (final table in tables) {
      final name = table['name'] as String;
      data[name] = await oldDb.query(name);
    }
    await oldDb.close();
    await deleteDatabase(dbPath);

    final newDb = await openDatabase(
      dbPath,
      password: password,
      version: 1,
      onCreate: _create,
    );
    final batch = newDb.batch();
    for (final entry in data.entries) {
      for (final row in entry.value) {
        batch.insert(entry.key, row);
      }
    }
    await batch.commit(noResult: true);
    await newDb.close();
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
