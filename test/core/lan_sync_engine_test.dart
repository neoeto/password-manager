import 'package:password_manager/core/security/totp_service.dart';
import 'package:password_manager/core/sync/lan_sync_engine.dart';
import 'package:password_manager/core/sync/lan_sync_models.dart';
import 'package:password_manager/features/entries/domain/vault_entry.dart';
import 'package:test/test.dart';

VaultEntry _entry({
  required String id,
  required String siteName,
  String username = 'user',
  String password = 'Secret!Password1',
  String website = 'https://example.com',
  String notes = '',
  String category = 'General',
  bool isFavorite = false,
  int updatedAtMs = 1000,
}) {
  final ts = DateTime.fromMillisecondsSinceEpoch(updatedAtMs, isUtc: true);
  return VaultEntry(
    id: id,
    siteName: siteName,
    username: username,
    password: password,
    website: website,
    notes: notes,
    category: category,
    isFavorite: isFavorite,
    strengthScore: 4,
    createdAt: DateTime.fromMillisecondsSinceEpoch(500, isUtc: true),
    updatedAt: ts,
  );
}

Map<String, VaultEntry> _applyToMap(
  Map<String, VaultEntry> initial,
  SyncApplyPlan plan,
) {
  final next = Map<String, VaultEntry>.from(initial);
  for (final id in plan.replaceIdsWithoutTombstone) {
    next.remove(id);
  }
  for (final del in plan.deletions) {
    next.remove(del.entryId);
  }
  for (final e in plan.upserts) {
    next[e.id] = e;
  }
  return next;
}

Future<void> _assertConverged({
  required Map<String, VaultEntry> localMap,
  required Map<String, VaultEntry> remoteMap,
  List<SyncTombstone> localTombstones = const [],
  List<SyncTombstone> remoteTombstones = const [],
  int lastSyncAtMs = 0,
  List<SyncResolution> Function(SyncPreview preview)? resolve,
  int syncTimestampMs = 5000,
}) async {
  const engine = LanSyncEngine();
  final localManifest = await buildSyncManifest(
    entries: localMap.values.toList(),
    tombstones: localTombstones,
    lastSyncAtMs: lastSyncAtMs,
    nowUtcMs: 4000,
  );
  final remoteManifest = await buildSyncManifest(
    entries: remoteMap.values.toList(),
    tombstones: remoteTombstones,
    lastSyncAtMs: lastSyncAtMs,
    nowUtcMs: 4000,
  );

  final clientDiff = engine.computeManifestDiff(
    local: localManifest,
    remote: remoteManifest,
  );
  final serverDiff = engine.computeManifestDiff(
    local: remoteManifest,
    remote: localManifest,
  );

  final clientPulled = {
    for (final id in clientDiff.diff.pullIds) id: remoteMap[id]!,
  };
  final serverPulled = {
    for (final id in serverDiff.diff.pullIds) id: localMap[id]!,
  };

  final preview = engine.buildSyncPreview(
    localManifest: localManifest,
    remoteManifest: remoteManifest,
    diffResult: clientDiff,
    localEntriesById: localMap,
    remoteEntriesById: clientPulled,
  );

  final resolutions = resolve?.call(preview) ?? const <SyncResolution>[];

  final clientPlan = engine.buildLocalApplyPlan(
    isInitiator: true,
    diffResult: clientDiff,
    localEntriesById: localMap,
    remoteEntriesById: clientPulled,
    resolutions: resolutions,
    syncTimestampMs: syncTimestampMs,
  );
  final serverPlan = engine.buildLocalApplyPlan(
    isInitiator: false,
    diffResult: serverDiff,
    localEntriesById: remoteMap,
    remoteEntriesById: serverPulled,
    resolutions: resolutions.map((r) => r.flippedForPeer()).toList(),
    syncTimestampMs: syncTimestampMs,
  );

  final finalLocal = _applyToMap(localMap, clientPlan);
  final finalRemote = _applyToMap(remoteMap, serverPlan);

  expect(finalLocal.keys.toSet(), finalRemote.keys.toSet());
  for (final id in finalLocal.keys) {
    expect(
      entriesHaveSameContent(finalLocal[id]!, finalRemote[id]!),
      isTrue,
      reason: 'Content mismatch for entry $id',
    );
  }
}

