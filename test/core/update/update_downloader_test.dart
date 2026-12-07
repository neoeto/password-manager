import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:password_manager/core/update/app_version.dart';
import 'package:password_manager/core/update/update_downloader.dart';
import 'package:password_manager/core/update/update_models.dart';

Future<String> _sha256Hex(List<int> bytes) async {
  final digest = await Sha256().hash(bytes);
  return digest.bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
}

void main() {
  group('UpdateDownloader', () {
    test('downloads, streams progress, verifies SHA-256, and hits cache on retry', () async {
      final tempDir = await Directory.systemTemp.createTemp('neopass_dl_');
      addTearDown(() => tempDir.delete(recursive: true));

      final payload = utf8.encode('fake-apk-binary-payload' * 1024);
      final sha = await _sha256Hex(payload);

      var requestCount = 0;
      String? seenAcceptEncoding;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((req) {
        requestCount += 1;
        seenAcceptEncoding = req.headers.value(HttpHeaders.acceptEncodingHeader);
        req.response
          ..statusCode = 200
          ..headers.contentLength = payload.length
          ..add(payload)
          ..close();
      });

      final downloader = UpdateDownloader(
        tempDirectoryProvider: () async => tempDir,
        trustValidator: (uri) => uri.host == '127.0.0.1',
      );

      final asset = UpdateAsset(
        name: 'neopass-v1.2.0-android.apk',
        downloadUrl: Uri.parse('http://127.0.0.1:${server.port}/app.apk'),
        size: payload.length,
        sha256: sha,
      );

      var verifyingCalled = false;
      var lastReceived = 0;
      final downloadedPath = await downloader.downloadAndVerify(
        asset: asset,
        onProgress: (received, total) {
          lastReceived = received;
        },
        onVerifying: () => verifyingCalled = true,
      );

      expect(requestCount, 1);
      expect(seenAcceptEncoding, 'identity');
      expect(verifyingCalled, isTrue);
      expect(lastReceived, payload.length);
      expect(File(downloadedPath).existsSync(), isTrue);
      expect(File('$downloadedPath.part').existsSync(), isFalse);

      // Second download with valid cache must skip HTTP request.
      final cachedPath = await downloader.downloadAndVerify(
        asset: asset,
        onProgress: (_, _) {},
        onVerifying: () {},
      );
      expect(cachedPath, downloadedPath);
      expect(requestCount, 1);
    });

    test('deletes .part file and throws checksumMismatch when content is tampered', () async {
      final tempDir = await Directory.systemTemp.createTemp('neopass_dl_bad_');
      addTearDown(() => tempDir.delete(recursive: true));

      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((req) {
        req.response
          ..statusCode = 200
          ..add(utf8.encode('tampered-binary'))
          ..close();
      });

      final downloader = UpdateDownloader(
        tempDirectoryProvider: () async => tempDir,
        trustValidator: (uri) => uri.host == '127.0.0.1',
      );

      await expectLater(
        () => downloader.downloadAndVerify(
          asset: UpdateAsset(
            name: 'neopass-v1.2.0-android.apk',
            downloadUrl: Uri.parse('http://127.0.0.1:${server.port}/bad.apk'),
            sha256: '0000000000000000000000000000000000000000000000000000000000000000',
          ),
          onProgress: (_, _) {},
          onVerifying: () {},
        ),
        throwsA(
          isA<UpdateException>()
              .having((e) => e.code, 'code', UpdateErrorCode.checksumMismatch)
              .having((e) => e.detail, 'detail', allOf(contains('size:'), contains('sha256:'))),
        ),
      );

      final updatesDir = Directory(p.join(tempDir.path, UpdateDownloader.updatesDirName));
      expect(updatesDir.listSync(), isEmpty);
    });

    test('rejects server Content-Length mismatch against manifest asset.size', () async {
      final tempDir = await Directory.systemTemp.createTemp('neopass_dl_size_');
      addTearDown(() => tempDir.delete(recursive: true));

      final payload = utf8.encode('short-body');
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((req) {
        req.response
          ..statusCode = 200
          ..headers.contentLength = payload.length
          ..add(payload)
          ..close();
      });

      final downloader = UpdateDownloader(
        tempDirectoryProvider: () async => tempDir,
        trustValidator: (uri) => uri.host == '127.0.0.1',
      );

      await expectLater(
        () => downloader.downloadAndVerify(
          asset: UpdateAsset(
            name: 'neopass-v1.2.0-android.apk',
            downloadUrl: Uri.parse('http://127.0.0.1:${server.port}/app.apk'),
            size: 1024,
            sha256: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
          ),
          onProgress: (_, _) {},
          onVerifying: () {},
        ),
        throwsA(
          isA<UpdateException>()
              .having((e) => e.code, 'code', UpdateErrorCode.networkError)
              .having((e) => e.detail, 'detail', contains('size mismatch')),
        ),
      );

      final updatesDir = Directory(p.join(tempDir.path, UpdateDownloader.updatesDirName));
      expect(updatesDir.listSync(), isEmpty);
    });

    test('reports incomplete chunked download as networkError instead of checksumMismatch', () async {
      final tempDir = await Directory.systemTemp.createTemp('neopass_dl_trunc_');
      addTearDown(() => tempDir.delete(recursive: true));

      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((req) {
        req.response
          ..statusCode = 200
          ..headers.chunkedTransferEncoding = true
          ..write('truncated-apk-data')
          ..close();
      });

      final downloader = UpdateDownloader(
        tempDirectoryProvider: () async => tempDir,
        trustValidator: (uri) => uri.host == '127.0.0.1',
      );

      await expectLater(
        () => downloader.downloadAndVerify(
          asset: UpdateAsset(
            name: 'neopass-v1.2.0-android.apk',
            downloadUrl: Uri.parse('http://127.0.0.1:${server.port}/chunked.apk'),
            size: 4096,
            sha256: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
          ),
          onProgress: (_, _) {},
          onVerifying: () {},
        ),
        throwsA(
          isA<UpdateException>()
              .having((e) => e.code, 'code', UpdateErrorCode.networkError)
              .having((e) => e.detail, 'detail', contains('incomplete download')),
        ),
      );

      final updatesDir = Directory(p.join(tempDir.path, UpdateDownloader.updatesDirName));
      expect(updatesDir.listSync(), isEmpty);
    });

    test('rejects compressed responses with unexpected Content-Encoding', () async {
      final tempDir = await Directory.systemTemp.createTemp('neopass_dl_gzip_');
      addTearDown(() => tempDir.delete(recursive: true));

      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((req) {
        req.response
          ..statusCode = 200
          ..headers.set(HttpHeaders.contentEncodingHeader, 'gzip')
          ..add(gzip.encode(utf8.encode('compressed-apk')))
          ..close();
      });

      final downloader = UpdateDownloader(
        tempDirectoryProvider: () async => tempDir,
        trustValidator: (uri) => uri.host == '127.0.0.1',
      );

      await expectLater(
        () => downloader.downloadAndVerify(
          asset: UpdateAsset(
            name: 'neopass-v1.2.0-android.apk',
            downloadUrl: Uri.parse('http://127.0.0.1:${server.port}/gzip.apk'),
            sha256: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
          ),
          onProgress: (_, _) {},
          onVerifying: () {},
        ),
        throwsA(
          isA<UpdateException>()
              .having((e) => e.code, 'code', UpdateErrorCode.networkError)
              .having(
                (e) => e.detail,
                'detail',
                contains('Unexpected Content-Encoding: gzip'),
              ),
        ),
      );

      final updatesDir = Directory(p.join(tempDir.path, UpdateDownloader.updatesDirName));
      expect(updatesDir.listSync(), isEmpty);
    });

    test('rejects missing checksum and untrusted hosts', () async {
      final tempDir = await Directory.systemTemp.createTemp('neopass_dl_sec_');
      addTearDown(() => tempDir.delete(recursive: true));

      final downloader = UpdateDownloader(
        tempDirectoryProvider: () async => tempDir,
      );

      await expectLater(
        () => downloader.downloadAndVerify(
          asset: UpdateAsset(
            name: 'neopass-v1.2.0-android.apk',
            downloadUrl: Uri.parse('https://evil.example.com/app.apk'),
            sha256: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
          ),
          onProgress: (_, _) {},
          onVerifying: () {},
        ),
        throwsA(
          isA<UpdateException>().having(
            (e) => e.code,
            'code',
            UpdateErrorCode.untrustedDownloadHost,
          ),
        ),
      );

      await expectLater(
        () => downloader.downloadAndVerify(
          asset: UpdateAsset(
            name: 'neopass-v1.2.0-android.apk',
            downloadUrl: Uri.parse('https://github.com/neoeto/password-manager/releases/download/v1.2.0/neopass-v1.2.0-android.apk'),
            sha256: null,
          ),
          onProgress: (_, _) {},
          onVerifying: () {},
        ),
        throwsA(
          isA<UpdateException>().having(
            (e) => e.code,
            'code',
            UpdateErrorCode.checksumMissing,
          ),
        ),
      );
    });

    test('cleanupStalePackages removes <= currentVersion, .part, and staging directories while keeping newer packages', () async {
      final tempDir = await Directory.systemTemp.createTemp('neopass_cleanup_');
      addTearDown(() => tempDir.delete(recursive: true));

      final downloader = UpdateDownloader(
        tempDirectoryProvider: () async => tempDir,
      );
      final updatesDir = await downloader.resolveUpdatesDirectory();
      await updatesDir.create(recursive: true);

      final oldInstaller = File(p.join(updatesDir.path, 'neopass-v1.0.0-android.apk'))
        ..writeAsStringSync('old');
      final currentInstaller = File(p.join(updatesDir.path, 'neopass-v1.1.0-macos-unsigned.dmg'))
        ..writeAsStringSync('current');
      final partialFile = File(p.join(updatesDir.path, 'neopass-v1.2.0-android.apk.part'))
        ..writeAsStringSync('part');
      final newerInstaller = File(p.join(updatesDir.path, 'neopass-v1.2.0-android.apk'))
        ..writeAsStringSync('newer');
      final stagingDir = Directory(p.join(updatesDir.path, 'staging_123'))
        ..createSync();
      File(p.join(stagingDir.path, 'password_manager.exe')).writeAsStringSync('exe');

      await downloader.cleanupStalePackages(
        currentVersion: AppVersion.parse('v1.1.0'),
      );

      expect(oldInstaller.existsSync(), isFalse);
      expect(currentInstaller.existsSync(), isFalse);
      expect(partialFile.existsSync(), isFalse);
      expect(stagingDir.existsSync(), isFalse);
      expect(newerInstaller.existsSync(), isTrue);
    });
  });
}
