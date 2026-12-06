import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:password_manager/core/security/biometric_key_store.dart';
import 'package:password_manager/core/security/password_tools.dart';
import 'package:password_manager/core/storage/vault_database.dart';
import 'package:password_manager/core/sync/lan_sync_discovery.dart';
import 'package:password_manager/core/sync/lan_sync_models.dart';
import 'package:password_manager/core/sync/lan_sync_service.dart';
import 'package:password_manager/features/entries/data/vault_repository.dart';
import 'package:password_manager/features/entries/domain/vault_entry.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _InMemorySecretStorage implements VaultSecretStorage {
  final Map<String, String> _values = {};

  @override
  Future<void> delete({
    required String key,
    required VaultSecretScope scope,
  }) async {
    _values.remove('${scope.name}:$key');
  }

  @override
  Future<String?> read({
    required String key,
    required VaultSecretScope scope,
    String? promptTitle,
  }) async {
    return _values['${scope.name}:$key'];
  }

  @override
  Future<void> write({
    required String key,
    required String value,
    required VaultSecretScope scope,
    String? promptTitle,
  }) async {
    _values['${scope.name}:$key'] = value;
  }
}

Future<({VaultRepository repo, Uint8List dek, Database db})> _createTempVault(
  String dbPath,
  String masterPassword,
) async {
  final db = await databaseFactoryFfi.openDatabase(
    dbPath,
    options: OpenDatabaseOptions(
      version: 2,
      onCreate: VaultDatabase.createSchema,
      onUpgrade: VaultDatabase.upgradeSchema,
      singleInstance: false,
    ),
  );
  final storage = _InMemorySecretStorage();
  final repo = VaultRepository(
    database: VaultDatabase(database: db, secretStorage: storage),
    secretStorage: storage,
  );
  final dek = await repo.createVault(masterPassword);
  return (repo: repo, dek: dek, db: db);
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('VaultDatabase v1 upgrades cleanly to v2 preserving existing entries', () async {
    final tmpDir = Directory.systemTemp.createTempSync('neopass_upgrade_');
    addTearDown(() => tmpDir.deleteSync(recursive: true));
    final dbPath = p.join(tmpDir.path, 'v1.db');

    final v1Db = await databaseFactoryFfi.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 1,
        singleInstance: false,
        onCreate: (db, version) async {
          await db.execute(
            'CREATE TABLE vault_metadata(key TEXT PRIMARY KEY, value TEXT NOT NULL)',
          );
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
          await db.execute(
            'CREATE TABLE app_settings(key TEXT PRIMARY KEY, value TEXT NOT NULL)',
          );
          await db.execute(
            'CREATE TABLE generator_preferences(key TEXT PRIMARY KEY, value TEXT NOT NULL)',
          );
        },
      ),
    );
    final crypto = VaultCryptoService();
    final dek = crypto.randomBytes(32);
    final payload = await crypto.encryptJson({
      'username': 'alice',
      'password': 'Old!Password123',
      'website': 'https://example.com',
      'notes': 'note',
    }, dek);
    await v1Db.insert('encrypted_entries', {
      'id': 'legacy-1',
      'site_name': 'Example',
      'normalized_site_name': 'example',
      'category': 'General',
      'is_favorite': 0,
      'strength_score': 4,
      'created_at': '2025-01-01T00:00:00.000Z',
      'updated_at': '2025-01-01T00:00:00.000Z',
      'nonce': payload.nonce,
      'cipher_text': payload.cipherText,
      'mac': payload.mac,
    });
    await v1Db.close();

    // Reopen at v2
    final v2Db = await databaseFactoryFfi.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 2,
        singleInstance: false,
        onCreate: VaultDatabase.createSchema,
        onUpgrade: VaultDatabase.upgradeSchema,
      ),
    );
    addTearDown(v2Db.close);

    final repo = VaultRepository(
      database: VaultDatabase(database: v2Db),
      secretStorage: _InMemorySecretStorage(),
    );
    final entries = await repo.entries(dek);
    expect(entries.length, 1);
    expect(entries.single.siteName, 'Example');
    expect(entries.single.password, 'Old!Password123');

    await repo.deleteEntry('legacy-1');
    final tombstones = await repo.tombstones();
    expect(tombstones.map((t) => t.entryId), ['legacy-1']);
  });

  test('E2E LAN sync over TCP loopback with different DEKs, pairing, conflict, and always-prompt approval', () async {
    final tmpDir = Directory.systemTemp.createTempSync('neopass_e2e_');
    addTearDown(() => tmpDir.deleteSync(recursive: true));

    final vaultA = await _createTempVault(
      p.join(tmpDir.path, 'a.db'),
      'VaultA!StrongPass123',
    );
    final vaultB = await _createTempVault(
      p.join(tmpDir.path, 'b.db'),
      'VaultB!DifferentPass456',
    );
    addTearDown(() async {
      await vaultA.db.close();
      await vaultB.db.close();
    });

    expect(vaultA.dek, isNot(vaultB.dek));

    final now = DateTime.now().toUtc();
    final tEarlier = now.subtract(const Duration(minutes: 20));
    final tLater = now.subtract(const Duration(minutes: 10));

    // Seed Device A
    await vaultA.repo.saveEntry(
      VaultEntry(
        id: 'only-a',
        siteName: 'GitHub',
        username: 'devA',
        password: 'GitHub!Password1',
        website: 'https://github.com',
        notes: 'work',
        category: 'Work',
        isFavorite: true,
        strengthScore: 4,
        createdAt: tEarlier,
        updatedAt: tEarlier,
      ),
      vaultA.dek,
      preserveUpdatedAt: true,
    );
    await vaultA.repo.saveEntry(
      VaultEntry(
        id: 'shared-conflict',
        siteName: 'Bank',
        username: 'neo',
        password: 'Bank!PasswordA',
        website: 'https://bank.example',
        notes: 'A version',
        category: 'Finance',
        isFavorite: false,
        strengthScore: 4,
        createdAt: tEarlier,
        updatedAt: tEarlier,
      ),
      vaultA.dek,
      preserveUpdatedAt: true,
    );
    await vaultA.repo.saveEntry(
      VaultEntry(
        id: 'dup-z',
        siteName: 'Cloudflare',
        username: 'neo',
        password: 'Same!Password1',
        website: 'https://dash.cloudflare.com',
        notes: '',
        category: 'Work',
        isFavorite: false,
        strengthScore: 4,
        createdAt: tEarlier,
        updatedAt: tEarlier,
      ),
      vaultA.dek,
      preserveUpdatedAt: true,
    );
    await vaultA.repo.saveEntry(
      VaultEntry(
        id: 'diff-dup-a',
        siteName: 'Notion',
        username: 'neo',
        password: 'Notion!PasswordA',
        website: 'https://notion.so',
        notes: '',
        category: 'General',
        isFavorite: false,
        strengthScore: 4,
        createdAt: tEarlier,
        updatedAt: tEarlier,
      ),
      vaultA.dek,
      preserveUpdatedAt: true,
    );

    // Seed Device B
    await vaultB.repo.saveEntry(
      VaultEntry(
        id: 'only-b',
        siteName: 'Gmail',
        username: 'devB',
        password: 'Gmail!Password2',
        website: 'https://mail.google.com',
        notes: 'personal',
        category: 'Personal',
        isFavorite: false,
        strengthScore: 4,
        createdAt: tEarlier,
        updatedAt: tEarlier,
      ),
      vaultB.dek,
      preserveUpdatedAt: true,
    );
    await vaultB.repo.saveEntry(
      VaultEntry(
        id: 'shared-conflict',
        siteName: 'Bank',
        username: 'neo',
        password: 'Bank!PasswordB',
        website: 'https://bank.example',
        notes: 'B version',
        category: 'Finance',
        isFavorite: false,
        strengthScore: 4,
        createdAt: tEarlier,
        updatedAt: tLater,
      ),
      vaultB.dek,
      preserveUpdatedAt: true,
    );
    await vaultB.repo.saveEntry(
      VaultEntry(
        id: 'dup-a',
        siteName: 'Cloudflare',
        username: 'neo',
        password: 'Same!Password1',
        website: 'https://dash.cloudflare.com',
        notes: '',
        category: 'Work',
        isFavorite: false,
        strengthScore: 4,
        createdAt: tEarlier,
        updatedAt: tEarlier,
      ),
      vaultB.dek,
      preserveUpdatedAt: true,
    );
    await vaultB.repo.saveEntry(
      VaultEntry(
        id: 'diff-dup-b',
        siteName: 'Notion',
        username: 'neo',
        password: 'Notion!PasswordB',
        website: 'https://notion.so',
        notes: '',
        category: 'General',
        isFavorite: false,
        strengthScore: 4,
        createdAt: tEarlier,
        updatedAt: tLater,
      ),
      vaultB.dek,
      preserveUpdatedAt: true,
    );

    final serviceA = LanSyncService(
      store: vaultA.repo,
      discovery: LanSyncDiscovery(discoveryPort: 0),
      preferredPort: 0,
    );
    final serviceB = LanSyncService(
      store: vaultB.repo,
      discovery: LanSyncDiscovery(discoveryPort: 0),
      preferredPort: 0,
    );
    addTearDown(() async {
      await serviceA.dispose();
      await serviceB.dispose();
    });

    final serverApprovals = <SyncApprovalRequest>[];
    SyncSummary? serverSummary;

    await serviceB.start(
      dek: vaultB.dek,
      dekProvider: () => vaultB.dek,
      onIncomingApproval: (req) async {
        serverApprovals.add(req);
        return true;
      },
      onIncomingSyncCompleted: (s) => serverSummary = s,
    );
    final portB = serviceB.listenPort!;

    // 1st sync: untrusted pairing
    final clientVerifications = <SyncApprovalRequest>[];
    final summary1 = await serviceA.syncWithPeer(
      host: '127.0.0.1',
      port: portB,
      dek: vaultA.dek,
      onVerifyPairing: (req) async {
        clientVerifications.add(req);
        return true;
      },
      onConfirmPreview: (preview) async {
        expect(preview.conflicts.length, 2);
        return [
          for (final c in preview.conflicts)
            if (c.reason == SyncConflictReason.concurrentEdit)
              SyncResolution(
                localEntryId: c.localEntry.id,
                remoteEntryId: c.remoteEntry.id,
                choice: SyncConflictChoice.keepBoth,
              )
            else
              SyncResolution(
                localEntryId: c.localEntry.id,
                remoteEntryId: c.remoteEntry.id,
                choice: SyncConflictChoice.keepRemote,
              ),
        ];
      },
    );

    expect(clientVerifications.length, 1);
    expect(serverApprovals.length, 1);
    expect(clientVerifications.single.isTrusted, isFalse);
    expect(serverApprovals.single.isTrusted, isFalse);
    expect(
      clientVerifications.single.sasCode,
      serverApprovals.single.sasCode,
    );
    expect(summary1.conflictsResolved, 2);
    expect(serverSummary, isNotNull);

    // Both vaults should now hold identical entry IDs and contents!
    var entriesA = await vaultA.repo.entries(vaultA.dek);
    var entriesB = await vaultB.repo.entries(vaultB.dek);
    expect(
      entriesA.map((e) => e.id).toSet(),
      entriesB.map((e) => e.id).toSet(),
    );
    // GitHub + Gmail + 2 Bank copies + 1 unified Cloudflare + 1 Notion (B) = 6 entries
    expect(entriesA.length, 6);
    expect(entriesA.any((e) => e.id == 'dup-a'), isTrue);
    expect(entriesA.any((e) => e.id == 'dup-z'), isFalse);
    expect(entriesA.any((e) => e.id == 'diff-dup-b'), isTrue);
    expect(entriesA.any((e) => e.id == 'diff-dup-a'), isFalse);

    // 2nd sync (trusted): edit on A, delete on B -> server STILL prompts approval!
    final githubA = entriesA.firstWhere((e) => e.id == 'only-a');
    await vaultA.repo.saveEntry(
      githubA.copyWith(password: 'GitHub!Rotated99'),
      vaultA.dek,
    );
    await vaultB.repo.deleteEntry('only-b');

    await serviceA.syncWithPeer(
      host: '127.0.0.1',
      port: portB,
      dek: vaultA.dek,
      onVerifyPairing: (req) async {
        clientVerifications.add(req);
        return true;
      },
      onConfirmPreview: (preview) async {
        expect(preview.conflicts, isEmpty);
        expect(preview.localDeletes, 1);
        expect(preview.remoteUpdates, 1);
        return const [];
      },
    );

    // Client skipped pairing dialog, server ALWAYS prompted!
    expect(clientVerifications.length, 1);
    expect(serverApprovals.length, 2);
    expect(serverApprovals.last.isTrusted, isTrue);

    entriesA = await vaultA.repo.entries(vaultA.dek);
    entriesB = await vaultB.repo.entries(vaultB.dek);
    expect(entriesA.length, 5);
    expect(entriesB.length, 5);
    expect(entriesA.any((e) => e.id == 'only-b'), isFalse);
    expect(entriesB.any((e) => e.id == 'only-b'), isFalse);
    expect(
      entriesB.firstWhere((e) => e.id == 'only-a').password,
      'GitHub!Rotated99',
    );
  });

  test('server rejection aborts cleanly without modifying either vault', () async {
    final tmpDir = Directory.systemTemp.createTempSync('neopass_reject_');
    addTearDown(() => tmpDir.deleteSync(recursive: true));

    final vaultA = await _createTempVault(
      p.join(tmpDir.path, 'a.db'),
      'VaultA!StrongPass123',
    );
    final vaultB = await _createTempVault(
      p.join(tmpDir.path, 'b.db'),
      'VaultB!DifferentPass456',
    );
    addTearDown(() async {
      await vaultA.db.close();
      await vaultB.db.close();
    });

    await vaultA.repo.saveEntry(
      VaultEntry(
        id: 'a1',
        siteName: 'SiteA',
        username: 'u',
        password: 'p',
        website: '',
        notes: '',
        category: 'General',
        isFavorite: false,
        strengthScore: 3,
        createdAt: DateTime.now().toUtc(),
        updatedAt: DateTime.now().toUtc(),
      ),
      vaultA.dek,
    );

    final serviceA = LanSyncService(
      store: vaultA.repo,
      discovery: LanSyncDiscovery(discoveryPort: 0),
      preferredPort: 0,
    );
    final serviceB = LanSyncService(
      store: vaultB.repo,
      discovery: LanSyncDiscovery(discoveryPort: 0),
      preferredPort: 0,
    );
    addTearDown(() async {
      await serviceA.dispose();
      await serviceB.dispose();
    });

    await serviceB.start(
      dek: vaultB.dek,
      dekProvider: () => vaultB.dek,
      onIncomingApproval: (_) async => false,
    );

    await expectLater(
      () => serviceA.syncWithPeer(
        host: '127.0.0.1',
        port: serviceB.listenPort!,
        dek: vaultA.dek,
        onVerifyPairing: (_) async => true,
        onConfirmPreview: (_) async => const [],
      ),
      throwsA(
        isA<LanSyncException>().having(
          (e) => e.code,
          'code',
          LanSyncErrorCode.rejectedByPeer,
        ),
      ),
    );

    expect((await vaultA.repo.entries(vaultA.dek)).length, 1);
    expect((await vaultB.repo.entries(vaultB.dek)).length, 0);
  });
}
