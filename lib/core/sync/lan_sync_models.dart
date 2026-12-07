import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../../features/entries/domain/vault_entry.dart';
import '../security/totp_service.dart';

String currentLanPlatformName() {
  if (Platform.isAndroid) return 'android';
  if (Platform.isIOS) return 'ios';
  if (Platform.isMacOS) return 'macos';
  if (Platform.isWindows) return 'windows';
  if (Platform.isLinux) return 'linux';
  return 'unknown';
}

String defaultLanDeviceName() {
  final host = Platform.localHostname.trim();
  if (host.isNotEmpty) return host;
  return 'NeoPass (${currentLanPlatformName()})';
}

class LanSyncIdentity {
  const LanSyncIdentity({
    required this.deviceId,
    required this.deviceName,
    required this.platform,
    required this.publicKeyBase64,
    required this.privateKeySeedBase64,
  });

  final String deviceId;
  final String deviceName;
  final String platform;
  final String publicKeyBase64;
  final String privateKeySeedBase64;

  LanSyncIdentity copyWith({
    String? deviceName,
    String? platform,
  }) {
    return LanSyncIdentity(
      deviceId: deviceId,
      deviceName: deviceName ?? this.deviceName,
      platform: platform ?? this.platform,
      publicKeyBase64: publicKeyBase64,
      privateKeySeedBase64: privateKeySeedBase64,
    );
  }

  Map<String, Object?> toJson() => {
    'deviceId': deviceId,
    'deviceName': deviceName,
    'platform': platform,
    'publicKeyBase64': publicKeyBase64,
    'privateKeySeedBase64': privateKeySeedBase64,
  };

  factory LanSyncIdentity.fromJson(Map<String, Object?> json) {
    return LanSyncIdentity(
      deviceId: json['deviceId'] as String,
      deviceName: json['deviceName'] as String,
      platform: json['platform'] as String? ?? currentLanPlatformName(),
      publicKeyBase64: json['publicKeyBase64'] as String,
      privateKeySeedBase64: json['privateKeySeedBase64'] as String,
    );
  }
}

class DiscoveredPeer {
  const DiscoveredPeer({
    required this.deviceId,
    required this.deviceName,
    required this.platform,
    required this.host,
    required this.tcpPort,
    required this.pubKeyFingerprint,
    required this.lastSeen,
  });

  final String deviceId;
  final String deviceName;
  final String platform;
  final String host;
  final int tcpPort;
  final String pubKeyFingerprint;
  final DateTime lastSeen;

  DiscoveredPeer copyWith({
    String? deviceName,
    String? platform,
    String? host,
    int? tcpPort,
    String? pubKeyFingerprint,
    DateTime? lastSeen,
  }) {
    return DiscoveredPeer(
      deviceId: deviceId,
      deviceName: deviceName ?? this.deviceName,
      platform: platform ?? this.platform,
      host: host ?? this.host,
      tcpPort: tcpPort ?? this.tcpPort,
      pubKeyFingerprint: pubKeyFingerprint ?? this.pubKeyFingerprint,
      lastSeen: lastSeen ?? this.lastSeen,
    );
  }
}

class TrustedSyncPeer {
  const TrustedSyncPeer({
    required this.deviceId,
    required this.deviceName,
    required this.platform,
    required this.publicKeyBase64,
    this.lastHost,
    this.lastPort,
    required this.lastSyncAtMs,
    required this.trustedAtMs,
  });

  final String deviceId;
  final String deviceName;
  final String platform;
  final String publicKeyBase64;
  final String? lastHost;
  final int? lastPort;
  final int lastSyncAtMs;
  final int trustedAtMs;

  TrustedSyncPeer copyWith({
    String? deviceName,
    String? platform,
    String? publicKeyBase64,
    String? lastHost,
    int? lastPort,
    int? lastSyncAtMs,
    int? trustedAtMs,
  }) {
    return TrustedSyncPeer(
      deviceId: deviceId,
      deviceName: deviceName ?? this.deviceName,
      platform: platform ?? this.platform,
      publicKeyBase64: publicKeyBase64 ?? this.publicKeyBase64,
      lastHost: lastHost ?? this.lastHost,
      lastPort: lastPort ?? this.lastPort,
      lastSyncAtMs: lastSyncAtMs ?? this.lastSyncAtMs,
      trustedAtMs: trustedAtMs ?? this.trustedAtMs,
    );
  }
}

