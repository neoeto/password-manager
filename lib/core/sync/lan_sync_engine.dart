import '../../features/entries/domain/vault_entry.dart';
import 'lan_sync_models.dart';

class SyncIdUnification {
  const SyncIdUnification({
    required this.winnerId,
    required this.loserId,
    required this.winnerIsLocal,
  });

  final String winnerId;
  final String loserId;
  final bool winnerIsLocal;
}

class SyncDiffWithUnifications {
  const SyncDiffWithUnifications({
    required this.diff,
    required this.unifications,
    required this.effectiveLastSyncAtMs,
  });

  final SyncDiffResult diff;
  final List<SyncIdUnification> unifications;
  final int effectiveLastSyncAtMs;
}

class LanSyncEngine {
  const LanSyncEngine();

  /// Computes a symmetric, deterministic diff between [local] and [remote] manifests.
  SyncDiffWithUnifications computeManifestDiff({
    required SyncManifest local,
    required SyncManifest remote,
  }) {
    final effectiveLastSync =
        (local.lastSyncAtMs == 0 || remote.lastSyncAtMs == 0)
        ? 0
        : (local.lastSyncAtMs < remote.lastSyncAtMs
              ? local.lastSyncAtMs
              : remote.lastSyncAtMs);

    final localItems = {for (final item in local.items) item.id: item};
    final remoteItems = {for (final item in remote.items) item.id: item};
    final localTombstones = {
      for (final t in local.tombstones) t.entryId: t,
    };
    final remoteTombstones = {
      for (final t in remote.tombstones) t.entryId: t,
    };

    final pullIds = <String>{};
    final pushIds = <String>{};
    final conflictIds = <String>{};
    final localDeletes = <SyncTombstone>[];
    final remoteDeletes = <SyncTombstone>[];

    final allIds = <String>{...localItems.keys, ...remoteItems.keys}.toList()
      ..sort();

    final localOnlyPushIds = <String>[];
    final remoteOnlyPullIds = <String>[];

    for (final id in allIds) {
      final localItem = localItems[id];
      final remoteItem = remoteItems[id];

      if (localItem != null && remoteItem != null) {
        if (localItem.contentHash == remoteItem.contentHash) {
          continue;
        }
        final localEdited =
            effectiveLastSync == 0 || localItem.updatedAtMs > effectiveLastSync;
        final remoteEdited =
            effectiveLastSync == 0 ||
            remoteItem.updatedAtMs > effectiveLastSync;

        if (!localEdited && remoteEdited) {
          pullIds.add(id);
        } else if (localEdited && !remoteEdited) {
          pushIds.add(id);
        } else {
          // Concurrent edit on both sides (or first sync with same UUID & differing content).
          conflictIds.add(id);
          pullIds.add(id);
          pushIds.add(id);
        }
      } else if (remoteItem != null) {
        final localTomb = localTombstones[id];
        if (localTomb != null &&
            localTomb.deletedAtMs >= remoteItem.updatedAtMs) {
          remoteDeletes.add(localTomb);
        } else {
          pullIds.add(id);
          remoteOnlyPullIds.add(id);
        }
      } else if (localItem != null) {
        final remoteTomb = remoteTombstones[id];
        if (remoteTomb != null &&
            remoteTomb.deletedAtMs >= localItem.updatedAtMs) {
          localDeletes.add(remoteTomb);
        } else {
          pushIds.add(id);
          localOnlyPushIds.add(id);
        }
      }
    }

    // Match cross-device duplicate accounts (same siteName + username, different UUIDs).
    final duplicateAccountPairs = <SyncDuplicatePair>[];
    final unifications = <SyncIdUnification>[];

    final localByAccount = <String, List<SyncManifestItem>>{};
    for (final id in localOnlyPushIds) {
      final item = localItems[id]!;
      localByAccount.putIfAbsent(item.accountKeyHash, () => []).add(item);
    }
    final remoteByAccount = <String, List<SyncManifestItem>>{};
    for (final id in remoteOnlyPullIds) {
      final item = remoteItems[id]!;
      remoteByAccount.putIfAbsent(item.accountKeyHash, () => []).add(item);
    }

    final sharedAccountHashes =
        localByAccount.keys
            .where((hash) => remoteByAccount.containsKey(hash))
            .toList()
          ..sort();

    for (final accountHash in sharedAccountHashes) {
      final locals = List<SyncManifestItem>.from(localByAccount[accountHash]!)
        ..sort((a, b) => a.id.compareTo(b.id));
      final remotes = List<SyncManifestItem>.from(remoteByAccount[accountHash]!)
        ..sort((a, b) => a.id.compareTo(b.id));

      final usedRemote = <String>{};
      final unmatchedLocals = <SyncManifestItem>[];

      // First pass: pair identical contentHash entries so they unify cleanly.
      for (final l in locals) {
        SyncManifestItem? exactMatch;
        for (final r in remotes) {
          if (!usedRemote.contains(r.id) && r.contentHash == l.contentHash) {
            exactMatch = r;
            break;
          }
        }
        if (exactMatch != null) {
          usedRemote.add(exactMatch.id);
          final winnerIsLocal = l.id.compareTo(exactMatch.id) <= 0;
          final winnerId = winnerIsLocal ? l.id : exactMatch.id;
          final loserId = winnerIsLocal ? exactMatch.id : l.id;
          unifications.add(
            SyncIdUnification(
              winnerId: winnerId,
              loserId: loserId,
              winnerIsLocal: winnerIsLocal,
            ),
          );
          if (winnerIsLocal) {
            // Remote will adopt local's winnerId and remove its loserId.
            pullIds.remove(exactMatch.id);
          } else {
            // Local will adopt remote's winnerId and remove its loserId.
            pushIds.remove(l.id);
          }
        } else {
          unmatchedLocals.add(l);
        }
      }

      // Second pass: pair remaining differing-content duplicates deterministically.
      final unmatchedRemotes =
          remotes.where((r) => !usedRemote.contains(r.id)).toList();
      final pairCount = unmatchedLocals.length < unmatchedRemotes.length
          ? unmatchedLocals.length
          : unmatchedRemotes.length;
      for (var i = 0; i < pairCount; i++) {
        duplicateAccountPairs.add(
          SyncDuplicatePair(
            localId: unmatchedLocals[i].id,
            remoteId: unmatchedRemotes[i].id,
          ),
        );
      }
    }

    return SyncDiffWithUnifications(
      diff: SyncDiffResult(
        pullIds: pullIds,
        pushIds: pushIds,
        localDeletes: localDeletes,
        remoteDeletes: remoteDeletes,
        conflictIds: conflictIds,
        duplicateAccountPairs: duplicateAccountPairs,
      ),
      unifications: unifications,
      effectiveLastSyncAtMs: effectiveLastSync,
    );
  }

