import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common/sqflite.dart';
import 'package:sqflite_sqlcipher/sqflite.dart' as sqlcipher;

import '../security/biometric_key_store.dart';

/// 保险库数据库：使用 SQLCipher 加密的 SQLite 数据库。
///
/// v2 安全架构下，数据库加密密钥由主密码派生的 KEK 包裹并存于 `vault_header.json`
/// （iOS/Android 开启生物识别时额外以硬件生物识别保护存于 Keychain/Keystore），
/// 解锁前数据库处于关闭状态，解锁后通过 [openWithKey] 打开，锁定时立即 [close]。
class VaultDatabase {
  VaultDatabase({
    Database? database,
    VaultSecretStorage? secretStorage,
    @visibleForTesting bool? isWindowsOverride,
    @visibleForTesting
    Future<Directory> Function()? windowsSupportDirectoryProvider,
    @visibleForTesting Future<String> Function()? legacyDatabasesPathProvider,
    @visibleForTesting
    Future<Database> Function(String path, String dbKey)? customDatabaseOpener,
    @visibleForTesting
    Future<void> Function(Database db, String newDbKey)? customRekeyHandler,
  }) : _injected = database,
       _secretStorage = secretStorage,
       _isWindowsOverride = isWindowsOverride,
       _windowsSupportDirectoryProvider = windowsSupportDirectoryProvider,
       _legacyDatabasesPathProvider = legacyDatabasesPathProvider,
       _customDatabaseOpener = customDatabaseOpener,
       _customRekeyHandler = customRekeyHandler;

  final Database? _injected;
  final VaultSecretStorage? _secretStorage;
  final bool? _isWindowsOverride;
  final Future<Directory> Function()? _windowsSupportDirectoryProvider;
  final Future<String> Function()? _legacyDatabasesPathProvider;
  final Future<Database> Function(String path, String dbKey)?
  _customDatabaseOpener;
  final Future<void> Function(Database db, String newDbKey)?
  _customRekeyHandler;

  Database? _db;
  String? _activeDbKey;

  /// 数据库与引导头文件名
  static const databaseFileName = 'secure_vault.db';
  static const headerFileName = 'vault_header.json';
  static const _sqliteCompanionSuffixes = ['-wal', '-shm', '-journal'];

  /// 旧版数据库加密密钥在安全存储中的标识（仅用于老版本一次性迁移与清理）
  static const legacyDbEncryptionKeyId = 'vault_db_encryption_key';

  bool get _isWindows => _isWindowsOverride ?? Platform.isWindows;

  /// 是否处于测试注入数据库模式（直接操作注入实例，不管理磁盘文件生命周期）
  bool get isInjected => _injected != null;

  /// 数据库是否已打开
  bool get isOpen => _injected != null || _db != null;

  /// 当前打开数据库所使用的加密密钥（锁定或注入模式时为 null）
  String? get activeDbKey => _activeDbKey;

  /// 解析当前平台下保险库数据库文件路径。
  ///
  /// Windows 下 `sqflite_common_ffi` 的 `getDatabasesPath()` 默认指向当前工作目录的
  /// `.dart_tool/sqflite_common_ffi/databases`，易随启动目录漂移且缺少用户目录隔离。
  /// 因此在 Windows 上显式存放在 `getApplicationSupportDirectory()/databases/`，
  /// 并在首次升级时安全迁移旧路径下的数据库及其 companion 文件。
  @visibleForTesting
  Future<String> resolveDatabasePath() async {
    if (!_isWindows) {
      final dbDir = await (_legacyDatabasesPathProvider ?? getDatabasesPath)();
      return p.join(dbDir, databaseFileName);
    }

    final supportDir = await (_windowsSupportDirectoryProvider ??
        getApplicationSupportDirectory)();
    final targetDir = Directory(p.join(supportDir.path, 'databases'));
    await targetDir.create(recursive: true);
    final targetPath = p.join(targetDir.path, databaseFileName);

    await _migrateLegacyWindowsDatabaseIfNeeded(
      targetPath,
      supportDirPath: supportDir.path,
    );
    return targetPath;
  }

  /// 解析 `vault_header.json` 的存放路径（与 `secure_vault.db` 位于同一目录）
  Future<String> resolveHeaderPath() async {
    final dbPath = await resolveDatabasePath();
    return p.join(p.dirname(dbPath), headerFileName);
  }

  /// 检查磁盘上是否存在数据库文件（不触发创建）
  Future<bool> hasDatabaseFile() async {
    if (_injected != null) return true;
    final dbPath = await resolveDatabasePath();
    return File(dbPath).existsSync();
  }

