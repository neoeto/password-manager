import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:password_manager/core/theme/app_theme.dart';
import 'package:password_manager/core/update/app_version.dart';
import 'package:password_manager/core/update/github_release_client.dart';
import 'package:password_manager/core/update/platform_update_installer.dart';
import 'package:password_manager/core/update/update_downloader.dart';
import 'package:password_manager/core/update/update_models.dart';
import 'package:password_manager/core/update/update_preferences_store.dart';
import 'package:password_manager/features/bootstrap/application/vault_controller.dart';
import 'package:password_manager/features/entries/data/vault_repository.dart';
import 'package:password_manager/features/settings/presentation/settings_screen.dart';
import 'package:password_manager/features/update/application/update_controller.dart';
import 'package:password_manager/features/update/presentation/update_dialog.dart';
import 'package:password_manager/l10n/app_localizations.dart';
import 'package:password_manager/main.dart';

class _MemoryPreferencesStore implements UpdatePreferencesStore {
  _MemoryPreferencesStore([this._prefs = const UpdatePreferences()]);

  UpdatePreferences _prefs;

  @override
  Future<UpdatePreferences> read() async => _prefs;

  @override
  Future<void> write(UpdatePreferences preferences) async {
    _prefs = preferences;
  }
}

class _FakeGitHubReleaseClient extends GitHubReleaseClient {
  _FakeGitHubReleaseClient({this.release});

  final UpdateReleaseInfo? release;
  int fetchCalls = 0;
  bool? lastIncludePrereleases;
  UpdateException? errorToThrow;

  @override
  Future<UpdateCheckResult> fetchLatestRelease({
    required UpdateTargetPlatform platform,
    required bool includePrereleases,
    String? cachedEtag,
  }) async {
    fetchCalls += 1;
    lastIncludePrereleases = includePrereleases;
    if (errorToThrow != null) {
      throw errorToThrow!;
    }
    return UpdateCheckResult(release: release, etag: '"etag-new"');
  }
}

class _FakeUpdateDownloader extends UpdateDownloader {
  _FakeUpdateDownloader();

  static const basePath = '/tmp/neopass_fake_updates';
  int cleanupCalls = 0;
  int downloadCalls = 0;
  UpdateException? errorToThrow;

  @override
  Future<void> cleanupStalePackages({required AppVersion currentVersion}) async {
    cleanupCalls += 1;
  }

  @override
  Future<String> downloadAndVerify({
    required UpdateAsset asset,
    required void Function(int received, int? total) onProgress,
    required VoidCallback onVerifying,
    UpdateCancelToken? cancelToken,
  }) async {
    downloadCalls += 1;
    if (errorToThrow != null) {
      throw errorToThrow!;
    }
    final size = asset.size ?? 1024;
    onProgress(size ~/ 2, size);
    onProgress(size, size);
    onVerifying();
    return '$basePath/${asset.name}';
  }
}

class _FakePlatformInstaller implements PlatformUpdateInstaller {
  _FakePlatformInstaller({
    required this.platform,
    required this.supportsInAppDownload,
    required this.result,
    this.invokeOnBeforeExit = false,
  });

  @override
  final UpdateTargetPlatform platform;

  @override
  final bool supportsInAppDownload;

  final UpdateInstallResult result;
  final bool invokeOnBeforeExit;
  int installCalls = 0;
  int revealCalls = 0;

  @override
  Future<UpdateInstallResult> install({
    required UpdateReleaseInfo release,
    String? downloadedFilePath,
    Future<void> Function()? onBeforeExit,
  }) async {
    installCalls += 1;
    if (invokeOnBeforeExit && onBeforeExit != null) {
      await onBeforeExit();
    }
    return result;
  }

  @override
  Future<void> revealInFileManager(String filePath) async {
    revealCalls += 1;
  }
}

class _FakeVaultController extends VaultController {
  _FakeVaultController() : super(VaultRepository()) {
    initialized = true;
    hasVault = true;
    unlocked = true;
  }

  int lockCalls = 0;

  @override
  Future<void> initialize() async {}

  @override
  void lock({bool allowBiometricAutoPrompt = false}) {
    lockCalls += 1;
    unlocked = false;
    notifyListeners();
  }
}