  /// Builds a preview for the initiator (client) UI before applying changes.
  SyncPreview buildSyncPreview({
    required SyncManifest localManifest,
    required SyncManifest remoteManifest,
    required SyncDiffWithUnifications diffResult,
    required Map<String, VaultEntry> localEntriesById,
    required Map<String, VaultEntry> remoteEntriesById,
  }) {
    final diff = diffResult.diff;
    final duplicateLocalIds = {
      for (final p in diff.duplicateAccountPairs) p.localId,
    };
    final duplicateRemoteIds = {
      for (final p in diff.duplicateAccountPairs) p.remoteId,
    };
    final unifiedWinnerLocalIds = {
      for (final u in diffResult.unifications)
        if (u.winnerIsLocal) u.winnerId,
    };
    final unifiedWinnerRemoteIds = {
      for (final u in diffResult.unifications)
        if (!u.winnerIsLocal) u.winnerId,
    };

    var localAdds = 0;
    var localUpdates = 0;
    for (final id in diff.pullIds) {
      if (diff.conflictIds.contains(id) || duplicateRemoteIds.contains(id)) {
        continue;
      }
      if (unifiedWinnerRemoteIds.contains(id)) {
        // Replaces local duplicate ID with unified remote ID.
        localUpdates += 1;
        continue;
      }
      if (localEntriesById.containsKey(id)) {
        localUpdates += 1;
      } else {
        localAdds += 1;
      }
    }

    final remoteIdsSet = {for (final item in remoteManifest.items) item.id};
    var remoteAdds = 0;
    var remoteUpdates = 0;
    for (final id in diff.pushIds) {
      if (diff.conflictIds.contains(id) || duplicateLocalIds.contains(id)) {
        continue;
      }
      if (unifiedWinnerLocalIds.contains(id)) {
        remoteUpdates += 1;
        continue;
      }
      if (remoteIdsSet.contains(id)) {
        remoteUpdates += 1;
      } else {
        remoteAdds += 1;
      }
    }

    final conflicts = <SyncConflict>[];
    for (final id in diff.conflictIds.toList()..sort()) {
      final localEntry = localEntriesById[id];
      final remoteEntry = remoteEntriesById[id];
      if (localEntry != null && remoteEntry != null) {
        conflicts.add(
          SyncConflict(
            localEntry: localEntry,
            remoteEntry: remoteEntry,
            reason: SyncConflictReason.concurrentEdit,
          ),
        );
      }
    }
    for (final pair in diff.duplicateAccountPairs) {
      final localEntry = localEntriesById[pair.localId];
      final remoteEntry = remoteEntriesById[pair.remoteId];
      if (localEntry != null && remoteEntry != null) {
        conflicts.add(
          SyncConflict(
            localEntry: localEntry,
            remoteEntry: remoteEntry,
            reason: SyncConflictReason.duplicateAccountDifferentContent,
          ),
        );
      }
    }

    conflicts.sort((a, b) {
      final siteCmp = a.localEntry.siteName.toLowerCase().compareTo(
        b.localEntry.siteName.toLowerCase(),
      );
      if (siteCmp != 0) return siteCmp;
      return a.localEntry.id.compareTo(b.localEntry.id);
    });

    return SyncPreview(
      localAdds: localAdds,
      localUpdates: localUpdates,
      localDeletes: diff.localDeletes.length,
      remoteAdds: remoteAdds,
      remoteUpdates: remoteUpdates,
      remoteDeletes: diff.remoteDeletes.length,
      conflicts: conflicts,
      clockSkewMs: (remoteManifest.nowUtcMs - localManifest.nowUtcMs).abs(),
    );
  }

