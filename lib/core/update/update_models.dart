import 'dart:io';

import 'package:flutter/foundation.dart';

import 'app_version.dart';

/// Supported target platforms for release artifact matching and installation.
enum UpdateTargetPlatform {
  android,
  ios,
  macos,
  windows,
  unsupported;

  static UpdateTargetPlatform current() {
    if (kIsWeb) return UpdateTargetPlatform.unsupported;
    if (Platform.isAndroid) return UpdateTargetPlatform.android;
    if (Platform.isIOS) return UpdateTargetPlatform.ios;
    if (Platform.isMacOS) return UpdateTargetPlatform.macos;
    if (Platform.isWindows) return UpdateTargetPlatform.windows;
    return UpdateTargetPlatform.unsupported;
  }
}

/// Error codes emitted during update checking, download, verification, or installation.
enum UpdateErrorCode {
  networkError,
  rateLimited,
  invalidManifest,
  noAssetForPlatform,
  untrustedDownloadHost,
  checksumMissing,
  checksumMismatch,
  downloadCancelled,
  permissionRequired,
  readOnlyInstallDirectory,
  installFailed,
  unsupportedPlatform,
}

class UpdateException implements Exception {
  const UpdateException(this.code, [this.detail]);

  final UpdateErrorCode code;
  final String? detail;

  @override
  String toString() =>
      detail == null ? 'UpdateException($code)' : 'UpdateException($code): $detail';
}

/// Downloadable release artifact metadata for a single platform.
@immutable
class UpdateAsset {
  const UpdateAsset({
    required this.name,
    required this.downloadUrl,
    this.size,
    this.sha256,
  });

  final String name;
  final Uri downloadUrl;
  final int? size;
  final String? sha256;

  UpdateAsset copyWith({
    String? name,
    Uri? downloadUrl,
    int? size,
    String? sha256,
  }) {
    return UpdateAsset(
      name: name ?? this.name,
      downloadUrl: downloadUrl ?? this.downloadUrl,
      size: size ?? this.size,
      sha256: sha256 ?? this.sha256,
    );
  }
}

/// Resolved GitHub Release candidate for the current platform.
@immutable
class UpdateReleaseInfo {
  const UpdateReleaseInfo({
    required this.tag,
    required this.version,
    required this.isPrerelease,
    required this.releaseNotes,
    required this.releaseUrl,
    required this.asset,
    this.publishedAt,
  });

  final String tag;
  final AppVersion version;
  final DateTime? publishedAt;
  final bool isPrerelease;
  final String releaseNotes;
  final Uri releaseUrl;
  final UpdateAsset asset;
}

/// Result returned by [GitHubReleaseClient.fetchLatestRelease].
@immutable
class UpdateCheckResult {
  const UpdateCheckResult({
    this.release,
    this.etag,
    this.notModified = false,
  });

  final UpdateReleaseInfo? release;
  final String? etag;
  final bool notModified;
}

/// Persisted user preferences and check metadata for the auto-updater.
@immutable
class UpdatePreferences {
  const UpdatePreferences({
    this.autoCheckEnabled = true,
    this.includePrereleases = false,
    this.ignoredVersionTag,
    this.lastCheckedAt,
    this.cachedApiEtag,
  });

  final bool autoCheckEnabled;
  final bool includePrereleases;
  final String? ignoredVersionTag;
  final DateTime? lastCheckedAt;
  final String? cachedApiEtag;

  UpdatePreferences copyWith({
    bool? autoCheckEnabled,
    bool? includePrereleases,
    String? ignoredVersionTag,
    bool clearIgnoredVersionTag = false,
    DateTime? lastCheckedAt,
    bool clearLastCheckedAt = false,
    String? cachedApiEtag,
    bool clearCachedApiEtag = false,
  }) {
    return UpdatePreferences(
      autoCheckEnabled: autoCheckEnabled ?? this.autoCheckEnabled,
      includePrereleases: includePrereleases ?? this.includePrereleases,
      ignoredVersionTag: clearIgnoredVersionTag
          ? null
          : (ignoredVersionTag ?? this.ignoredVersionTag),
      lastCheckedAt: clearLastCheckedAt
          ? null
          : (lastCheckedAt ?? this.lastCheckedAt),
      cachedApiEtag: clearCachedApiEtag
          ? null
          : (cachedApiEtag ?? this.cachedApiEtag),
    );
  }