void main() {
  test('bidirectional add, single-side edit win, and skip unchanged', () async {
    final onlyOnA = _entry(id: 'a1', siteName: 'GitHub', updatedAtMs: 1200);
    final onlyOnB = _entry(id: 'b1', siteName: 'Gmail', updatedAtMs: 1300);
    final unchangedA = _entry(
      id: 'u1',
      siteName: 'Reddit',
      updatedAtMs: 900,
    );
    final unchangedB = _entry(
      id: 'u1',
      siteName: 'Reddit',
      updatedAtMs: 950,
    );
    final editedOnBA = _entry(
      id: 'e1',
      siteName: 'Linear',
      password: 'old',
      updatedAtMs: 900,
    );
    final editedOnBB = _entry(
      id: 'e1',
      siteName: 'Linear',
      password: 'new',
      updatedAtMs: 1500,
    );

    final localMap = {
      onlyOnA.id: onlyOnA,
      unchangedA.id: unchangedA,
      editedOnBA.id: editedOnBA,
    };
    final remoteMap = {
      onlyOnB.id: onlyOnB,
      unchangedB.id: unchangedB,
      editedOnBB.id: editedOnBB,
    };

    const engine = LanSyncEngine();
    final lm = await buildSyncManifest(
      entries: localMap.values.toList(),
      tombstones: const [],
      lastSyncAtMs: 1000,
      nowUtcMs: 2000,
    );
    final rm = await buildSyncManifest(
      entries: remoteMap.values.toList(),
      tombstones: const [],
      lastSyncAtMs: 1000,
      nowUtcMs: 2000,
    );
    final diff = engine.computeManifestDiff(local: lm, remote: rm);
    expect(diff.diff.pullIds, {'b1', 'e1'});
    expect(diff.diff.pushIds, {'a1'});
    expect(diff.diff.conflictIds, isEmpty);

    await _assertConverged(
      localMap: localMap,
      remoteMap: remoteMap,
      lastSyncAtMs: 1000,
    );
  });

  test('tombstone deletes older entry, newer edit beats older tombstone', () async {
    final deletedOnB = _entry(
      id: 'd1',
      siteName: 'OldSite',
      updatedAtMs: 1200,
    );
    final recreatedOnA = _entry(
      id: 'r1',
      siteName: 'RevivedSite',
      updatedAtMs: 2500,
    );

    final localMap = {deletedOnB.id: deletedOnB, recreatedOnA.id: recreatedOnA};
    final remoteMap = <String, VaultEntry>{};

    final remoteTombstones = [
      const SyncTombstone(entryId: 'd1', deletedAtMs: 1500),
      const SyncTombstone(entryId: 'r1', deletedAtMs: 2000),
    ];

    const engine = LanSyncEngine();
    final lm = await buildSyncManifest(
      entries: localMap.values.toList(),
      tombstones: const [],
      lastSyncAtMs: 1000,
      nowUtcMs: 3000,
    );
    final rm = await buildSyncManifest(
      entries: const [],
      tombstones: remoteTombstones,
      lastSyncAtMs: 1000,
      nowUtcMs: 3000,
    );
    final diff = engine.computeManifestDiff(local: lm, remote: rm);
    expect(diff.diff.localDeletes.map((t) => t.entryId), ['d1']);
    expect(diff.diff.pushIds, {'r1'});

    await _assertConverged(
      localMap: localMap,
      remoteMap: remoteMap,
      remoteTombstones: remoteTombstones,
      lastSyncAtMs: 1000,
    );
  });

  test('concurrent edit conflict converges under keepLocal, keepRemote, keepBoth', () async {
    final localMap = {
      'c1': _entry(
        id: 'c1',
        siteName: 'Bank',
        password: 'local-password',
        updatedAtMs: 2000,
      ),
    };
    final remoteMap = {
      'c1': _entry(
        id: 'c1',
        siteName: 'Bank',
        password: 'remote-password',
        updatedAtMs: 2500,
      ),
    };

    for (final choice in SyncConflictChoice.values) {
      await _assertConverged(
        localMap: localMap,
        remoteMap: remoteMap,
        lastSyncAtMs: 1000,
        resolve: (preview) {
          expect(preview.conflicts.length, 1);
          expect(
            preview.conflicts.single.reason,
            SyncConflictReason.concurrentEdit,
          );
          final c = preview.conflicts.single;
          return [
            SyncResolution(
              localEntryId: c.localEntry.id,
              remoteEntryId: c.remoteEntry.id,
              choice: choice,
              cloneId: choice == SyncConflictChoice.keepBoth ? 'c1-clone' : null,
            ),
          ];
        },
      );
    }
  });

  test('first-sync cross-device identical duplicate unifies UUID automatically', () async {
    final localMap = {
      'uuid-z': _entry(
        id: 'uuid-z',
        siteName: 'GitLab',
        username: 'neo',
        password: 'SamePassword!1',
        updatedAtMs: 1200,
      ),
    };
    final remoteMap = {
      'uuid-a': _entry(
        id: 'uuid-a',
        siteName: 'GitLab',
        username: 'neo',
        password: 'SamePassword!1',
        updatedAtMs: 1300,
      ),
    };

    const engine = LanSyncEngine();
    final lm = await buildSyncManifest(
      entries: localMap.values.toList(),
      tombstones: const [],
      lastSyncAtMs: 0,
      nowUtcMs: 2000,
    );
    final rm = await buildSyncManifest(
      entries: remoteMap.values.toList(),
      tombstones: const [],
      lastSyncAtMs: 0,
      nowUtcMs: 2000,
    );
    final diff = engine.computeManifestDiff(local: lm, remote: rm);
    expect(diff.unifications.length, 1);
    expect(diff.unifications.single.winnerId, 'uuid-a');
    expect(diff.unifications.single.loserId, 'uuid-z');
    expect(diff.diff.duplicateAccountPairs, isEmpty);

    await _assertConverged(
      localMap: localMap,
      remoteMap: remoteMap,
      lastSyncAtMs: 0,
    );
  });

  test('first-sync duplicate account with differing content prompts conflict and converges', () async {
    final localMap = {
      'uuid-1': _entry(
        id: 'uuid-1',
        siteName: 'Notion',
        username: 'neo@example.com',
        password: 'LocalPassword!1',
        updatedAtMs: 1200,
      ),
    };
    final remoteMap = {
      'uuid-2': _entry(
        id: 'uuid-2',
        siteName: 'Notion',
        username: 'neo@example.com',
        password: 'RemotePassword!2',
        updatedAtMs: 1300,
      ),
    };

    for (final choice in SyncConflictChoice.values) {
      await _assertConverged(
        localMap: localMap,
        remoteMap: remoteMap,
        lastSyncAtMs: 0,
        resolve: (preview) {
          expect(preview.conflicts.length, 1);
          expect(
            preview.conflicts.single.reason,
            SyncConflictReason.duplicateAccountDifferentContent,
          );
          final c = preview.conflicts.single;
          return [
            SyncResolution(
              localEntryId: c.localEntry.id,
              remoteEntryId: c.remoteEntry.id,
              choice: choice,
            ),
          ];
        },
      );
    }
  });

  test('clock skew warning triggers only above 5 minutes', () async {
    const engine = LanSyncEngine();
    final lm = await buildSyncManifest(
      entries: const [],
      tombstones: const [],
      lastSyncAtMs: 0,
      nowUtcMs: 1000000,
    );
    final rmOk = await buildSyncManifest(
      entries: const [],
      tombstones: const [],
      lastSyncAtMs: 0,
      nowUtcMs: 1000000 + 4 * 60 * 1000,
    );
    final rmWarn = await buildSyncManifest(
      entries: const [],
      tombstones: const [],
      lastSyncAtMs: 0,
      nowUtcMs: 1000000 + 6 * 60 * 1000,
    );

    final previewOk = engine.buildSyncPreview(
      localManifest: lm,
      remoteManifest: rmOk,
      diffResult: engine.computeManifestDiff(local: lm, remote: rmOk),
      localEntriesById: const {},
      remoteEntriesById: const {},
    );
    final previewWarn = engine.buildSyncPreview(
      localManifest: lm,
      remoteManifest: rmWarn,
      diffResult: engine.computeManifestDiff(local: lm, remote: rmWarn),
      localEntriesById: const {},
      remoteEntriesById: const {},
    );

    expect(previewOk.hasClockSkewWarning, isFalse);
    expect(previewWarn.hasClockSkewWarning, isTrue);
  });

  test('LAN sync preserves TOTP config and keeps legacy contentHash identical when totp is null', () async {
    final withoutTotp = _entry(id: 't0', siteName: 'PlainSite', updatedAtMs: 1000);
    const totp = TotpConfig(
      secret: 'JBSWY3DPEHPK3PXP',
      algorithm: TotpAlgorithm.sha256,
      digits: 8,
      period: 60,
      issuer: 'GitHub',
      account: 'alice',
    );
    final withTotp = withoutTotp.copyWith(totp: totp);

    final hashA = await computeEntryContentHash(withoutTotp);
    final hashB = await computeEntryContentHash(withTotp);
    expect(hashA, isNot(hashB));
    expect(entriesHaveSameContent(withoutTotp, withTotp), isFalse);

    final roundTrip = vaultEntryFromSyncJson(vaultEntryToSyncJson(withTotp));
    expect(roundTrip.totp, totp);
    expect(entriesHaveSameContent(withTotp, roundTrip), isTrue);

    await _assertConverged(
      localMap: {
        'e1': _entry(id: 'e1', siteName: 'GitHub', updatedAtMs: 2000).copyWith(
          totp: totp,
        ),
      },
      remoteMap: {
        'e2': _entry(id: 'e2', siteName: 'GitLab', updatedAtMs: 2000),
      },
    );
  });
}
