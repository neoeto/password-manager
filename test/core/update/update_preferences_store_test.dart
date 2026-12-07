import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:password_manager/core/update/update_models.dart';
import 'package:password_manager/core/update/update_preferences_store.dart';

void main() {
  group('FileUpdatePreferencesStore', () {
    test('returns defaults when file does not exist and persists round-trip atomically', () async {
      final tempDir = await Directory.systemTemp.createTemp('neopass_prefs_');
      addTearDown(() => tempDir.delete(recursive: true));

      final store = FileUpdatePreferencesStore(
        directoryProvider: () async => tempDir,
      );

      final initial = await store.read();
      expect(initial.autoCheckEnabled, isTrue);
      expect(initial.includePrereleases, isFalse);
      expect(initial.ignoredVersionTag, isNull);
      expect(initial.lastCheckedAt, isNull);
      expect(initial.cachedApiEtag, isNull);

      final checkedAt = DateTime.utc(2026, 12, 7, 10, 30);
      final updated = UpdatePreferences(
        autoCheckEnabled: false,
        includePrereleases: true,
        ignoredVersionTag: 'v1.2.0-rc.1',
        lastCheckedAt: checkedAt,
        cachedApiEtag: 'W/"abc123"',
      );
      await store.write(updated);

      final reloaded = await store.read();
      expect(reloaded.autoCheckEnabled, isFalse);
      expect(reloaded.includePrereleases, isTrue);
      expect(reloaded.ignoredVersionTag, 'v1.2.0-rc.1');
      expect(reloaded.lastCheckedAt, checkedAt);
      expect(reloaded.cachedApiEtag, 'W/"abc123"');
      expect(
        File(p.join(tempDir.path, 'update_preferences.json.tmp')).existsSync(),
        isFalse,
      );
    });

    test('falls back to defaults on corrupt JSON or MissingPluginException', () async {
      final tempDir = await Directory.systemTemp.createTemp('neopass_prefs_bad_');
      addTearDown(() => tempDir.delete(recursive: true));

      await File(p.join(tempDir.path, 'update_preferences.json'))
          .writeAsString('{broken json');

      final badStore = FileUpdatePreferencesStore(
        directoryProvider: () async => tempDir,
      );
      final badRead = await badStore.read();
      expect(badRead.autoCheckEnabled, isTrue);
      expect(badRead.includePrereleases, isFalse);

      final missingStore = FileUpdatePreferencesStore(
        directoryProvider: () async => throw MissingPluginException(),
      );
      final missingRead = await missingStore.read();
      expect(missingRead.autoCheckEnabled, isTrue);
      await missingStore.write(const UpdatePreferences(autoCheckEnabled: false));
    });
  });
}
