import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/update/app_version.dart';
import '../../../core/update/github_release_client.dart';
import '../../../core/update/platform_update_installer.dart';
import '../../../core/update/update_downloader.dart';
import '../../../core/update/update_models.dart';
import '../../../core/update/update_preferences_store.dart';

final updatePreferencesStoreProvider = Provider<UpdatePreferencesStore>(
  (ref) => FileUpdatePreferencesStore(),
);

final githubReleaseClientProvider = Provider<GitHubReleaseClient>(
  (ref) => GitHubReleaseClient(),
);

final updateDownloaderProvider = Provider<UpdateDownloader>(
  (ref) => UpdateDownloader(),
);

final platformUpdateInstallerProvider = Provider<PlatformUpdateInstaller>(
  (ref) => createPlatformUpdateInstaller(),
);

final currentAppVersionLoaderProvider = Provider<Future<AppVersion> Function()>(
  (ref) => readCurrentAppVersion,
);

final updateClockProvider = Provider<DateTime Function()>(
  (ref) => () => DateTime.now().toUtc(),
);

final updateUrlLauncherProvider = Provider<Future<bool> Function(Uri uri)>(
  (ref) => (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
);

/// Coordinates background/manual update checks, SHA-256 verified downloads,
/// stale installer cleanup, and platform-specific update handoff.
class UpdateController extends Notifier<UpdateState> {
  static const autoCheckCooldown = Duration(hours: 24);

  Future<void>? _initFuture;
  UpdateCancelToken? _activeCancelToken;

  @override
  UpdateState build() {
    ref.onDispose(() {
      _activeCancelToken?.cancel();
    });
    _initFuture = _initialize();
    return const UpdateState();
  }

  Future<void> ensureInitialized() async {
    await (_initFuture ??= _initialize());
  }

  Future<void> _initialize() async {
    final versionLoader = ref.read(currentAppVersionLoaderProvider);
    final store = ref.read(updatePreferencesStoreProvider);
    final downloader = ref.read(updateDownloaderProvider);

    final currentVersion = await versionLoader();
    final preferences = await store.read();
    await downloader.cleanupStalePackages(currentVersion: currentVersion);

    if (!ref.mounted) return;
    state = state.copyWith(
      currentVersion: currentVersion,
      preferences: preferences,
    );
  }

  /// Checks for updates silently if enabled and the 24-hour cooldown has elapsed.
  Future<void> checkForUpdatesIfDue() async {
    await ensureInitialized();
    if (!ref.mounted) return;
    if (!state.preferences.autoCheckEnabled || state.isBusy) return;

    final now = ref.read(updateClockProvider)();
    final lastCheckedAt = state.preferences.lastCheckedAt;
    if (lastCheckedAt != null &&
        now.difference(lastCheckedAt) < autoCheckCooldown) {
      return;
    }

    await _performCheck(isManual: false);
  }

  /// Explicitly checks GitHub Releases for updates regardless of cooldown or ignored versions.
  Future<void> checkForUpdatesManually() async {
    await ensureInitialized();
    if (!ref.mounted || state.isBusy) return;
    await _performCheck(isManual: true);
  }

  Future<void> _performCheck({required bool isManual}) async {
    final installer = ref.read(platformUpdateInstallerProvider);
    if (installer.platform == UpdateTargetPlatform.unsupported) {
      if (isManual) {
        state = state.copyWith(
          status: UpdateStatus.error,
          isManualCheck: true,
          errorCode: UpdateErrorCode.unsupportedPlatform,
        );
      }
      return;
    }

    state = state.copyWith(
      status: UpdateStatus.checking,
      isManualCheck: isManual,
      clearError: true,
      clearInstallResult: true,
    );

    final client = ref.read(githubReleaseClientProvider);
    final store = ref.read(updatePreferencesStoreProvider);
    final clock = ref.read(updateClockProvider);
    final currentVersion = state.currentVersion ?? AppVersion.parse('1.0.0+1');

    try {
      final result = await client.fetchLatestRelease(
        platform: installer.platform,
        includePrereleases: state.preferences.includePrereleases,
        cachedEtag: isManual ? null : state.preferences.cachedApiEtag,
      );
      if (!ref.mounted) return;

      final updatedPrefs = state.preferences.copyWith(
        lastCheckedAt: clock(),
        cachedApiEtag: result.etag ?? state.preferences.cachedApiEtag,
      );
      await store.write(updatedPrefs);
      if (!ref.mounted) return;

      if (!isManual && result.notModified) {
        final existing = state.availableRelease;
        final stillNewer =
            existing != null && existing.version.isNewerThan(currentVersion);
        state = state.copyWith(
          preferences: updatedPrefs,
          status: stillNewer ? UpdateStatus.available : UpdateStatus.idle,
          isManualCheck: false,
          clearAvailableRelease: !stillNewer,
        );
        return;
      }

      final candidate = result.release;
      if (candidate != null && candidate.version.isNewerThan(currentVersion)) {
        final keepDownloadedPath =
            state.availableRelease?.tag == candidate.tag
            ? state.downloadedFilePath
            : null;
        state = state.copyWith(
          preferences: updatedPrefs,
          status: UpdateStatus.available,
          isManualCheck: isManual,
          availableRelease: candidate,
          downloadedFilePath: keepDownloadedPath,
          clearDownloadedFilePath: keepDownloadedPath == null,
          receivedBytes: 0,
          clearTotalBytes: true,
          clearError: true,
        );
      } else {
        state = state.copyWith(
          preferences: updatedPrefs,
          status: isManual ? UpdateStatus.upToDate : UpdateStatus.idle,
          isManualCheck: isManual,
          clearAvailableRelease: true,
          clearDownloadedFilePath: true,
          receivedBytes: 0,
          clearTotalBytes: true,
          clearError: true,
        );
      }
    } on UpdateException catch (e) {
      if (!ref.mounted) return;
      if (isManual) {
        state = state.copyWith(
          status: UpdateStatus.error,
          isManualCheck: true,
          errorCode: e.code,
          errorDetail: e.detail,
        );
      } else {
        state = state.copyWith(
          status: state.availableRelease != null
              ? UpdateStatus.available
              : UpdateStatus.idle,
          isManualCheck: false,
          clearError: true,
        );
      }
    } catch (e) {
      if (!ref.mounted) return;
      if (isManual) {
        state = state.copyWith(
          status: UpdateStatus.error,
          isManualCheck: true,
          errorCode: UpdateErrorCode.networkError,
          errorDetail: e.toString(),
        );
      } else {
        state = state.copyWith(
          status: state.availableRelease != null
              ? UpdateStatus.available
              : UpdateStatus.idle,
          isManualCheck: false,
          clearError: true,
        );
      }
    }
  }

  /// Downloads (if supported by platform), verifies SHA-256, and triggers installation.
  Future<UpdateInstallResult?> startUpdate({
    Future<void> Function()? onBeforeExit,
  }) async {
    await ensureInitialized();
    if (!ref.mounted) return null;

    final release = state.availableRelease;
    if (release == null || state.isBusy) return null;

    final installer = ref.read(platformUpdateInstallerProvider);
    final downloader = ref.read(updateDownloaderProvider);

    try {
      String? packagePath;
      if (installer.supportsInAppDownload) {
        final cancelToken = UpdateCancelToken();
        _activeCancelToken = cancelToken;

        state = state.copyWith(
          status: UpdateStatus.downloading,
          receivedBytes: 0,
          totalBytes: release.asset.size,
          clearError: true,
          clearInstallResult: true,
        );

        packagePath = await downloader.downloadAndVerify(
          asset: release.asset,
          cancelToken: cancelToken,
          onProgress: (received, total) {
            if (!ref.mounted) return;
            state = state.copyWith(
              status: UpdateStatus.downloading,
              receivedBytes: received,
              totalBytes: total ?? state.totalBytes,
            );
          },
          onVerifying: () {
            if (!ref.mounted) return;
            state = state.copyWith(status: UpdateStatus.verifying);
          },
        );
        _activeCancelToken = null;
        if (!ref.mounted) return null;
      }

      state = state.copyWith(
        status: UpdateStatus.installing,
        downloadedFilePath: packagePath,
        clearError: true,
      );

      final result = await installer.install(
        release: release,
        downloadedFilePath: packagePath,
        onBeforeExit: onBeforeExit,
      );
      if (!ref.mounted) return result;

      final nextStatus = switch (result.outcome) {
        UpdateInstallOutcome.permissionRequested => UpdateStatus.readyToInstall,
        UpdateInstallOutcome.launchedInstaller ||
        UpdateInstallOutcome.restartingForUpdate ||
        UpdateInstallOutcome.openedManualPackage ||
        UpdateInstallOutcome.openedExternalPage ||
        UpdateInstallOutcome.readOnlyDirectoryFallback =>
          UpdateStatus.completedManualAction,
      };

      state = state.copyWith(
        status: nextStatus,
        downloadedFilePath: result.filePath ?? packagePath,
        installResult: result,
        clearError: true,
      );
      return result;
    } on UpdateException catch (e) {
      _activeCancelToken = null;
      if (!ref.mounted) return null;
      if (e.code == UpdateErrorCode.downloadCancelled) {
        state = state.copyWith(
          status: UpdateStatus.available,
          receivedBytes: 0,
          clearTotalBytes: true,
          clearError: true,
        );
        return null;
      }
      state = state.copyWith(
        status: UpdateStatus.error,
        errorCode: e.code,
        errorDetail: e.detail,
      );
      return null;
    } catch (e) {
      _activeCancelToken = null;
      if (!ref.mounted) return null;
      state = state.copyWith(
        status: UpdateStatus.error,
        errorCode: UpdateErrorCode.installFailed,
        errorDetail: e.toString(),
      );
      return null;
    }
  }

  void cancelDownload() {
    _activeCancelToken?.cancel();
  }

  Future<void> ignoreAvailableVersion() async {
    await ensureInitialized();
    final release = state.availableRelease;
    if (release == null || !ref.mounted) return;

    final updated = state.preferences.copyWith(
      ignoredVersionTag: release.version.tag,
    );
    await ref.read(updatePreferencesStoreProvider).write(updated);
    if (!ref.mounted) return;
    state = state.copyWith(preferences: updated);
  }

  Future<void> setAutoCheckEnabled(bool enabled) async {
    await ensureInitialized();
    if (!ref.mounted) return;
    final updated = state.preferences.copyWith(autoCheckEnabled: enabled);
    await ref.read(updatePreferencesStoreProvider).write(updated);
    if (!ref.mounted) return;
    state = state.copyWith(preferences: updated);
  }

  Future<void> setIncludePrereleases(bool enabled) async {
    await ensureInitialized();
    if (!ref.mounted) return;
    final updated = state.preferences.copyWith(
      includePrereleases: enabled,
      clearCachedApiEtag: true,
      clearIgnoredVersionTag: true,
    );
    await ref.read(updatePreferencesStoreProvider).write(updated);
    if (!ref.mounted) return;

    final dropPrereleaseOffer =
        !enabled && (state.availableRelease?.isPrerelease ?? false);
    state = state.copyWith(
      preferences: updated,
      status: dropPrereleaseOffer ? UpdateStatus.idle : state.status,
      clearAvailableRelease: dropPrereleaseOffer,
      clearDownloadedFilePath: dropPrereleaseOffer,
      clearInstallResult: dropPrereleaseOffer,
    );
  }

  Future<void> openReleasePage() async {
    final release = state.availableRelease;
    final uri = release?.releaseUrl ??
        Uri.parse(
          'https://github.com/${GitHubReleaseClient.defaultRepoOwner}/${GitHubReleaseClient.defaultRepoName}/releases',
        );
    await ref.read(updateUrlLauncherProvider)(uri);
  }

  Future<void> revealDownloadedFile() async {
    final path = state.downloadedFilePath ?? state.installResult?.filePath;
    if (path == null || path.isEmpty) return;
    await ref.read(platformUpdateInstallerProvider).revealInFileManager(path);
  }
}

final updateProvider = NotifierProvider<UpdateController, UpdateState>(
  UpdateController.new,
);