UpdateReleaseInfo _sampleMacRelease({
  String tag = 'v1.5.0',
  bool isPrerelease = false,
  String notes = 'Release notes',
}) {
  return UpdateReleaseInfo(
    tag: tag,
    version: AppVersion.parse(tag),
    isPrerelease: isPrerelease,
    publishedAt: DateTime.utc(2026, 12, 7, 12, 0),
    releaseNotes: notes,
    releaseUrl: Uri.parse(
      'https://github.com/neoeto/password-manager/releases/tag/$tag',
    ),
    asset: UpdateAsset(
      name: 'neopass-$tag-macos-unsigned.dmg',
      downloadUrl: Uri.parse(
        'https://github.com/neoeto/password-manager/releases/download/$tag/neopass-$tag-macos-unsigned.dmg',
      ),
      size: 2048,
      sha256: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
    ),
  );
}

void main() {
  group('UpdateController', () {
    test('respects 24h auto-check cooldown, ignore version, prerelease toggle, and locks before install', () async {
      final fakeStore = _MemoryPreferencesStore(
        const UpdatePreferences(cachedApiEtag: 'W/"old"'),
      );
      final fakeClient = _FakeGitHubReleaseClient(
        release: _sampleMacRelease(tag: 'v1.2.0'),
      );
      final fakeDownloader = _FakeUpdateDownloader();
      final fakeInstaller = _FakePlatformInstaller(
        platform: UpdateTargetPlatform.windows,
        supportsInAppDownload: true,
        invokeOnBeforeExit: true,
        result: const UpdateInstallResult(
          outcome: UpdateInstallOutcome.restartingForUpdate,
        ),
      );
      var currentTime = DateTime.utc(2026, 12, 7, 12, 0);

      final container = ProviderContainer(
        overrides: [
          updatePreferencesStoreProvider.overrideWithValue(fakeStore),
          currentAppVersionLoaderProvider.overrideWithValue(
            () async => AppVersion.parse('1.0.0+1'),
          ),
          githubReleaseClientProvider.overrideWithValue(fakeClient),
          updateDownloaderProvider.overrideWithValue(fakeDownloader),
          platformUpdateInstallerProvider.overrideWithValue(fakeInstaller),
          updateClockProvider.overrideWithValue(() => currentTime),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(updateProvider.notifier);
      await notifier.checkForUpdatesIfDue();
      expect(fakeDownloader.cleanupCalls, 1);
      expect(fakeClient.fetchCalls, 1);
      expect(container.read(updateProvider).status, UpdateStatus.available);
      expect(container.read(updateProvider).hasUnignoredUpdate, isTrue);

      // Within 24h cooldown: auto check skips.
      currentTime = currentTime.add(const Duration(hours: 6));
      await notifier.checkForUpdatesIfDue();
      expect(fakeClient.fetchCalls, 1);

      // Ignore version hides badge while manual check still reveals it.
      await notifier.ignoreAvailableVersion();
      expect(container.read(updateProvider).hasUnignoredUpdate, isFalse);

      await notifier.checkForUpdatesManually();
      expect(fakeClient.fetchCalls, 2);
      expect(container.read(updateProvider).status, UpdateStatus.available);

      // Changing prerelease toggle clears cached ETag & ignored tag.
      await notifier.setIncludePrereleases(true);
      expect(
        container.read(updateProvider).preferences.includePrereleases,
        isTrue,
      );
      expect(container.read(updateProvider).preferences.cachedApiEtag, isNull);
      expect(
        container.read(updateProvider).preferences.ignoredVersionTag,
        isNull,
      );

      // Executing update downloads, verifies, invokes onBeforeExit, and completes.
      var lockedVault = false;
      final installResult = await notifier.startUpdate(
        onBeforeExit: () async {
          lockedVault = true;
        },
      );
      expect(lockedVault, isTrue);
      expect(fakeDownloader.downloadCalls, 1);
      expect(fakeInstaller.installCalls, 1);
      expect(
        installResult?.outcome,
        UpdateInstallOutcome.restartingForUpdate,
      );
      expect(
        container.read(updateProvider).status,
        UpdateStatus.completedManualAction,
      );
    });
  });

  group('Update UI widgets', () {
    testWidgets('UpdateDialog renders available update and macOS guidance after completion', (tester) async {
      final fakeClient = _FakeGitHubReleaseClient(
        release: _sampleMacRelease(
          tag: 'v1.5.0',
          notes: 'macOS DMG update notes',
        ),
      );
      final fakeDownloader = _FakeUpdateDownloader();
      final fakeInstaller = _FakePlatformInstaller(
        platform: UpdateTargetPlatform.macos,
        supportsInAppDownload: true,
        result: const UpdateInstallResult(
          outcome: UpdateInstallOutcome.openedManualPackage,
          guidanceCommand: MacosUpdateInstaller.quarantineFixCommand,
        ),
      );
      final fakeVault = _FakeVaultController();

      final container = ProviderContainer(
        overrides: [
          vaultProvider.overrideWith((ref) => fakeVault),
          updatePreferencesStoreProvider.overrideWithValue(
            _MemoryPreferencesStore(),
          ),
          currentAppVersionLoaderProvider.overrideWithValue(
            () async => AppVersion.parse('1.0.0+1'),
          ),
          githubReleaseClientProvider.overrideWithValue(fakeClient),
          updateDownloaderProvider.overrideWithValue(fakeDownloader),
          platformUpdateInstallerProvider.overrideWithValue(fakeInstaller),
        ],
      );
      addTearDown(container.dispose);

      await container.read(updateProvider.notifier).checkForUpdatesManually();

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.dark(),
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const Scaffold(body: UpdateDialog()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Update available'), findsOneWidget);
      expect(find.text('v1.0.0 -> v1.5.0'), findsOneWidget);
      expect(find.text('macOS DMG update notes'), findsOneWidget);
      expect(find.text('Update now'), findsOneWidget);

      await tester.tap(find.text('Update now'));
      await tester.pumpAndSettle();

      expect(find.text('DMG verified and opened'), findsOneWidget);
      expect(
        find.text(MacosUpdateInstaller.quarantineFixCommand),
        findsOneWidget,
      );
      expect(find.text('Show in Finder'), findsOneWidget);

      await tester.ensureVisible(find.text('Show in Finder'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Show in Finder'));
      await tester.pump();
      expect(fakeInstaller.revealCalls, 1);
    });

    testWidgets('UpdateDialog shows SHA-256 verification error when checksum mismatches', (tester) async {
      final fakeClient = _FakeGitHubReleaseClient(
        release: _sampleMacRelease(tag: 'v1.6.0'),
      );
      final fakeDownloader = _FakeUpdateDownloader()
        ..errorToThrow = const UpdateException(
          UpdateErrorCode.checksumMismatch,
          'size: 2048 / 2048 B, sha256: 1234567890ab… != aaaaaaaaaaaa…',
        );
      final fakeInstaller = _FakePlatformInstaller(
        platform: UpdateTargetPlatform.macos,
        supportsInAppDownload: true,
        result: const UpdateInstallResult(
          outcome: UpdateInstallOutcome.openedManualPackage,
        ),
      );
      final fakeVault = _FakeVaultController();

      final container = ProviderContainer(
        overrides: [
          vaultProvider.overrideWith((ref) => fakeVault),
          updatePreferencesStoreProvider.overrideWithValue(
            _MemoryPreferencesStore(),
          ),
          currentAppVersionLoaderProvider.overrideWithValue(
            () async => AppVersion.parse('1.0.0+1'),
          ),
          githubReleaseClientProvider.overrideWithValue(fakeClient),
          updateDownloaderProvider.overrideWithValue(fakeDownloader),
          platformUpdateInstallerProvider.overrideWithValue(fakeInstaller),
        ],
      );
      addTearDown(container.dispose);

      await container.read(updateProvider.notifier).checkForUpdatesManually();

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.dark(),
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const Scaffold(body: UpdateDialog()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Update now'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('SHA-256 checksum mismatch'),
        findsOneWidget,
      );
      expect(
        find.textContaining('size: 2048 / 2048 B, sha256: 1234567890ab…'),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsOneWidget);
    });

    testWidgets('SettingsScreen displays About & updates card on desktop', (tester) async {
      tester.view.physicalSize = const Size(1280, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final fakeVault = _FakeVaultController();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            vaultProvider.overrideWith((ref) => fakeVault),
            updatePreferencesStoreProvider.overrideWithValue(
              _MemoryPreferencesStore(),
            ),
            currentAppVersionLoaderProvider.overrideWithValue(
              () async => AppVersion.parse('1.0.0+1'),
            ),
            updateDownloaderProvider.overrideWithValue(
              _FakeUpdateDownloader(),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const SettingsScreen(embedded: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('About & updates'), findsOneWidget);
      expect(find.text('Auto-check updates'), findsOneWidget);
      expect(find.text('Include pre-releases'), findsOneWidget);
      expect(find.text('Check for updates'), findsOneWidget);
    });
  });
}