  /// 读取旧版本保存在系统安全存储 / macOS 旧文件中的数据库密钥（仅用于一次性迁移）
  Future<String?> readLegacyStoredKey() async {
    final storage = _secretStorage;
    if (storage == null) return null;
    return storage.read(
      key: legacyDbEncryptionKeyId,
      scope: VaultSecretScope.standard,
    );
  }

  /// 删除旧版本保存在安全存储 / macOS 旧文件中的数据库密钥
  Future<void> deleteLegacyStoredKey() async {
    final storage = _secretStorage;
    if (storage == null) return;
    try {
      await storage.delete(
        key: legacyDbEncryptionKeyId,
        scope: VaultSecretScope.standard,
      );
    } catch (_) {
      // 忽略旧键不存在或存储不可用时的清理异常
    }
  }

  Future<void> _migrateLegacyWindowsDatabaseIfNeeded(
    String targetPath, {
    required String supportDirPath,
  }) async {
    final targetFile = File(targetPath);
    if (targetFile.existsSync()) return;

    final candidateDirs = <String>[
      if (p.basename(supportDirPath).toLowerCase() != 'password_manager')
        p.join(p.dirname(supportDirPath), 'password_manager', 'databases'),
    ];
    try {
      candidateDirs.add(await (_legacyDatabasesPathProvider ?? getDatabasesPath)());
    } catch (_) {}

    final canonicalTarget = p.canonicalize(targetPath);
    String? legacyDir;
    String? legacyPath;
    for (final candidateDir in candidateDirs) {
      final candidatePath = p.join(candidateDir, databaseFileName);
      if (p.canonicalize(candidatePath) == canonicalTarget) continue;
      if (File(candidatePath).existsSync()) {
        legacyDir = candidateDir;
        legacyPath = candidatePath;
        break;
      }
    }
    if (legacyDir == null || legacyPath == null) return;

    final legacyFile = File(legacyPath);
    final migratingFile = File('$targetPath.migrating');
    final targetHeaderPath = p.join(p.dirname(targetPath), headerFileName);
    final migratingHeaderFile = File('$targetHeaderPath.migrating');
    final legacyHeaderFile = File(p.join(legacyDir, headerFileName));
    var migratedHeader = false;

    try {
      await legacyFile.copy(migratingFile.path);
      if (migratingFile.lengthSync() != legacyFile.lengthSync()) {
        throw const FileSystemException('Migrated database size mismatch');
      }
      await migratingFile.rename(targetPath);

      for (final suffix in _sqliteCompanionSuffixes) {
        final legacyCompanion = File('$legacyPath$suffix');
        if (legacyCompanion.existsSync()) {
          await legacyCompanion.copy('$targetPath$suffix');
        }
      }

      if (legacyHeaderFile.existsSync() &&
          !File(targetHeaderPath).existsSync()) {
        await legacyHeaderFile.copy(migratingHeaderFile.path);
        if (migratingHeaderFile.lengthSync() != legacyHeaderFile.lengthSync()) {
          throw const FileSystemException('Migrated vault header size mismatch');
        }
        await migratingHeaderFile.rename(targetHeaderPath);
        migratedHeader = true;
      }
    } catch (_) {
      for (final tempFile in [migratingFile, migratingHeaderFile]) {
        try {
          if (tempFile.existsSync()) {
            await tempFile.delete();
          }
        } catch (_) {}
      }
      rethrow;
    }

    // 迁移校验完成后清理旧目录下的敏感数据库及引导头文件
    for (final pathToRemove in [
      legacyPath,
      for (final suffix in _sqliteCompanionSuffixes) '$legacyPath$suffix',
      if (migratedHeader) legacyHeaderFile.path,
    ]) {
      try {
        final f = File(pathToRemove);
        if (f.existsSync()) {
          await f.delete();
        }
      } catch (_) {
        // 忽略只读或占用导致的旧文件删除失败，避免阻断正常启动
      }
    }
  }