class SyncTombstone {
  const SyncTombstone({
    required this.entryId,
    required this.deletedAtMs,
  });

  final String entryId;
  final int deletedAtMs;

  Map<String, Object?> toJson() => {
    'entryId': entryId,
    'deletedAtMs': deletedAtMs,
  };

  factory SyncTombstone.fromJson(Map<String, Object?> json) => SyncTombstone(
    entryId: json['entryId'] as String,
    deletedAtMs: (json['deletedAtMs'] as num).toInt(),
  );
}

class SyncManifestItem {
  const SyncManifestItem({
    required this.id,
    required this.updatedAtMs,
    required this.contentHash,
    required this.accountKeyHash,
  });

  final String id;
  final int updatedAtMs;
  final String contentHash;
  final String accountKeyHash;

  Map<String, Object?> toJson() => {
    'id': id,
    'updatedAtMs': updatedAtMs,
    'contentHash': contentHash,
    'accountKeyHash': accountKeyHash,
  };

  factory SyncManifestItem.fromJson(Map<String, Object?> json) {
    return SyncManifestItem(
      id: json['id'] as String,
      updatedAtMs: (json['updatedAtMs'] as num).toInt(),
      contentHash: json['contentHash'] as String,
      accountKeyHash: json['accountKeyHash'] as String,
    );
  }
}

class SyncManifest {
  const SyncManifest({
    required this.nowUtcMs,
    required this.lastSyncAtMs,
    required this.items,
    required this.tombstones,
  });

  final int nowUtcMs;
  final int lastSyncAtMs;
  final List<SyncManifestItem> items;
  final List<SyncTombstone> tombstones;

  Map<String, Object?> toJson() => {
    'nowUtcMs': nowUtcMs,
    'lastSyncAtMs': lastSyncAtMs,
    'items': items.map((e) => e.toJson()).toList(),
    'tombstones': tombstones.map((e) => e.toJson()).toList(),
  };

  factory SyncManifest.fromJson(Map<String, Object?> json) {
    return SyncManifest(
      nowUtcMs: (json['nowUtcMs'] as num).toInt(),
      lastSyncAtMs: (json['lastSyncAtMs'] as num).toInt(),
      items: (json['items'] as List)
          .cast<Map<String, Object?>>()
          .map(SyncManifestItem.fromJson)
          .toList(),
      tombstones: (json['tombstones'] as List)
          .cast<Map<String, Object?>>()
          .map(SyncTombstone.fromJson)
          .toList(),
    );
  }
}

enum SyncConflictReason {
  concurrentEdit,
  duplicateAccountDifferentContent,
}

enum SyncConflictChoice {
  keepLocal,
  keepRemote,
  keepBoth,
}

class SyncConflict {
  const SyncConflict({
    required this.localEntry,
    required this.remoteEntry,
    required this.reason,
  });

  final VaultEntry localEntry;
  final VaultEntry remoteEntry;
  final SyncConflictReason reason;

  String get conflictKey => '${localEntry.id}:${remoteEntry.id}';
}

class SyncResolution {
  const SyncResolution({
    required this.localEntryId,
    required this.remoteEntryId,
    required this.choice,
    this.cloneId,
  });

  final String localEntryId;
  final String remoteEntryId;
  final SyncConflictChoice choice;
  final String? cloneId;

  Map<String, Object?> toJson() => {
    'localEntryId': localEntryId,
    'remoteEntryId': remoteEntryId,
    'choice': choice.name,
    if (cloneId != null) 'cloneId': cloneId,
  };

  factory SyncResolution.fromJson(Map<String, Object?> json) {
    final choiceName = json['choice'] as String;
    final choice = SyncConflictChoice.values.firstWhere(
      (c) => c.name == choiceName,
      orElse: () => SyncConflictChoice.keepLocal,
    );
    return SyncResolution(
      localEntryId: json['localEntryId'] as String,
      remoteEntryId: json['remoteEntryId'] as String,
      choice: choice,
      cloneId: json['cloneId'] as String?,
    );
  }

