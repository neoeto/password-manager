import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:url_launcher/url_launcher.dart';

import 'update_models.dart';

/// Platform-specific installer abstraction after release verification (or external handoff on iOS).
abstract class PlatformUpdateInstaller {
  UpdateTargetPlatform get platform;
  bool get supportsInAppDownload;

  Future<UpdateInstallResult> install({
    required UpdateReleaseInfo release,
    String? downloadedFilePath,
    Future<void> Function()? onBeforeExit,
  });

  Future<void> revealInFileManager(String filePath);
}

/// Creates the appropriate [PlatformUpdateInstaller] for the current runtime OS.
PlatformUpdateInstaller createPlatformUpdateInstaller() {
  switch (UpdateTargetPlatform.current()) {
    case UpdateTargetPlatform.android:
      return AndroidUpdateInstaller();
    case UpdateTargetPlatform.windows:
      return WindowsUpdateInstaller();
    case UpdateTargetPlatform.macos:
      return MacosUpdateInstaller();
    case UpdateTargetPlatform.ios:
      return IosUpdateInstaller();
    case UpdateTargetPlatform.unsupported:
      return UnsupportedUpdateInstaller();
  }
}

/// Android APK installer using native `FileProvider` + `ACTION_VIEW` MethodChannel.
class AndroidUpdateInstaller implements PlatformUpdateInstaller {
  AndroidUpdateInstaller({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(channelName);

  static const channelName = 'com.neopass/android_app_updater';
  final MethodChannel _channel;

  @override
  UpdateTargetPlatform get platform => UpdateTargetPlatform.android;

  @override
  bool get supportsInAppDownload => true;

  @override
  Future<UpdateInstallResult> install({
    required UpdateReleaseInfo release,
    String? downloadedFilePath,
    Future<void> Function()? onBeforeExit,
  }) async {
    if (downloadedFilePath == null || downloadedFilePath.isEmpty) {
      throw const UpdateException(
        UpdateErrorCode.installFailed,
        'Missing APK path',
      );
    }

    try {
      final allowed =
          await _channel.invokeMethod<bool>('canRequestPackageInstalls') ??
          true;
      if (!allowed) {
        await _channel.invokeMethod<void>('openUnknownSourcesSettings');
        return UpdateInstallResult(
          outcome: UpdateInstallOutcome.permissionRequested,
          filePath: downloadedFilePath,
        );
      }

      await _channel.invokeMethod<void>('installApk', <String, Object?>{
        'path': downloadedFilePath,
      });
      return UpdateInstallResult(
        outcome: UpdateInstallOutcome.launchedInstaller,
        filePath: downloadedFilePath,
      );
    } on PlatformException catch (e) {
      if (e.code == 'PERMISSION_REQUIRED') {
        return UpdateInstallResult(
          outcome: UpdateInstallOutcome.permissionRequested,
          filePath: downloadedFilePath,
        );
      }
      throw UpdateException(UpdateErrorCode.installFailed, e.message);
    }
  }

  @override
  Future<void> revealInFileManager(String filePath) async {}
}

/// Windows portable ZIP updater: extracts, verifies executable, locks vault, and spawns self-cleaning script.
class WindowsUpdateInstaller implements PlatformUpdateInstaller {
  WindowsUpdateInstaller({
    String? executablePathOverride,
    int? currentPidOverride,
    Future<ProcessResult> Function(
      String executable,
      List<String> arguments, {
      Map<String, String>? environment,
    })?
    processRunner,
    Future<Process> Function(
      String executable,
      List<String> arguments, {
      ProcessStartMode mode,
    })?
    processStarter,
    void Function(int code)? exitHandler,
  }) : _executablePathOverride = executablePathOverride,
       _currentPidOverride = currentPidOverride,
       _processRunner = processRunner ?? _defaultProcessRunner,
       _processStarter = processStarter ?? _defaultProcessStarter,
       _exitHandler = exitHandler ?? exit;

  static const _exeName = 'password_manager.exe';
  static const _macosQuarantineUnused = null;

  final String? _executablePathOverride;
  final int? _currentPidOverride;
  final Future<ProcessResult> Function(
    String executable,
    List<String> arguments, {
    Map<String, String>? environment,
  })
  _processRunner;
  final Future<Process> Function(
    String executable,
    List<String> arguments, {
    ProcessStartMode mode,
  })
  _processStarter;
  final void Function(int code) _exitHandler;

  static Future<ProcessResult> _defaultProcessRunner(
    String executable,
    List<String> arguments, {
    Map<String, String>? environment,
  }) {
    return Process.run(executable, arguments, environment: environment);
  }

  static Future<Process> _defaultProcessStarter(
    String executable,
    List<String> arguments, {
    ProcessStartMode mode = ProcessStartMode.detached,
  }) {
    return Process.start(executable, arguments, mode: mode);
  }

  @override
  UpdateTargetPlatform get platform => UpdateTargetPlatform.windows;

  @override
  bool get supportsInAppDownload => true;

  @override
  Future<UpdateInstallResult> install({
    required UpdateReleaseInfo release,
    String? downloadedFilePath,
    Future<void> Function()? onBeforeExit,
  }) async {
    if (downloadedFilePath == null || downloadedFilePath.isEmpty) {
      throw const UpdateException(
        UpdateErrorCode.installFailed,
        'Missing Windows ZIP path',
      );
    }

    final zipFile = File(downloadedFilePath);
    if (!await zipFile.exists()) {
      throw const UpdateException(
        UpdateErrorCode.installFailed,
        'Downloaded archive not found',
      );
    }

    final updatesDir = zipFile.parent;
    final stagingDir = Directory(
      p.join(
        updatesDir.path,
        'staging_${DateTime.now().millisecondsSinceEpoch}',
      ),
    );
    await stagingDir.create(recursive: true);

    try {
      final extractResult = await _processRunner(
        'powershell.exe',
        const [
          '-NoProfile',
          '-NonInteractive',
          '-ExecutionPolicy',
          'Bypass',
          '-Command',
          r'Expand-Archive -LiteralPath $env:NEOPASS_ZIP_PATH -DestinationPath $env:NEOPASS_STAGING_DIR -Force',
        ],
        environment: {
          'NEOPASS_ZIP_PATH': zipFile.path,
          'NEOPASS_STAGING_DIR': stagingDir.path,
        },
      );
      if (extractResult.exitCode != 0) {
        throw UpdateException(
          UpdateErrorCode.installFailed,
          'Expand-Archive failed: ${extractResult.stderr}',
        );
      }

      final extractedExe = File(p.join(stagingDir.path, _exeName));
      if (!await extractedExe.exists()) {
        throw const UpdateException(
          UpdateErrorCode.installFailed,
          'Extracted package is missing $_exeName',
        );
      }

      final appDirPath = p.dirname(
        _executablePathOverride ?? Platform.resolvedExecutable,
      );
      final writable = await _isDirectoryWritable(Directory(appDirPath));
      if (!writable) {
        await _safeDeleteDir(stagingDir);
        await revealInFileManager(zipFile.path);
        return UpdateInstallResult(
          outcome: UpdateInstallOutcome.readOnlyDirectoryFallback,
          filePath: zipFile.path,
          guidanceCommand: _macosQuarantineUnused,
        );
      }

      // Lock the vault and close SQLCipher before replacing binaries and exiting.
      if (onBeforeExit != null) {
        await onBeforeExit();
      }

      final scriptFile = File(
        p.join(
          updatesDir.parent.path,
          'neopass_apply_update_${DateTime.now().millisecondsSinceEpoch}.ps1',
        ),
      );
      await scriptFile.writeAsString(_buildApplyScript(), flush: true);

      final currentPid = _currentPidOverride ?? pid;
      await _processStarter(
        'powershell.exe',
        [
          '-NoProfile',
          '-NonInteractive',
          '-ExecutionPolicy',
          'Bypass',
          '-WindowStyle',
          'Hidden',
          '-File',
          scriptFile.path,
          '-OldPid',
          '$currentPid',
          '-StagingDir',
          stagingDir.path,
          '-TargetDir',
          appDirPath,
          '-ZipPath',
          zipFile.path,
          '-ExeName',
          _exeName,
        ],
        mode: ProcessStartMode.detached,
      );

      _exitHandler(0);
      return UpdateInstallResult(
        outcome: UpdateInstallOutcome.restartingForUpdate,
        filePath: zipFile.path,
      );
    } on UpdateException {
      await _safeDeleteDir(stagingDir);
      rethrow;
    } catch (e) {
      await _safeDeleteDir(stagingDir);
      throw UpdateException(UpdateErrorCode.installFailed, e.toString());
    }
  }

  @override
  Future<void> revealInFileManager(String filePath) async {
    try {
      await _processStarter(
        'explorer.exe',
        ['/select,${p.normalize(filePath)}'],
        mode: ProcessStartMode.detached,
      );
    } catch (_) {}
  }

  Future<bool> _isDirectoryWritable(Directory dir) async {
    final probe = File(
      p.join(
        dir.path,
        '.neopass_write_test_${_currentPidOverride ?? pid}_${DateTime.now().microsecondsSinceEpoch}',
      ),
    );
    try {
      await probe.writeAsString('ok', flush: true);
      await probe.delete();
      return true;
    } on FileSystemException {
      return false;
    }
  }

  Future<void> _safeDeleteDir(Directory dir) async {
    try {
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } catch (_) {}
  }

  @visibleForTesting
  static String buildApplyScriptForTest() => _buildApplyScript();

  static String _buildApplyScript() => r'''
param(
  [int]$OldPid,
  [string]$StagingDir,
  [string]$TargetDir,
  [string]$ZipPath,
  [string]$ExeName
)
$ErrorActionPreference = 'Stop'
for ($i = 0; $i -lt 60; $i++) {
  if (-not (Get-Process -Id $OldPid -ErrorAction SilentlyContinue)) { break }
  Start-Sleep -Milliseconds 500
}
$copied = $false
for ($attempt = 0; $attempt -lt 10; $attempt++) {
  try {
    Copy-Item -Path (Join-Path $StagingDir '*') -Destination $TargetDir -Recurse -Force
    $copied = $true
    break
  } catch {
    Start-Sleep -Milliseconds 500
  }
}
if ($copied) {
  $exePath = Join-Path $TargetDir $ExeName
  if (Test-Path $exePath) {
    Start-Process -FilePath $exePath -WorkingDirectory $TargetDir
  }
}
Remove-Item -LiteralPath $ZipPath -Force -ErrorAction SilentlyContinue
Remove-Item -LiteralPath $StagingDir -Recurse -Force -ErrorAction SilentlyContinue
Remove-Item -LiteralPath $MyInvocation.MyCommand.Path -Force -ErrorAction SilentlyContinue
''';
}

/// macOS Scheme A installer: keeps App Sandbox enabled, opens verified DMG, and shows install + xattr guidance.
class MacosUpdateInstaller implements PlatformUpdateInstaller {
  MacosUpdateInstaller({
    MethodChannel? channel,
    Future<bool> Function(Uri url)? urlLauncher,
  }) : _channel = channel ?? const MethodChannel(channelName),
       _urlLauncher = urlLauncher ?? _defaultLaunchUri;

  static const channelName = 'com.neopass/macos_app_updater';
  static const quarantineFixCommand =
      'xattr -cr /Applications/password_manager.app';

  final MethodChannel _channel;
  final Future<bool> Function(Uri url) _urlLauncher;

  static Future<bool> _defaultLaunchUri(Uri url) =>
      launchUrl(url, mode: LaunchMode.externalApplication);

  @override
  UpdateTargetPlatform get platform => UpdateTargetPlatform.macos;

  @override
  bool get supportsInAppDownload => true;

  @override
  Future<UpdateInstallResult> install({
    required UpdateReleaseInfo release,
    String? downloadedFilePath,
    Future<void> Function()? onBeforeExit,
  }) async {
    if (downloadedFilePath == null || downloadedFilePath.isEmpty) {
      throw const UpdateException(
        UpdateErrorCode.installFailed,
        'Missing DMG path',
      );
    }

    var opened = false;
    try {
      opened =
          await _channel.invokeMethod<bool>('openFile', <String, Object?>{
            'path': downloadedFilePath,
          }) ??
          false;
    } on MissingPluginException {
      opened = await _urlLauncher(Uri.file(downloadedFilePath));
    } on PlatformException {
      opened = await _urlLauncher(Uri.file(downloadedFilePath));
    }

    if (!opened) {
      await revealInFileManager(downloadedFilePath);
    }

    return UpdateInstallResult(
      outcome: UpdateInstallOutcome.openedManualPackage,
      filePath: downloadedFilePath,
      guidanceCommand: quarantineFixCommand,
    );
  }

  @override
  Future<void> revealInFileManager(String filePath) async {
    try {
      await _channel.invokeMethod<bool>('revealInFinder', <String, Object?>{
        'path': filePath,
      });
    } on MissingPluginException {
      await _urlLauncher(Uri.file(p.dirname(filePath)));
    } on PlatformException {
      await _urlLauncher(Uri.file(p.dirname(filePath)));
    }
  }
}

/// iOS sideload installer: redirects user to download the unsigned IPA or view the GitHub Release.
class IosUpdateInstaller implements PlatformUpdateInstaller {
  IosUpdateInstaller({Future<bool> Function(Uri url)? urlLauncher})
    : _urlLauncher = urlLauncher ?? _defaultLaunchUri;

  final Future<bool> Function(Uri url) _urlLauncher;

  static Future<bool> _defaultLaunchUri(Uri url) =>
      launchUrl(url, mode: LaunchMode.externalApplication);

  @override
  UpdateTargetPlatform get platform => UpdateTargetPlatform.ios;

  @override
  bool get supportsInAppDownload => false;

  @override
  Future<UpdateInstallResult> install({
    required UpdateReleaseInfo release,
    String? downloadedFilePath,
    Future<void> Function()? onBeforeExit,
  }) async {
    final launched = await _urlLauncher(release.asset.downloadUrl);
    if (!launched) {
      final fallbackLaunched = await _urlLauncher(release.releaseUrl);
      if (!fallbackLaunched) {
        throw const UpdateException(
          UpdateErrorCode.installFailed,
          'Unable to open download URL',
        );
      }
    }
    return const UpdateInstallResult(
      outcome: UpdateInstallOutcome.openedExternalPage,
    );
  }

  @override
  Future<void> revealInFileManager(String filePath) async {}
}

class UnsupportedUpdateInstaller implements PlatformUpdateInstaller {
  @override
  UpdateTargetPlatform get platform => UpdateTargetPlatform.unsupported;

  @override
  bool get supportsInAppDownload => false;

  @override
  Future<UpdateInstallResult> install({
    required UpdateReleaseInfo release,
    String? downloadedFilePath,
    Future<void> Function()? onBeforeExit,
  }) {
    throw const UpdateException(UpdateErrorCode.unsupportedPlatform);
  }

  @override
  Future<void> revealInFileManager(String filePath) async {}
}