  /// 使用调用方提供的 SQLCipher 密钥打开数据库。
  /// 该密钥不落盘到普通安全存储，仅驻留于本次解锁会话内存中。
  Future<Database> openWithKey(String dbKey) async {
    if (_injected != null) return _injected;
    if (_db != null) {
      if (_activeDbKey == dbKey) return _db!;
      await close();
    }

    final dbPath = await resolveDatabasePath();
    await Directory(p.dirname(dbPath)).create(recursive: true);

    if (_customDatabaseOpener != null) {
      _db = await _customDatabaseOpener(dbPath, dbKey);
      _activeDbKey = dbKey;
      return _db!;
    }

    if (_isWindows) {
      // On Windows, sqflite_sqlcipher's MethodChannel-based factory doesn't
      // exist. We use the global databaseFactory (set to FFI in main.dart)
      // and handle SQLCipher encryption via onConfigure + PRAGMA key.
      final escapedKey = dbKey.replaceAll("'", "''");
      _db = await databaseFactory.openDatabase(
        dbPath,
        options: sqlcipher.SqlCipherOpenDatabaseOptions(
          version: 2,
          onCreate: createSchema,
          onUpgrade: upgradeSchema,
          onConfigure: (db) async {
            await db.execute("PRAGMA key = '$escapedKey'");
          },
          readOnly: false,
          singleInstance: true,
        ),
      );
    } else {
      _db = await sqlcipher.openDatabase(
        dbPath,
        password: dbKey,
        version: 2,
        onCreate: createSchema,
        onUpgrade: upgradeSchema,
      );
    }
    _activeDbKey = dbKey;
    return _db!;
  }

  /// 使用旧版安全存储中的 `vault_db_encryption_key` 打开历史数据库（仅供升级迁移）
  Future<Database> openLegacy() async {
    if (_injected != null) return _injected;
    final legacyKey = await readLegacyStoredKey();
    if (legacyKey == null || legacyKey.isEmpty) {
      throw StateError('Legacy database encryption key not found.');
    }
    return openWithKey(legacyKey);
  }

  /// 通过 SQLCipher `PRAGMA rekey` 将当前打开的数据库原子重加密为新密钥
  Future<void> rekey(String newDbKey) async {
    if (_injected != null) return;
    final db = _db;
    if (db == null) {
      throw StateError('Cannot rekey a closed VaultDatabase.');
    }
    if (_customRekeyHandler != null) {
      await _customRekeyHandler(db, newDbKey);
    } else {
      final escapedKey = newDbKey.replaceAll("'", "''");
      await db.execute("PRAGMA rekey = '$escapedKey'");
    }
    _activeDbKey = newDbKey;
  }

  /// 关闭数据库连接并清除内存中的活跃数据库密钥（测试注入实例除外）
  Future<void> close() async {
    _activeDbKey = null;
    if (_injected != null) return;
    final db = _db;
    _db = null;
    if (db != null) {
      await db.close();
    }
  }

  /// 获取当前已解锁并打开的数据库实例；未解锁前拒绝隐式打开。
  Future<Database> get database async {
    if (_injected != null) return _injected;
    if (_db != null) return _db!;
    throw StateError(
      'VaultDatabase is locked. Unlock the vault via openWithKey() first.',
    );
  }

  /// 生成 256-bit 随机十六进制密钥，用于 SQLCipher 数据库加密
  static String generateHexKey() {
    final random = Random.secure();
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  static Future<void> createSchema(Database db, int version) async {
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
    await _createSyncTables(db);
  }

  static Future<void> upgradeSchema(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2) {
      await _createSyncTables(db);
    }
  }

  static Future<void> _createSyncTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_tombstones(
        entry_id TEXT PRIMARY KEY,
        deleted_at_ms INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_peers(
        device_id TEXT PRIMARY KEY,
        device_name TEXT NOT NULL,
        platform TEXT NOT NULL,
        public_key TEXT NOT NULL,
        last_host TEXT,
        last_port INTEGER,
        last_sync_at_ms INTEGER NOT NULL DEFAULT 0,
        trusted_at_ms INTEGER NOT NULL
      )
    ''');
  }

  Future<void> clearAll() async {
    final db = await database;
    await db.delete('encrypted_entries');
    await db.delete('vault_metadata');
    await db.delete('app_settings');
    await db.delete('generator_preferences');
    await db.delete('sync_tombstones');
    await db.delete('sync_peers');
  }

  /// 彻底删除本地保险库文件（包括数据库、SQLite 伴随文件及 `vault_header.json`）。
  /// 在保险库锁定状态下也可安全重置，无需先解密数据库。
  Future<void> deleteVaultFiles() async {
    if (_injected != null) {
      await clearAll();
      return;
    }
    await close();
    final dbPath = await resolveDatabasePath();
    final headerPath = p.join(p.dirname(dbPath), headerFileName);
    for (final pathToDelete in [
      dbPath,
      for (final suffix in _sqliteCompanionSuffixes) '$dbPath$suffix',
      headerPath,
      '$headerPath.tmp',
    ]) {
      final f = File(pathToDelete);
      if (f.existsSync()) {
        await f.delete();
      }
    }
  }
}