  /// Flips local/remote perspective for the server side of the sync session.
  SyncResolution flippedForPeer() {
    final flippedChoice = switch (choice) {
      SyncConflictChoice.keepLocal => SyncConflictChoice.keepRemote,
      SyncConflictChoice.keepRemote => SyncConflictChoice.keepLocal,
      SyncConflictChoice.keepBoth => SyncConflictChoice.keepBoth,
    };
    return SyncResolution(
      localEntryId: remoteEntryId,
      remoteEntryId: localEntryId,
      choice: flippedChoice,
      cloneId: cloneId,
    );
  }
}

class SyncDuplicatePair {
  const SyncDuplicatePair({
    required this.localId,
    required this.remoteId,
  });

  final String localId;
  final String remoteId;
}

class SyncDiffResult {
  const SyncDiffResult({
    required this.pullIds,
    required this.pushIds,
    required this.localDeletes,
    required this.remoteDeletes,
    required this.conflictIds,
    required this.duplicateAccountPairs,
  });

  final Set<String> pullIds;
  final Set<String> pushIds;
  final List<SyncTombstone> localDeletes;
  final List<SyncTombstone> remoteDeletes;
  final Set<String> conflictIds;
  final List<SyncDuplicatePair> duplicateAccountPairs;
}

class SyncPreview {
  const SyncPreview({
    required this.localAdds,
    required this.localUpdates,
    required this.localDeletes,
    required this.remoteAdds,
    required this.remoteUpdates,
    required this.remoteDeletes,
    required this.conflicts,
    required this.clockSkewMs,
  });

  static const int clockSkewThresholdMs = 5 * 60 * 1000;

  final int localAdds;
  final int localUpdates;
  final int localDeletes;
  final int remoteAdds;
  final int remoteUpdates;
  final int remoteDeletes;
  final List<SyncConflict> conflicts;
  final int clockSkewMs;

  bool get hasClockSkewWarning => clockSkewMs > clockSkewThresholdMs;

  bool get isEmpty =>
      localAdds == 0 &&
      localUpdates == 0 &&
      localDeletes == 0 &&
      remoteAdds == 0 &&
      remoteUpdates == 0 &&
      remoteDeletes == 0 &&
      conflicts.isEmpty;
}

class SyncApplyPlan {
  const SyncApplyPlan({
    required this.upserts,
    required this.deletions,
    required this.replaceIdsWithoutTombstone,
    required this.addedCount,
    required this.updatedCount,
    required this.deletedCount,
  });

  final List<VaultEntry> upserts;
  final List<SyncTombstone> deletions;
  final List<String> replaceIdsWithoutTombstone;
  final int addedCount;
  final int updatedCount;
  final int deletedCount;
}

class SyncSummary {
  const SyncSummary({
    required this.added,
    required this.updated,
    required this.deleted,
    required this.pushed,
    required this.conflictsResolved,
    required this.peerDeviceName,
    required this.syncedAt,
  });

  final int added;
  final int updated;
  final int deleted;
  final int pushed;
  final int conflictsResolved;
  final String peerDeviceName;
  final DateTime syncedAt;
}

class SyncApprovalRequest {
  const SyncApprovalRequest({
    required this.peerDeviceId,
    required this.peerDeviceName,
    required this.peerPlatform,
    required this.peerHost,
    required this.sasCode,
    required this.isTrusted,
    required this.keyChanged,
  });

  final String peerDeviceId;
  final String peerDeviceName;
  final String peerPlatform;
  final String peerHost;
  final String sasCode;
  final bool isTrusted;
  final bool keyChanged;
}

abstract class LanSyncStore {
  Future<List<VaultEntry>> entries(Uint8List dek, {String query = ''});

  Future<List<SyncTombstone>> tombstones({
    Duration maxAge = const Duration(days: 90),
  });

  Future<List<TrustedSyncPeer>> trustedPeers();

  Future<TrustedSyncPeer?> trustedPeer(String deviceId);

  Future<void> saveTrustedPeer(TrustedSyncPeer peer);

  Future<void> updatePeerLastSync(
    String deviceId,
    int lastSyncAtMs, {
    String? host,
    int? port,
  });

  Future<void> removeTrustedPeer(String deviceId);

  Future<LanSyncIdentity> loadOrCreateSyncIdentity(
    Uint8List dek, {
    String? defaultDeviceName,
  });

  Future<void> updateLocalDeviceName(String name, Uint8List dek);

