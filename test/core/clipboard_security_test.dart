import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:password_manager/core/security/clipboard_security_preferences.dart';
import 'package:password_manager/core/security/platform_secure_clipboard.dart';
import 'package:password_manager/core/security/secure_clipboard_service.dart';

class _FakePlatformSecureClipboard implements PlatformSecureClipboard {
  int nextToken = 1;
  String? currentText;
  String? currentToken;
  bool? lastSensitive;
  int? lastClearAfterSeconds;
  int writeCalls = 0;
  int clearIfMatchesCalls = 0;

  @override
  Future<ClipboardWriteResult> write({
    required String text,
    required bool sensitive,
    int? clearAfterSeconds,
  }) async {
    writeCalls++;
    lastSensitive = sensitive;
    lastClearAfterSeconds = clearAfterSeconds;
    currentText = text;
    currentToken = 'tok-${nextToken++}';
    return ClipboardWriteResult(
      token: currentToken,
      markedSensitive: sensitive,
      nativeAutoClear: false,
    );
  }

  void simulateExternalCopy(String text) {
    currentText = text;
    currentToken = 'ext-${nextToken++}';
  }

  @override
  Future<bool> clearIfMatches({String? token, String? expectedSha256}) async {
    clearIfMatchesCalls++;
    if (token == null || token != currentToken) {
      return false;
    }
    if (expectedSha256 != null &&
        currentText != null &&
        clipboardTextSha256(currentText!) != expectedSha256) {
      return false;
    }
    currentText = null;
    currentToken = null;
    return true;
  }
}

class _MemoryClipboardPreferencesStore implements ClipboardPreferencesStore {
  _MemoryClipboardPreferencesStore([ClipboardSecurityPreferences? initial])
    : stored = initial;

  ClipboardSecurityPreferences? stored;

  @override
  Future<ClipboardSecurityPreferences> read() async {
    return stored ?? const ClipboardSecurityPreferences();
  }

  @override
  Future<void> write(ClipboardSecurityPreferences preferences) async {
    stored = preferences;
  }
}

class _DelayedClipboardPreferencesStore implements ClipboardPreferencesStore {
  _DelayedClipboardPreferencesStore(this._future);

  final Future<ClipboardSecurityPreferences> _future;
  ClipboardSecurityPreferences? written;

  @override
  Future<ClipboardSecurityPreferences> read() => _future;

