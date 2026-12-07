import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:password_manager/core/update/app_version.dart';
import 'package:password_manager/core/update/platform_update_installer.dart';
import 'package:password_manager/core/update/update_models.dart';

UpdateReleaseInfo _sampleRelease(String assetName, String url) {
  return UpdateReleaseInfo(
    tag: 'v1.2.0',
    version: AppVersion.parse('v1.2.0'),
    isPrerelease: false,
    releaseNotes: 'Test notes',
    releaseUrl: Uri.parse('https://github.com/neoeto/password-manager/releases/tag/v1.2.0'),
    asset: UpdateAsset(
      name: assetName,
      downloadUrl: Uri.parse(url),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AndroidUpdateInstaller', () {
    test('requests unknown sources permission when disallowed', () async {
      final calls = <String>[];
      const channel = MethodChannel(AndroidUpdateInstaller.channelName);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        if (call.method == 'canRequestPackageInstalls') return false;
        return null;
      });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding
            .instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null),
      );

      final installer = AndroidUpdateInstaller();
      final result = await installer.install(
        release: _sampleRelease(
          'neopass-v1.2.0-android.apk',
          'https://github.com/neoeto/password-manager/releases/download/v1.2.0/neopass-v1.2.0-android.apk',
        ),
        downloadedFilePath: '/tmp/neopass_updates/neopass-v1.2.0-android.apk',
      );

      expect(result.outcome, UpdateInstallOutcome.permissionRequested);
      expect(calls, ['canRequestPackageInstalls', 'openUnknownSourcesSettings']);
    });

    test('invokes installApk when permitted', () async {
      String? installedPath;
      const channel = MethodChannel(AndroidUpdateInstaller.channelName);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'canRequestPackageInstalls') return true;
        if (call.method == 'installApk') {
          installedPath = (call.arguments as Map)['path'] as String?;
        }
        return null;
      });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding
            .instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null),
      );

      final installer = AndroidUpdateInstaller();
      final result = await installer.install(
        release: _sampleRelease(
          'neopass-v1.2.0-android.apk',
          'https://github.com/neoeto/password-manager/releases/download/v1.2.0/neopass-v1.2.0-android.apk',
        ),
        downloadedFilePath: '/tmp/neopass_updates/neopass-v1.2.0-android.apk',
      );

      expect(result.outcome, UpdateInstallOutcome.launchedInstaller);
      expect(installedPath, '/tmp/neopass_updates/neopass-v1.2.0-android.apk');
    });
  });

  group('WindowsUpdateInstaller', () {
    test('extracts archive, locks vault, spawns self-cleaning updater script, and exits', () async {
      final root = await Directory.systemTemp.createTemp('neopass_win_test_');
      addTearDown(() => root.delete(recursive: true));

      final updatesDir = Directory(p.join(root.path, 'temp', 'neopass_updates'))
        ..createSync(recursive: true);
      final zipFile = File(p.join(updatesDir.path, 'neopass-v1.2.0-windows-x64.zip'))
        ..writeAsStringSync('zip-bytes');
      final appDir = Directory(p.join(root.path, 'app'))..createSync(recursive: true);
      final fakeExe = File(p.join(appDir.path, 'password_manager.exe'))
        ..writeAsStringSync('old-exe');

      final events = <String>[];
      List<String>? startedArgs;
      String? startedExe;
      int? exitCode;

      final installer = WindowsUpdateInstaller(
        executablePathOverride: fakeExe.path,
        currentPidOverride: 4321,
        processRunner: (executable, arguments, {environment}) async {
          events.add('extract');
          final staging = environment!['NEOPASS_STAGING_DIR']!;
          File(p.join(staging, 'password_manager.exe')).writeAsStringSync('new-exe');
          return ProcessResult(0, 0, '', '');
        },
        processStarter: (executable, arguments, {mode = ProcessStartMode.detached}) async {
          events.add('start:$executable');
          startedExe = executable;
          startedArgs = arguments;
          return Process.start('true', const []);
        },
        exitHandler: (code) {
          events.add('exit:$code');
          exitCode = code;
        },
      );

      final result = await installer.install(
        release: _sampleRelease(
          'neopass-v1.2.0-windows-x64.zip',
          'https://github.com/neoeto/password-manager/releases/download/v1.2.0/neopass-v1.2.0-windows-x64.zip',
        ),
        downloadedFilePath: zipFile.path,
        onBeforeExit: () async {
          events.add('lockVault');
        },
      );

      expect(result.outcome, UpdateInstallOutcome.restartingForUpdate);
      expect(exitCode, 0);
      expect(events, ['extract', 'lockVault', 'start:powershell.exe', 'exit:0']);
      expect(startedExe, 'powershell.exe');
      expect(startedArgs, isNotNull);
      final scriptPathIndex = startedArgs!.indexOf('-File') + 1;
      final scriptContent = File(startedArgs![scriptPathIndex]).readAsStringSync();
      expect(scriptContent, contains(r'Remove-Item -LiteralPath $ZipPath'));
      expect(scriptContent, contains(r'Remove-Item -LiteralPath $StagingDir'));
      expect(scriptContent, contains(r'Remove-Item -LiteralPath $MyInvocation.MyCommand.Path'));
    });

    test('falls back to revealing ZIP when install directory is not writable', () async {
      final root = await Directory.systemTemp.createTemp('neopass_win_ro_');
      addTearDown(() => root.delete(recursive: true));

      final updatesDir = Directory(p.join(root.path, 'temp', 'neopass_updates'))
        ..createSync(recursive: true);
      final zipFile = File(p.join(updatesDir.path, 'neopass-v1.2.0-windows-x64.zip'))
        ..writeAsStringSync('zip-bytes');

      // Point executablePathOverride to a non-existent directory so probe fails with FileSystemException.
      final nonExistentExe = p.join(root.path, 'no_such_dir', 'password_manager.exe');
      String? revealedExe;
      List<String>? revealedArgs;

      final installer = WindowsUpdateInstaller(
        executablePathOverride: nonExistentExe,
        processRunner: (executable, arguments, {environment}) async {
          final staging = environment!['NEOPASS_STAGING_DIR']!;
          File(p.join(staging, 'password_manager.exe')).writeAsStringSync('new-exe');
          return ProcessResult(0, 0, '', '');
        },
        processStarter: (executable, arguments, {mode = ProcessStartMode.detached}) async {
          revealedExe = executable;
          revealedArgs = arguments;
          return Process.start('true', const []);
        },
      );

      final result = await installer.install(
        release: _sampleRelease(
          'neopass-v1.2.0-windows-x64.zip',
          'https://github.com/neoeto/password-manager/releases/download/v1.2.0/neopass-v1.2.0-windows-x64.zip',
        ),
        downloadedFilePath: zipFile.path,
      );

      expect(result.outcome, UpdateInstallOutcome.readOnlyDirectoryFallback);
      expect(revealedExe, 'explorer.exe');
      expect(revealedArgs?.single, contains('/select,'));
    });
  });

  group('MacosUpdateInstaller & IosUpdateInstaller', () {
    test('MacosUpdateInstaller opens DMG and returns xattr guidance command', () async {
      String? openedPath;
      const channel = MethodChannel(MacosUpdateInstaller.channelName);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'openFile') {
          openedPath = (call.arguments as Map)['path'] as String?;
          return true;
        }
        return true;
      });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding
            .instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null),
      );

      final installer = MacosUpdateInstaller();
      final result = await installer.install(
        release: _sampleRelease(
          'neopass-v1.2.0-macos-unsigned.dmg',
          'https://github.com/neoeto/password-manager/releases/download/v1.2.0/neopass-v1.2.0-macos-unsigned.dmg',
        ),
        downloadedFilePath: '/tmp/neopass_updates/neopass-v1.2.0-macos-unsigned.dmg',
      );

      expect(openedPath, '/tmp/neopass_updates/neopass-v1.2.0-macos-unsigned.dmg');
      expect(result.outcome, UpdateInstallOutcome.openedManualPackage);
      expect(result.guidanceCommand, MacosUpdateInstaller.quarantineFixCommand);
    });

    test('IosUpdateInstaller launches external download URL', () async {
      Uri? launchedUri;
      final installer = IosUpdateInstaller(
        urlLauncher: (uri) async {
          launchedUri = uri;
          return true;
        },
      );

      expect(installer.supportsInAppDownload, isFalse);
      final result = await installer.install(
        release: _sampleRelease(
          'neopass-v1.2.0-ios-unsigned.ipa',
          'https://github.com/neoeto/password-manager/releases/download/v1.2.0/neopass-v1.2.0-ios-unsigned.ipa',
        ),
      );

      expect(result.outcome, UpdateInstallOutcome.openedExternalPage);
      expect(
        launchedUri.toString(),
        'https://github.com/neoeto/password-manager/releases/download/v1.2.0/neopass-v1.2.0-ios-unsigned.ipa',
      );
    });
  });
}