  Map<String, Object?> toJson() => {
    'autoCheckEnabled': autoCheckEnabled,
    'includePrereleases': includePrereleases,
    if (ignoredVersionTag != null) 'ignoredVersionTag': ignoredVersionTag,
    if (lastCheckedAt != null)
      'lastCheckedAt': lastCheckedAt!.toUtc().toIso8601String(),
    if (cachedApiEtag != null) 'cachedApiEtag': cachedApiEtag,
  };

  factory UpdatePreferences.fromJson(Map<String, dynamic> json) {
    final rawLastChecked = json['lastCheckedAt'];
    DateTime? parsedLastChecked;
    if (rawLastChecked is String && rawLastChecked.isNotEmpty) {
      parsedLastChecked = DateTime.tryParse(rawLastChecked)?.toUtc();
    }
    return UpdatePreferences(
      autoCheckEnabled: json['autoCheckEnabled'] as bool? ?? true,
      includePrereleases: json['includePrereleases'] as bool? ?? false,
      ignoredVersionTag: json['ignoredVersionTag'] as String?,
      lastCheckedAt: parsedLastChecked,
      cachedApiEtag: json['cachedApiEtag'] as String?,
    );
  }
}

/// High-level state machine for checking, downloading, verifying, and installing updates.
enum UpdateStatus {
  idle,
  checking,
  upToDate,
  available,
  downloading,
  verifying,
  readyToInstall,
  installing,
  completedManualAction,
  error,
}

/// Outcome of invoking a platform-specific installer.
enum UpdateInstallOutcome {
  launchedInstaller,
  restartingForUpdate,
  openedManualPackage,
  openedExternalPage,
  permissionRequested,
  readOnlyDirectoryFallback,
}

@immutable
class UpdateInstallResult {
  const UpdateInstallResult({
    required this.outcome,
    this.filePath,
    this.guidanceCommand,
  });

  final UpdateInstallOutcome outcome;
  final String? filePath;
  final String? guidanceCommand;
}

@immutable
class UpdateState {
  const UpdateState({
    this.currentVersion,
    this.preferences = const UpdatePreferences(),
    this.status = UpdateStatus.idle,
    this.isManualCheck = false,
    this.availableRelease,
    this.receivedBytes = 0,
    this.totalBytes,
    this.downloadedFilePath,
    this.installResult,
    this.errorCode,
    this.errorDetail,
  });

  final AppVersion? currentVersion;
  final UpdatePreferences preferences;
  final UpdateStatus status;
  final bool isManualCheck;
  final UpdateReleaseInfo? availableRelease;
  final int receivedBytes;
  final int? totalBytes;
  final String? downloadedFilePath;
  final UpdateInstallResult? installResult;
  final UpdateErrorCode? errorCode;
  final String? errorDetail;

  double? get progress {
    final total = totalBytes;
    if (total == null || total <= 0) return null;
    return (receivedBytes / total).clamp(0.0, 1.0);
  }

  bool get hasUnignoredUpdate =>
      availableRelease != null &&
      availableRelease!.version.tag != preferences.ignoredVersionTag;

  bool get isBusy =>
      status == UpdateStatus.checking ||
      status == UpdateStatus.downloading ||
      status == UpdateStatus.verifying ||
      status == UpdateStatus.installing;

  UpdateState copyWith({
    AppVersion? currentVersion,
    UpdatePreferences? preferences,
    UpdateStatus? status,
    bool? isManualCheck,
    UpdateReleaseInfo? availableRelease,
    bool clearAvailableRelease = false,
    int? receivedBytes,
    int? totalBytes,
    bool clearTotalBytes = false,
    String? downloadedFilePath,
    bool clearDownloadedFilePath = false,
    UpdateInstallResult? installResult,
    bool clearInstallResult = false,
    UpdateErrorCode? errorCode,
    bool clearError = false,
    String? errorDetail,
  }) {
    return UpdateState(
      currentVersion: currentVersion ?? this.currentVersion,
      preferences: preferences ?? this.preferences,
      status: status ?? this.status,
      isManualCheck: isManualCheck ?? this.isManualCheck,
      availableRelease: clearAvailableRelease
          ? null
          : (availableRelease ?? this.availableRelease),
      receivedBytes: receivedBytes ?? this.receivedBytes,
      totalBytes: clearTotalBytes ? null : (totalBytes ?? this.totalBytes),
      downloadedFilePath: clearDownloadedFilePath
          ? null
          : (downloadedFilePath ?? this.downloadedFilePath),
      installResult: clearInstallResult
          ? null
          : (installResult ?? this.installResult),
      errorCode: clearError ? null : (errorCode ?? this.errorCode),
      errorDetail: clearError ? null : (errorDetail ?? this.errorDetail),
    );
  }
}