  /// Builds the deterministic local database apply plan for either side.
  ///
  /// [isInitiator] must be `true` on the client (initiator) and `false` on the
  /// server (responder). [resolutions] must be expressed from this side's
  /// perspective (i.e., the server passes `r.flippedForPeer()`).
  SyncApplyPlan buildLocalApplyPlan({
    required bool isInitiator,
    required SyncDiffWithUnifications diffResult,
    required Map<String, VaultEntry> localEntriesById,
    required Map<String, VaultEntry> remoteEntriesById,
    required List<SyncResolution> resolutions,
    required int syncTimestampMs,
  }) {
    final diff = diffResult.diff;
    final duplicateLocalIds = {
      for (final p in diff.duplicateAccountPairs) p.localId,
    };
    final duplicateRemoteIds = {
      for (final p in diff.duplicateAccountPairs) p.remoteId,
    };
    final unifiedWinnerRemoteIds = {
      for (final u in diffResult.unifications)
        if (!u.winnerIsLocal) u.winnerId,
    };

    final upserts = <VaultEntry>[];
    final deletions = <SyncTombstone>[...diff.localDeletes];
    final replaceIdsWithoutTombstone = <String>[
      for (final u in diffResult.unifications)
        if (!u.winnerIsLocal) u.loserId,
    ];

    var addedCount = 0;
    var updatedCount = 0;

    // 1. Apply non-conflicting pulls from remote (plus ID unifications).
    for (final id in diff.pullIds.toList()..sort()) {
      if (diff.conflictIds.contains(id) || duplicateRemoteIds.contains(id)) {
        continue;
      }
      final remoteEntry = remoteEntriesById[id];
      if (remoteEntry == null) continue;
      upserts.add(remoteEntry);
      if (unifiedWinnerRemoteIds.contains(id)) {
        updatedCount += 1;
      } else if (localEntriesById.containsKey(id)) {
        updatedCount += 1;
      } else {
        addedCount += 1;
      }
    }

    // Index resolutions by (localId:remoteId).
    final resolutionMap = {
      for (final r in resolutions) '${r.localEntryId}:${r.remoteEntryId}': r,
    };

    final syncTime = DateTime.fromMillisecondsSinceEpoch(
      syncTimestampMs,
      isUtc: true,
    );

    // 2. Apply same-ID concurrent edit resolutions.
    for (final id in diff.conflictIds.toList()..sort()) {
      final res = resolutionMap['$id:$id'];
      final choice = res?.choice ?? SyncConflictChoice.keepLocal;
      final remoteEntry = remoteEntriesById[id];
      final localEntry = localEntriesById[id];

      switch (choice) {
        case SyncConflictChoice.keepLocal:
          // Local entry remains as-is.
          break;
        case SyncConflictChoice.keepRemote:
          if (remoteEntry != null) {
            upserts.add(remoteEntry);
            updatedCount += 1;
          }
        case SyncConflictChoice.keepBoth:
          final cloneId = res?.cloneId;
          if (cloneId == null || cloneId.isEmpty) {
            throw StateError('Missing cloneId for keepBoth resolution on $id');
          }
          if (isInitiator) {
            // Client keeps its own entry at `id`, adds remote's copy under `cloneId`.
            if (remoteEntry != null) {
              upserts.add(
                remoteEntry.copyWith(id: cloneId, updatedAt: syncTime),
              );
              addedCount += 1;
            }
          } else {
            // Server clones its own copy under `cloneId` and overwrites `id` with client's copy.
            if (localEntry != null) {
              upserts.add(
                localEntry.copyWith(id: cloneId, updatedAt: syncTime),
              );
              addedCount += 1;
            }
            if (remoteEntry != null) {
              upserts.add(remoteEntry);
              updatedCount += 1;
            }
          }
      }
    }

    // 3. Apply differing-ID duplicate account resolutions.
    for (final pair in diff.duplicateAccountPairs) {
      final res = resolutionMap['${pair.localId}:${pair.remoteId}'];
      final choice = res?.choice ?? SyncConflictChoice.keepBoth;
      final remoteEntry = remoteEntriesById[pair.remoteId];

      switch (choice) {
        case SyncConflictChoice.keepLocal:
          // Discard remote's ID via tombstone on both sides so it stays deleted.
          deletions.add(
            SyncTombstone(
              entryId: pair.remoteId,
              deletedAtMs: syncTimestampMs,
            ),
          );
        case SyncConflictChoice.keepRemote:
          // Discard local's ID via tombstone and adopt remote's entry.
          deletions.add(
            SyncTombstone(
              entryId: pair.localId,
              deletedAtMs: syncTimestampMs,
            ),
          );
          if (remoteEntry != null) {
            upserts.add(remoteEntry);
            updatedCount += 1;
          }
        case SyncConflictChoice.keepBoth:
          if (remoteEntry != null) {
            upserts.add(remoteEntry);
            addedCount += 1;
          }
      }
    }

    // Ensure duplicateLocalIds don't accidentally cause issues; suppress unused warning.
    assert(duplicateLocalIds.length == diff.duplicateAccountPairs.length);

    return SyncApplyPlan(
      upserts: upserts,
      deletions: deletions,
      replaceIdsWithoutTombstone: replaceIdsWithoutTombstone,
      addedCount: addedCount,
      updatedCount: updatedCount,
      deletedCount: diff.localDeletes.length,
    );
  }
}