  @override
  Future<void> write(ClipboardSecurityPreferences preferences) async {
    written = preferences;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ClipboardSecurityPreferences', () {
    test('provides expected defaults and normalizes invalid durations', () {
      const defaults = ClipboardSecurityPreferences();
      expect(defaults.autoClearSeconds, 30);
      expect(defaults.markAsSensitive, isTrue);
      expect(defaults.clearOnLock, isTrue);

      expect(ClipboardSecurityPreferences.normalizeAutoClearSeconds(15), 15);
      expect(ClipboardSecurityPreferences.normalizeAutoClearSeconds(30), 30);
      expect(ClipboardSecurityPreferences.normalizeAutoClearSeconds(60), 60);
      expect(ClipboardSecurityPreferences.normalizeAutoClearSeconds(120), 120);
      expect(ClipboardSecurityPreferences.normalizeAutoClearSeconds(0), 0);
      expect(ClipboardSecurityPreferences.normalizeAutoClearSeconds(999), 30);
      expect(ClipboardSecurityPreferences.normalizeAutoClearSeconds(null), 30);

      final parsed = ClipboardSecurityPreferences.fromJson({
        'autoClearSeconds': 60,
        'markAsSensitive': false,
        'clearOnLock': false,
      });
      expect(parsed.autoClearSeconds, 60);
      expect(parsed.markAsSensitive, isFalse);
      expect(parsed.clearOnLock, isFalse);
      expect(
        ClipboardSecurityPreferences.fromJson(parsed.toJson()),
        equals(parsed),
      );
    });
  });

  group('FileClipboardPreferencesStore', () {
    test('reads defaults on missing/corrupt files and persists updates', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'neopass_clipboard_prefs_',
      );
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final store = FileClipboardPreferencesStore(
        directoryProvider: () async => tempDir,
      );

      expect(await store.read(), const ClipboardSecurityPreferences());

      const updated = ClipboardSecurityPreferences(
        autoClearSeconds: 60,
        markAsSensitive: false,
        clearOnLock: false,
      );
      await store.write(updated);
      expect(await store.read(), updated);

      final file = File('${tempDir.path}/clipboard_preferences.json');
      await file.writeAsString('{not-valid-json');
      expect(await store.read(), const ClipboardSecurityPreferences());
    });
  });

  group('ClipboardPreferencesNotifier', () {
    test('loads stored preferences and preserves late user edits', () async {
      final completer = Completer<ClipboardSecurityPreferences>();
      final store = _DelayedClipboardPreferencesStore(completer.future);
      final container = ProviderContainer(
        overrides: [clipboardPreferencesStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);

      expect(
        container.read(clipboardPreferencesProvider),
        const ClipboardSecurityPreferences(),
      );

      await container
          .read(clipboardPreferencesProvider.notifier)
          .setAutoClearSeconds(120);
      expect(container.read(clipboardPreferencesProvider).autoClearSeconds, 120);
      expect(store.written?.autoClearSeconds, 120);

      completer.complete(
        const ClipboardSecurityPreferences(
          autoClearSeconds: 15,
          markAsSensitive: false,
          clearOnLock: false,
        ),
      );
      await Future<void>.delayed(Duration.zero);

      // Late async initial read must not override explicit user edit
      expect(container.read(clipboardPreferencesProvider).autoClearSeconds, 120);
    });

    test('persists individual toggle updates via store', () async {
      final store = _MemoryClipboardPreferencesStore(
        const ClipboardSecurityPreferences(autoClearSeconds: 15),
      );
      final container = ProviderContainer(
        overrides: [clipboardPreferencesStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);

      expect(
        container.read(clipboardPreferencesProvider).autoClearSeconds,
        30,
      );
      await Future<void>.delayed(Duration.zero);
      expect(container.read(clipboardPreferencesProvider).autoClearSeconds, 15);

      await container
          .read(clipboardPreferencesProvider.notifier)
          .setMarkAsSensitive(false);
      await container
          .read(clipboardPreferencesProvider.notifier)
          .setClearOnLock(false);

      expect(store.stored?.markAsSensitive, isFalse);
      expect(store.stored?.clearOnLock, isFalse);
    });
  });

  group('SecureClipboardService', () {
    test('copySensitive marks sensitive and auto-clears after timeout', () async {
      final platform = _FakePlatformSecureClipboard();
      var prefs = const ClipboardSecurityPreferences(autoClearSeconds: 1);
      final service = SecureClipboardService(
        platform: platform,
        readPreferences: () => prefs,
      );
      addTearDown(service.dispose);

      final outcome = await service.copySensitive('s3cr3t!');
      expect(outcome.autoClearSeconds, 1);
      expect(outcome.markedSensitive, isTrue);
      expect(platform.currentText, 's3cr3t!');
      expect(platform.lastSensitive, isTrue);
      expect(platform.lastClearAfterSeconds, 1);
      expect(service.hasPendingSensitiveItem, isTrue);

      await Future<void>.delayed(const Duration(milliseconds: 1150));
      expect(platform.currentText, isNull);
      expect(platform.clearIfMatchesCalls, 1);
      expect(service.hasPendingSensitiveItem, isFalse);
    });

    test('respects markAsSensitive=false', () async {
      final platform = _FakePlatformSecureClipboard();
      final service = SecureClipboardService(
        platform: platform,
        readPreferences: () => const ClipboardSecurityPreferences(
          autoClearSeconds: 0,
          markAsSensitive: false,
        ),
      );
      addTearDown(service.dispose);

      final outcome = await service.copySensitive('pw123');
      expect(outcome.markedSensitive, isFalse);
      expect(outcome.autoClearSeconds, 0);
      expect(platform.lastSensitive, isFalse);
      expect(platform.lastClearAfterSeconds, isNull);
      expect(service.hasActiveTimer, isFalse);
      expect(service.hasPendingSensitiveItem, isTrue);
    });

    test('autoClearSeconds=0 does not schedule timer but clears on lock if enabled', () async {
      final platform = _FakePlatformSecureClipboard();
      var prefs = const ClipboardSecurityPreferences(
        autoClearSeconds: 0,
        clearOnLock: true,
      );
      final service = SecureClipboardService(
        platform: platform,
        readPreferences: () => prefs,
      );
      addTearDown(service.dispose);

      await service.copySensitive('forever-until-lock');
      expect(service.hasActiveTimer, isFalse);
      expect(platform.currentText, 'forever-until-lock');

      final cleared = await service.onVaultLocked();
      expect(cleared, isTrue);
      expect(platform.currentText, isNull);
    });

    test('onVaultLocked skips clearing when clearOnLock=false', () async {
      final platform = _FakePlatformSecureClipboard();
      final service = SecureClipboardService(
        platform: platform,
        readPreferences: () => const ClipboardSecurityPreferences(
          autoClearSeconds: 30,
          clearOnLock: false,
        ),
      );
      addTearDown(service.dispose);

      await service.copySensitive('keep-after-lock');
      final cleared = await service.onVaultLocked();
      expect(cleared, isFalse);
      expect(platform.currentText, 'keep-after-lock');
    });

    test('second copySensitive cancels first timer and only clears latest', () async {
      final platform = _FakePlatformSecureClipboard();
      final service = SecureClipboardService(
        platform: platform,
        readPreferences: () => const ClipboardSecurityPreferences(
          autoClearSeconds: 1,
        ),
      );
      addTearDown(service.dispose);

      await service.copySensitive('first');
      await Future<void>.delayed(const Duration(milliseconds: 500));
      await service.copySensitive('second');

      await Future<void>.delayed(const Duration(milliseconds: 650));
      // First timer would have fired by now, but second must still be intact
      expect(platform.currentText, 'second');

      await Future<void>.delayed(const Duration(milliseconds: 550));
      expect(platform.currentText, isNull);
    });

    test('copyPlain cancels pending sensitive timer and never clears plain text', () async {
      final platform = _FakePlatformSecureClipboard();
      final service = SecureClipboardService(
        platform: platform,
        readPreferences: () => const ClipboardSecurityPreferences(
          autoClearSeconds: 1,
        ),
      );
      addTearDown(service.dispose);

      await service.copySensitive('secret-pw');
      expect(service.hasActiveTimer, isTrue);

      await service.copyPlain('alice@example.com');
      expect(service.hasActiveTimer, isFalse);
      expect(service.hasPendingSensitiveItem, isFalse);
      expect(platform.lastSensitive, isFalse);
      expect(platform.currentText, 'alice@example.com');

      await Future<void>.delayed(const Duration(milliseconds: 1150));
      expect(platform.currentText, 'alice@example.com');
      expect(platform.clearIfMatchesCalls, 0);
    });

    test('does not clobber externally modified clipboard', () async {
      final platform = _FakePlatformSecureClipboard();
      final service = SecureClipboardService(
        platform: platform,
        readPreferences: () => const ClipboardSecurityPreferences(
          autoClearSeconds: 1,
        ),
      );
      addTearDown(service.dispose);

      await service.copySensitive('my-password');
      platform.simulateExternalCopy('user-copied-elsewhere');

      await Future<void>.delayed(const Duration(milliseconds: 1150));
      expect(platform.clearIfMatchesCalls, 1);
      expect(platform.currentText, 'user-copied-elsewhere');
    });

    test('onAppResumed clears immediately when expired or reschedules remaining', () async {
      final platform = _FakePlatformSecureClipboard();
      var currentTime = DateTime(2026, 12, 7, 12, 0, 0);
      final service = SecureClipboardService(
        platform: platform,
        readPreferences: () => const ClipboardSecurityPreferences(
          autoClearSeconds: 30,
        ),
        now: () => currentTime,
      );
      addTearDown(service.dispose);

      await service.copySensitive('resume-secret');
      expect(platform.currentText, 'resume-secret');

      // Advance 10s (< 30s): should stay and reschedule remaining 20s
      currentTime = currentTime.add(const Duration(seconds: 10));
      await service.onAppResumed();
      expect(platform.currentText, 'resume-secret');
      expect(service.hasActiveTimer, isTrue);

      // Advance past expiry (31s total): should clear immediately on resume
      currentTime = currentTime.add(const Duration(seconds: 21));
      await service.onAppResumed();
      expect(platform.currentText, isNull);
      expect(service.hasPendingSensitiveItem, isFalse);
    });

    test('onPreferencesChanged to autoClearSeconds=0 cancels timer but keeps lock clear', () async {
      final platform = _FakePlatformSecureClipboard();
      var prefs = const ClipboardSecurityPreferences(autoClearSeconds: 15);
      final service = SecureClipboardService(
        platform: platform,
        readPreferences: () => prefs,
      );
      addTearDown(service.dispose);

      await service.copySensitive('pw-switch');
      expect(service.hasActiveTimer, isTrue);

      prefs = prefs.copyWith(autoClearSeconds: 0);
      service.onPreferencesChanged(prefs);
      expect(service.hasActiveTimer, isFalse);
      expect(service.hasPendingSensitiveItem, isTrue);

      expect(await service.onVaultLocked(), isTrue);
      expect(platform.currentText, isNull);
    });
  });

  group('MethodChannelSecureClipboard', () {
    test('forwards write and clearIfMatches over MethodChannel', () async {
      const channel = MethodChannel(MethodChannelSecureClipboard.channelName);
      final recorded = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        recorded.add(call);
        if (call.method == 'write') {
          return {
            'token': '99',
            'markedSensitive': true,
            'nativeAutoClear': true,
          };
        }
        if (call.method == 'clearIfMatches') {
          return true;
        }
        return null;
      });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding
            .instance
            .defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null),
      );

      final clipboard = MethodChannelSecureClipboard();
      final writeResult = await clipboard.write(
        text: 'otp-123456',
        sensitive: true,
        clearAfterSeconds: 30,
      );
      expect(writeResult.token, '99');
      expect(writeResult.markedSensitive, isTrue);
      expect(writeResult.nativeAutoClear, isTrue);

      final cleared = await clipboard.clearIfMatches(
        token: '99',
        expectedSha256: clipboardTextSha256('otp-123456'),
      );
      expect(cleared, isTrue);
      expect(recorded.map((c) => c.method), ['write', 'clearIfMatches']);
      expect(recorded.first.arguments, {
        'text': 'otp-123456',
        'sensitive': true,
        'clearAfterSeconds': 30,
      });
    });

    test('falls back to Flutter Clipboard on MissingPluginException', () async {
      const platformChannel = SystemChannels.platform;
      String? systemClipboardText;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(platformChannel, (call) async {
        if (call.method == 'Clipboard.setData') {
          systemClipboardText = (call.arguments as Map)['text'] as String?;
          return null;
        }
        if (call.method == 'Clipboard.getData') {
          return systemClipboardText == null
              ? null
              : {'text': systemClipboardText};
        }
        return null;
      });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding
            .instance
            .defaultBinaryMessenger
            .setMockMethodCallHandler(platformChannel, null),
      );

      final clipboard = MethodChannelSecureClipboard(
        channel: const MethodChannel('com.neopass/unregistered_test_channel'),
      );

      final writeResult = await clipboard.write(
        text: 'fallback-pw',
        sensitive: true,
      );
      expect(writeResult.token, isNull);
      expect(writeResult.markedSensitive, isFalse);
      expect(systemClipboardText, 'fallback-pw');

      // Mismatched hash must not clear
      final wrongCleared = await clipboard.clearIfMatches(
        expectedSha256: clipboardTextSha256('different-text'),
      );
      expect(wrongCleared, isFalse);
      expect(systemClipboardText, 'fallback-pw');

      // Matching hash clears clipboard
      final matchedCleared = await clipboard.clearIfMatches(
        expectedSha256: clipboardTextSha256('fallback-pw'),
      );
      expect(matchedCleared, isTrue);
      expect(systemClipboardText, '');
    });
  });
}