  Future<void> applySyncChanges({
    required Uint8List dek,
    required List<VaultEntry> upserts,
    required List<SyncTombstone> deletions,
    required List<String> replaceIdsWithoutTombstone,
  });
}

Map<String, Object?> vaultEntryToSyncJson(VaultEntry entry) => {
  'id': entry.id,
  'siteName': entry.siteName,
  'username': entry.username,
  'password': entry.password,
  'website': entry.website,
  'notes': entry.notes,
  'category': entry.category,
  'isFavorite': entry.isFavorite,
  'strengthScore': entry.strengthScore,
  'createdAtMs': entry.createdAt.toUtc().millisecondsSinceEpoch,
  'updatedAtMs': entry.updatedAt.toUtc().millisecondsSinceEpoch,
  if (entry.totp != null) 'totp': entry.totp!.toJson(),
};

VaultEntry vaultEntryFromSyncJson(Map<String, Object?> json) {
  TotpConfig? totp;
  final rawTotp = json['totp'];
  if (rawTotp is Map) {
    try {
      totp = TotpConfig.fromJson(rawTotp.cast<String, Object?>());
    } catch (_) {
      totp = null;
    }
  }
  return VaultEntry(
    id: json['id'] as String,
    siteName: json['siteName'] as String,
    username: json['username'] as String? ?? '',
    password: json['password'] as String? ?? '',
    website: json['website'] as String? ?? '',
    notes: json['notes'] as String? ?? '',
    category: json['category'] as String? ?? '',
    isFavorite: json['isFavorite'] as bool? ?? false,
    strengthScore: (json['strengthScore'] as num?)?.toInt() ?? 0,
    createdAt: DateTime.fromMillisecondsSinceEpoch(
      (json['createdAtMs'] as num).toInt(),
      isUtc: true,
    ),
    updatedAt: DateTime.fromMillisecondsSinceEpoch(
      (json['updatedAtMs'] as num).toInt(),
      isUtc: true,
    ),
    totp: totp,
  );
}

bool entriesHaveSameContent(VaultEntry a, VaultEntry b) {
  return a.siteName == b.siteName &&
      a.username == b.username &&
      a.password == b.password &&
      a.website == b.website &&
      a.notes == b.notes &&
      a.category == b.category &&
      a.isFavorite == b.isFavorite &&
      a.totp == b.totp;
}

String bytesToHex(List<int> bytes) {
  final buffer = StringBuffer();
  for (final byte in bytes) {
    buffer.write(byte.toRadixString(16).padLeft(2, '0'));
  }
  return buffer.toString();
}

final _sha256 = Sha256();

Future<String> computeEntryContentHash(VaultEntry entry) async {
  final canonical = jsonEncode({
    'category': entry.category,
    'isFavorite': entry.isFavorite,
    'notes': entry.notes,
    'password': entry.password,
    'siteName': entry.siteName,
    if (entry.totp != null) 'totp': entry.totp!.toCanonicalJson(),
    'username': entry.username,
    'website': entry.website,
  });
  final digest = await _sha256.hash(utf8.encode(canonical));
  return bytesToHex(digest.bytes);
}

Future<String> computeEntryAccountKeyHash(VaultEntry entry) async {
  final key = '${entry.siteName.trim().toLowerCase()}\x00${entry.username}';
  final digest = await _sha256.hash(utf8.encode(key));
  return bytesToHex(digest.bytes);
}

Future<SyncManifest> buildSyncManifest({
  required List<VaultEntry> entries,
  required List<SyncTombstone> tombstones,
  required int lastSyncAtMs,
  int? nowUtcMs,
}) async {
  final items = await Future.wait(
    entries.map((entry) async {
      final contentHash = await computeEntryContentHash(entry);
      final accountKeyHash = await computeEntryAccountKeyHash(entry);
      return SyncManifestItem(
        id: entry.id,
        updatedAtMs: entry.updatedAt.toUtc().millisecondsSinceEpoch,
        contentHash: contentHash,
        accountKeyHash: accountKeyHash,
      );
    }),
  );
  return SyncManifest(
    nowUtcMs: nowUtcMs ?? DateTime.now().toUtc().millisecondsSinceEpoch,
    lastSyncAtMs: lastSyncAtMs,
    items: items,
    tombstones: tombstones,
  );
}
