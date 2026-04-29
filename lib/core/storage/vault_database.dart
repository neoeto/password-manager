import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class VaultDatabase {
  VaultDatabase({Database? database}) : _injected = database;

  final Database? _injected;
  Database? _db;

  Future<Database> get database async {
    if (_injected != null) return _injected;
    if (_db != null) return _db!;
    final path = p.join(await getDatabasesPath(), 'secure_vault.db');
    _db = await openDatabase(path, version: 1, onCreate: _create);
    return _db!;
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
