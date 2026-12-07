import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:password_manager/core/theme/app_theme.dart';
import 'package:password_manager/core/theme/theme_mode_provider.dart';
import 'package:password_manager/features/bootstrap/application/vault_controller.dart';
import 'package:password_manager/features/entries/data/vault_repository.dart';
import 'package:password_manager/features/settings/presentation/settings_screen.dart';
import 'package:password_manager/l10n/app_localizations.dart';
import 'package:password_manager/main.dart';

void main() {
  group('FileThemeModeStore', () {
    test('persists light/dark and clears file on system or null', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'neopass_theme_store_',
      );
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final store = FileThemeModeStore(directoryProvider: () async => tempDir);

      expect(await store.read(), isNull);

      await store.write('dark');
      expect(await store.read(), 'dark');

      await store.write('light');
      expect(await store.read(), 'light');

      await store.write('system');
      expect(await store.read(), isNull);
      expect(
        await File('${tempDir.path}/theme_preference.json').exists(),
        isFalse,
      );

      await store.write('dark');
      expect(await store.read(), 'dark');
      await store.write(null);
      expect(await store.read(), isNull);
    });
  });

  group('ThemeModeNotifier', () {
    test('loads initial mode from store and persists updates', () async {
      final store = _MemoryThemeModeStore(initialValue: 'light');
      final container = ProviderContainer(
        overrides: [themeModeStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);

      expect(container.read(themeModeProvider), ThemeMode.system);
      await Future<void>.delayed(Duration.zero);
      expect(container.read(themeModeProvider), ThemeMode.light);

      await container
          .read(themeModeProvider.notifier)
          .setThemeMode(ThemeMode.dark);
      expect(container.read(themeModeProvider), ThemeMode.dark);
      expect(store.storedValue, 'dark');

      await container
          .read(themeModeProvider.notifier)
          .setThemeMode(ThemeMode.system);
      expect(container.read(themeModeProvider), ThemeMode.system);
      expect(store.storedValue, isNull);
    });

    test('late initial read does not overwrite explicit user selection', () async {
      final readCompleter = Completer<String?>();
      final store = _DelayedReadThemeModeStore(readCompleter.future);
      final container = ProviderContainer(
        overrides: [themeModeStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);

      expect(container.read(themeModeProvider), ThemeMode.system);

      await container
          .read(themeModeProvider.notifier)
          .setThemeMode(ThemeMode.light);
      expect(container.read(themeModeProvider), ThemeMode.light);

      readCompleter.complete('dark');
      await Future<void>.delayed(Duration.zero);

      expect(container.read(themeModeProvider), ThemeMode.light);
    });
  });

  group('AppTheme & AppColors', () {
    test('provides light and dark ThemeData with matching AppColors', () {
      final light = AppTheme.light();
      final dark = AppTheme.dark();

      expect(light.brightness, Brightness.light);
      expect(light.extension<AppColors>(), AppColors.light);
      expect(dark.brightness, Brightness.dark);
      expect(dark.extension<AppColors>(), AppColors.dark);

      final lerped = AppColors.dark.lerp(AppColors.light, 0.5);
      expect(lerped.background, isNot(AppColors.dark.background));
      expect(lerped.background, isNot(AppColors.light.background));
      expect(AppColors.dark.lerp(null, 0.5), AppColors.dark);
    });

    testWidgets('colorsOf falls back cleanly when extension is absent', (
      tester,
    ) async {
      late AppColors resolvedLight;
      late AppColors resolvedDark;

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          home: Builder(
            builder: (context) {
              resolvedLight = AppTheme.colorsOf(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(resolvedLight, AppColors.light);

      await tester.pumpWidget(
        MaterialApp(
          key: const ValueKey('dark'),
          theme: ThemeData.dark(),
          home: Builder(
            builder: (context) {
              resolvedDark = AppTheme.colorsOf(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(resolvedDark, AppColors.dark);
    });
  });

  group('SettingsScreen theme switching & system following', () {
    testWidgets(
      'mobile SettingsScreen switches between system, light, and dark',
      (tester) async {
        tester.view.physicalSize = const Size(480, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final store = _MemoryThemeModeStore();
        final vault = _FakeVaultController();

        await tester.pumpWidget(_buildThemedApp(store: store, vault: vault));
        await tester.pumpAndSettle();

        expect(find.text('Theme mode'), findsOneWidget);

        // Switch to Light mode
        await tester.tap(find.byType(DropdownButton<ThemeMode>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Light').last);
        await tester.pumpAndSettle();

        var ctx = tester.element(find.byType(Scaffold).first);
        expect(Theme.of(ctx).brightness, Brightness.light);
        expect(AppTheme.colorsOf(ctx), AppColors.light);
        expect(store.storedValue, 'light');

        // Switch to Dark mode
        await tester.tap(find.byType(DropdownButton<ThemeMode>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Dark').last);
        await tester.pumpAndSettle();

        ctx = tester.element(find.byType(Scaffold).first);
        expect(Theme.of(ctx).brightness, Brightness.dark);
        expect(AppTheme.colorsOf(ctx), AppColors.dark);
        expect(store.storedValue, 'dark');

        // Switch back to Follow System
        await tester.tap(find.byType(DropdownButton<ThemeMode>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Follow System').last);
        await tester.pumpAndSettle();

        expect(store.storedValue, isNull);
      },
    );

    testWidgets(
      'desktop SettingsScreen switches theme mode and follows platform brightness',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
          tester.platformDispatcher.clearPlatformBrightnessTestValue();
        });

        final store = _MemoryThemeModeStore();
        final vault = _FakeVaultController();

        await tester.pumpWidget(
          _buildThemedApp(store: store, vault: vault, embedded: true),
        );
        await tester.pumpAndSettle();

        // Initially follows system (light)
        var ctx = tester.element(find.byType(Scaffold).first);
        expect(Theme.of(ctx).brightness, Brightness.light);
        expect(AppTheme.colorsOf(ctx), AppColors.light);

        // System switches to dark -> app follows automatically
        tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
        await tester.pumpAndSettle();

        ctx = tester.element(find.byType(Scaffold).first);
        expect(Theme.of(ctx).brightness, Brightness.dark);
        expect(AppTheme.colorsOf(ctx), AppColors.dark);

        // Explicit Light override wins over dark system brightness
        await tester.ensureVisible(find.byType(DropdownButton<ThemeMode>));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(DropdownButton<ThemeMode>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Light').last);
        await tester.pumpAndSettle();

        ctx = tester.element(find.byType(Scaffold).first);
        expect(Theme.of(ctx).brightness, Brightness.light);
        expect(AppTheme.colorsOf(ctx), AppColors.light);
        expect(store.storedValue, 'light');
      },
    );
  });
}

Widget _buildThemedApp({
  required ThemeModeStore store,
  required VaultController vault,
  bool embedded = false,
}) {
  return ProviderScope(
    overrides: [
      themeModeStoreProvider.overrideWithValue(store),
      vaultProvider.overrideWith((ref) => vault),
    ],
    child: Consumer(
      builder: (context, ref, _) {
        final themeMode = ref.watch(themeModeProvider);
        return MaterialApp(
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: themeMode,
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SettingsScreen(embedded: embedded),
        );
      },
    ),
  );
}

class _MemoryThemeModeStore implements ThemeModeStore {
  _MemoryThemeModeStore({String? initialValue}) : storedValue = initialValue;

  String? storedValue;

  @override
  Future<String?> read() async => storedValue;

  @override
  Future<void> write(String? value) async {
    storedValue = value;
  }
}

class _DelayedReadThemeModeStore implements ThemeModeStore {
  _DelayedReadThemeModeStore(this._readFuture);

  final Future<String?> _readFuture;
  String? storedValue;

  @override
  Future<String?> read() => _readFuture;

  @override
  Future<void> write(String? value) async {
    storedValue = value;
  }
}

class _FakeVaultController extends VaultController {
  _FakeVaultController() : super(VaultRepository()) {
    initialized = true;
    hasVault = true;
    unlocked = true;
    biometricAvailable = false;
  }
}
