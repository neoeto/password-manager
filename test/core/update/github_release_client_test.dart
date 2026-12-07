import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:password_manager/core/update/github_release_client.dart';
import 'package:password_manager/core/update/update_models.dart';

void main() {
  group('GitHubReleaseClient', () {
    test('enforces HTTPS and trusted GitHub host allowlist', () {
      expect(
        GitHubReleaseClient.isTrustedDownloadUri(
          Uri.parse('https://github.com/neoeto/password-manager/releases/latest/download/update-manifest.json'),
        ),
        isTrue,
      );
      expect(
        GitHubReleaseClient.isTrustedDownloadUri(
          Uri.parse('https://objects.githubusercontent.com/github-production-release-asset/foo.apk'),
        ),
        isTrue,
      );
      expect(
        GitHubReleaseClient.isTrustedDownloadUri(
          Uri.parse('http://github.com/neoeto/password-manager/releases/download/v1.0.0/app.apk'),
        ),
        isFalse,
      );
      expect(
        GitHubReleaseClient.isTrustedDownloadUri(
          Uri.parse('https://evil-github.com/app.apk'),
        ),
        isFalse,
      );
      expect(
        GitHubReleaseClient.isTrustedDownloadUri(
          Uri.parse('https://example.com/app.apk'),
        ),
        isFalse,
      );
    });

    test('parses SHA256SUMS.txt with spaces or binary asterisk', () {
      const a = '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
      const b = 'fedcba9876543210fedcba9876543210fedcba9876543210fedcba9876543210';
      final parsed = GitHubReleaseClient.parseSha256Sums(
        '${a.toUpperCase()}  neopass-v1.1.0-android.apk\n'
        '$b *neopass-v1.1.0-windows-x64.zip\n'
        'invalid line\n',
      );
      expect(parsed['neopass-v1.1.0-android.apk'], a);
      expect(parsed['neopass-v1.1.0-windows-x64.zip'], b);
      expect(parsed.length, 2);
    });

    test('reads primary update-manifest.json and matches platform asset', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final base = 'http://127.0.0.1:${server.port}';
      const sha = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

      server.listen((req) {
        if (req.uri.path == '/manifest.json') {
          req.response
            ..statusCode = 200
            ..headers.contentType = ContentType.json
            ..write(jsonEncode({
              'schemaVersion': 1,
              'tag': 'v1.2.0',
              'version': '1.2.0',
              'buildNumber': 55,
              'prerelease': false,
              'publishedAt': '2026-12-07T10:00:00Z',
              'releaseUrl': '$base/releases/tag/v1.2.0',
              'notes': 'Bug fixes and improvements',
              'assets': {
                'android': {
                  'name': 'neopass-v1.2.0-android.apk',
                  'url': '$base/download/neopass-v1.2.0-android.apk',
                  'size': 2048,
                  'sha256': sha,
                },
              },
            }))
            ..close();
          return;
        }
        req.response
          ..statusCode = 404
          ..close();
      });

      final client = GitHubReleaseClient(
        manifestUriOverride: Uri.parse('$base/manifest.json'),
        apiReleasesUriOverride: Uri.parse('$base/releases'),
        trustValidator: (uri) => uri.host == '127.0.0.1',
      );

      final result = await client.fetchLatestRelease(
        platform: UpdateTargetPlatform.android,
        includePrereleases: false,
      );
      expect(result.release, isNotNull);
      expect(result.release!.tag, 'v1.2.0');
      expect(result.release!.version.buildNumber, 55);
      expect(result.release!.asset.name, 'neopass-v1.2.0-android.apk');
      expect(result.release!.asset.sha256, sha);
      expect(result.release!.releaseNotes, 'Bug fixes and improvements');
    });

    test('falls back to Releases API when manifest omits platform or prereleases enabled, and parses SHA256SUMS', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final base = 'http://127.0.0.1:${server.port}';
      const stableSha = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
      const betaSha = 'cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc';

      server.listen((req) {
        if (req.uri.path == '/manifest.json') {
          // Manifest only contains android (partial release), so macos falls back to API.
          req.response
            ..statusCode = 200
            ..write(jsonEncode({
              'schemaVersion': 1,
              'tag': 'v1.3.0',
              'assets': {
                'android': {
                  'name': 'neopass-v1.3.0-android.apk',
                  'url': '$base/download/neopass-v1.3.0-android.apk',
                  'sha256': stableSha,
                },
              },
            }))
            ..close();
          return;
        }
        if (req.uri.path == '/releases') {
          final ifNoneMatch = req.headers.value(HttpHeaders.ifNoneMatchHeader);
          if (ifNoneMatch == '"etag-1"') {
            req.response
              ..statusCode = HttpStatus.notModified
              ..close();
            return;
          }
          req.response
            ..statusCode = 200
            ..headers.set(HttpHeaders.etagHeader, '"etag-1"')
            ..write(jsonEncode([
              {
                'tag_name': 'v1.4.0-beta.1',
                'prerelease': true,
                'draft': false,
                'published_at': '2026-12-08T00:00:00Z',
                'html_url': '$base/releases/tag/v1.4.0-beta.1',
                'body': 'Beta release notes',
                'assets': [
                  {
                    'name': 'neopass-v1.4.0-beta.1-macos-unsigned.dmg',
                    'browser_download_url': '$base/download/neopass-v1.4.0-beta.1-macos-unsigned.dmg',
                    'size': 4096,
                  },
                  {
                    'name': 'SHA256SUMS.txt',
                    'browser_download_url': '$base/download/beta/SHA256SUMS.txt',
                    'size': 128,
                  },
                ],
              },
              {
                'tag_name': 'v1.2.5',
                'prerelease': false,
                'draft': false,
                'published_at': '2026-12-06T00:00:00Z',
                'html_url': '$base/releases/tag/v1.2.5',
                'body': 'Stable macOS release',
                'assets': [
                  {
                    'name': 'neopass-v1.2.5-macos-unsigned.dmg',
                    'browser_download_url': '$base/download/neopass-v1.2.5-macos-unsigned.dmg',
                    'size': 3072,
                  },
                  {
                    'name': 'SHA256SUMS.txt',
                    'browser_download_url': '$base/download/stable/SHA256SUMS.txt',
                    'size': 128,
                  },
                ],
              },
            ]))
            ..close();
          return;
        }
        if (req.uri.path == '/download/stable/SHA256SUMS.txt') {
          req.response
            ..statusCode = 200
            ..write('$stableSha  neopass-v1.2.5-macos-unsigned.dmg\n')
            ..close();
          return;
        }
        if (req.uri.path == '/download/beta/SHA256SUMS.txt') {
          req.response
            ..statusCode = 200
            ..write('$betaSha  neopass-v1.4.0-beta.1-macos-unsigned.dmg\n')
            ..close();
          return;
        }
        req.response
          ..statusCode = 404
          ..close();
      });

      final client = GitHubReleaseClient(
        manifestUriOverride: Uri.parse('$base/manifest.json'),
        apiReleasesUriOverride: Uri.parse('$base/releases'),
        trustValidator: (uri) => uri.host == '127.0.0.1',
      );

      final stableMac = await client.fetchLatestRelease(
        platform: UpdateTargetPlatform.macos,
        includePrereleases: false,
      );
      expect(stableMac.release?.tag, 'v1.2.5');
      expect(stableMac.release?.asset.sha256, stableSha);
      expect(stableMac.etag, '"etag-1"');

      final notModified = await client.fetchLatestRelease(
        platform: UpdateTargetPlatform.macos,
        includePrereleases: false,
        cachedEtag: '"etag-1"',
      );
      expect(notModified.notModified, isTrue);

      final betaMac = await client.fetchLatestRelease(
        platform: UpdateTargetPlatform.macos,
        includePrereleases: true,
      );
      expect(betaMac.release?.tag, 'v1.4.0-beta.1');
      expect(betaMac.release?.isPrerelease, isTrue);
      expect(betaMac.release?.asset.sha256, betaSha);
    });

    test('throws rateLimited on HTTP 403', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final base = 'http://127.0.0.1:${server.port}';

      server.listen((req) {
        req.response
          ..statusCode = HttpStatus.forbidden
          ..close();
      });

      final client = GitHubReleaseClient(
        manifestUriOverride: Uri.parse('$base/missing.json'),
        apiReleasesUriOverride: Uri.parse('$base/releases'),
        trustValidator: (uri) => uri.host == '127.0.0.1',
      );

      await expectLater(
        () => client.fetchLatestRelease(
          platform: UpdateTargetPlatform.windows,
          includePrereleases: false,
        ),
        throwsA(
          isA<UpdateException>().having(
            (e) => e.code,
            'code',
            UpdateErrorCode.rateLimited,
          ),
        ),
      );
    });
  });
}
