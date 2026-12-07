import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:password_manager/core/update/app_version.dart';

void main() {
  group('AppVersion', () {
    test('parses standard, v-prefixed, 2-part, prerelease, and build numbers', () {
      final v1 = AppVersion.parse('1.0.0+1');
      expect(v1.major, 1);
      expect(v1.minor, 0);
      expect(v1.patch, 0);
      expect(v1.prerelease, isEmpty);
      expect(v1.buildNumber, 1);
      expect(v1.tag, 'v1.0.0');
      expect(v1.displayVersion, 'v1.0.0 (Build 1)');

      final v2 = AppVersion.parse('v2.3.4-beta.1+42');
      expect(v2.major, 2);
      expect(v2.minor, 3);
      expect(v2.patch, 4);
      expect(v2.prerelease, ['beta', '1']);
      expect(v2.buildNumber, 42);
      expect(v2.isPrerelease, isTrue);
      expect(v2.tag, 'v2.3.4-beta.1');

      final twoPart = AppVersion.parse('v1.5');
      expect(twoPart.major, 1);
      expect(twoPart.minor, 5);
      expect(twoPart.patch, 0);
      expect(twoPart.tag, 'v1.5.0');
    });

    test('rejects invalid version strings', () {
      expect(AppVersion.tryParse(''), isNull);
      expect(AppVersion.tryParse('v'), isNull);
      expect(AppVersion.tryParse('1.2.3-'), isNull);
      expect(AppVersion.tryParse('1.2.3+'), isNull);
      expect(AppVersion.tryParse('1.2.3.4'), isNull);
      expect(AppVersion.tryParse('abc'), isNull);
      expect(AppVersion.tryParse('1.2.3-beta..1'), isNull);
    });

    test('follows SemVer precedence and ignores buildNumber differences', () {
      final ordered = [
        AppVersion.parse('1.0.0-alpha'),
        AppVersion.parse('1.0.0-alpha.1'),
        AppVersion.parse('1.0.0-alpha.beta'),
        AppVersion.parse('1.0.0-beta'),
        AppVersion.parse('1.0.0-beta.2'),
        AppVersion.parse('1.0.0-beta.11'),
        AppVersion.parse('1.0.0-rc.1'),
        AppVersion.parse('1.0.0'),
        AppVersion.parse('1.0.1'),
        AppVersion.parse('1.1.0'),
        AppVersion.parse('2.0.0'),
      ];

      for (var i = 0; i < ordered.length; i++) {
        for (var j = i + 1; j < ordered.length; j++) {
          expect(
            ordered[j].isNewerThan(ordered[i]),
            isTrue,
            reason: '${ordered[j]} should be newer than ${ordered[i]}',
          );
          expect(
            ordered[i].isNewerThan(ordered[j]),
            isFalse,
            reason: '${ordered[i]} should NOT be newer than ${ordered[j]}',
          );
        }
      }

      // Build number differences must not cause infinite update prompts for same tag.
      final local = AppVersion.parse('1.0.0+1');
      final remote = AppVersion.parse('v1.0.0+99');
      expect(remote.compareTo(local), 0);
      expect(remote.isNewerThan(local), isFalse);
    });

    test('readCurrentAppVersion uses releaseTagOverride and handles MissingPluginException', () async {
      final withTag = await readCurrentAppVersion(
        releaseTagOverride: 'v1.4.0-rc.2',
        packageInfoLoader: () async => PackageInfo(
          appName: 'NeoPass',
          packageName: 'com.example.password_manager',
          version: '1.4.0',
          buildNumber: '88',
          buildSignature: '',
        ),
      );
      expect(withTag.tag, 'v1.4.0-rc.2');
      expect(withTag.buildNumber, 88);

      final fallback = await readCurrentAppVersion(
        packageInfoLoader: () async => throw MissingPluginException(),
      );
      expect(fallback.tag, 'v1.0.0');
      expect(fallback.buildNumber, 1);
    });
  });
}
