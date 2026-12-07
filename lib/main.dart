import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite_sqlcipher/sqflite.dart' as sqlcipher;
import 'package:sqlcipher_library_windows/sqlcipher_library_windows.dart';
import 'package:sqlite3/open.dart' as sqlite3_open;

import 'core/i18n/locale_provider.dart';
import 'core/i18n/localize_helpers.dart';
import 'core/layout/responsive.dart';
import 'core/security/clipboard_security_preferences.dart';
import 'core/security/secure_clipboard_service.dart';
import 'core/security/totp_service.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_mode_provider.dart';
import 'core/update/update_models.dart';
import 'features/bootstrap/application/vault_controller.dart';
import 'features/bootstrap/presentation/auth_screens.dart';
import 'features/entries/data/vault_repository.dart';
import 'features/entries/domain/vault_entry.dart';
import 'features/entries/presentation/desktop_vault_workspace.dart';
import 'features/entries/presentation/entry_screens.dart';
import 'features/generator/presentation/generator_screen.dart';
import 'features/settings/presentation/settings_screen.dart';
import 'features/sync/presentation/lan_sync_screen.dart';
import 'features/totp/presentation/authenticator_screen.dart';
import 'features/totp/presentation/qr_scanner_screen.dart';
import 'features/totp/presentation/totp_widgets.dart';
import 'features/update/application/update_controller.dart';
import 'features/update/presentation/update_dialog.dart';
import 'l10n/app_localizations.dart';

/// 全局保险库状态 Provider
final vaultProvider = ChangeNotifierProvider<VaultController>((ref) {
  final controller = VaultController(VaultRepository());
  controller.initialize();
  return controller;
});

/// Initialize the database factory for the current platform.
///
/// On Windows, `sqflite_sqlcipher` does not work because it relies on platform
/// channels. We switch to `sqflite_common_ffi` with a SQLCipher DLL loaded
/// via `dart:ffi`. On other platforms (iOS, Android, macOS), we use
/// sqflite_sqlcipher's MethodChannel-based factory for native SQLCipher.
Future<void> _initializeDatabaseFactory() async {
  if (Platform.isWindows) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    // Override the SQLite library with SQLCipher DLL (bundled via
    // sqlcipher_library_windows). This also copies OpenSSL dependency DLLs
    // to the executable directory on first launch.
    sqlite3_open.open.overrideFor(
      sqlite3_open.OperatingSystem.windows,
      openSQLCipherOnWindows,
    );
  } else {
    // Use sqflite_sqlcipher's own MethodChannel-based factory for native
    // SQLCipher support on iOS, Android, and macOS.
    databaseFactory = sqlcipher.databaseFactory;
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await _initializeDatabaseFactory();
  runApp(const ProviderScope(child: SecureVaultApp()));
}

class SecureVaultApp extends ConsumerStatefulWidget {
  const SecureVaultApp({super.key});

  @override
  ConsumerState<SecureVaultApp> createState() => _SecureVaultAppState();
}

class _SecureVaultAppState extends ConsumerState<SecureVaultApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        unawaited(ref.read(secureClipboardProvider).onAppResumed());
      case AppLifecycleState.detached:
        unawaited(ref.read(secureClipboardProvider).clearNow());
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(vaultProvider.select((v) => v.unlocked), (prev, next) {
      if (prev == true && !next) {
        unawaited(ref.read(secureClipboardProvider).onVaultLocked());
      }
    });
    ref.listen<ClipboardSecurityPreferences>(clipboardPreferencesProvider, (
      _,
      next,
    ) {
      ref.read(secureClipboardProvider).onPreferencesChanged(next);
    });

    final vault = ref.watch(vaultProvider);
    final locale = ref.watch(localeProvider);
    final themeMode = ref.watch(themeModeProvider);
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      onGenerateTitle: (context) => AppLocalizations.of(context)!.appTitle,
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      // 全局手势监听：用户任何触摸或滚动操作都重置自动锁定计时器
      builder: (context, child) {
        final content = child ?? const SizedBox.shrink();
        final overlayStyle = Theme.of(context).brightness == Brightness.dark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark;
        final body = !vault.unlocked
            ? content
            : Listener(
                behavior: HitTestBehavior.translucent,
                onPointerDown: (_) =>
                    ref.read(vaultProvider).registerActivity(),
                onPointerSignal: (_) =>
                    ref.read(vaultProvider).registerActivity(),
                child: content,
              );
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: overlayStyle,
          child: body,
        );
      },
      // 根据保险库状态决定显示哪个页面：加载中 → 创建密码 → 解锁 → 主界面
      home: switch ((vault.initialized, vault.hasVault, vault.unlocked)) {
        (false, _, _) => const LoadingScreen(),
        (true, false, _) => const SetMasterPasswordScreen(),
        (true, true, false) => const UnlockScreen(),
        _ => const VaultShell(),
      },
    );
  }
}

class LoadingScreen extends StatelessWidget {
  const LoadingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}

enum VaultNavDestination { vault, authenticator, generator, lanSync, settings }

class VaultShell extends ConsumerStatefulWidget {
  const VaultShell({super.key});

  @override
  ConsumerState<VaultShell> createState() => _VaultShellState();
}

class _VaultShellState extends ConsumerState<VaultShell> {
  var _mobileIndex = 0;
  var _destination = VaultNavDestination.vault;
  var _filterType = VaultFilterType.all;
  String? _filterCategory;
  String? _selectedEntryId;
  var _detailMode = DesktopDetailMode.read;
  var _expandTotpOnCreate = false;
  final _searchController = TextEditingController();
  final _searchFocusNode = FocusNode();
  String? _lastAutoPromptedTag;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(ref.read(updateProvider.notifier).checkForUpdatesIfDue());
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _focusSearch() {
    ref.read(vaultProvider).registerActivity();
    setState(() {
      _destination = VaultNavDestination.vault;
      _mobileIndex = 0;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _searchFocusNode.requestFocus();
      }
    });
  }

  void _startCreate({bool expandTotp = false}) {
    ref.read(vaultProvider).registerActivity();
    setState(() {
      _destination = VaultNavDestination.vault;
      _mobileIndex = 0;
      _detailMode = DesktopDetailMode.create;
      _expandTotpOnCreate = expandTotp;
    });
  }

  void _lockVault() {
    ref.read(vaultProvider).lock();
  }

  void _handleEscape() {
    if (_detailMode != DesktopDetailMode.read) {
      setState(() => _detailMode = DesktopDetailMode.read);
    }
  }

  void _selectVaultFilter(VaultFilterType type, [String? category]) {
    ref.read(vaultProvider).registerActivity();
    setState(() {
      _destination = VaultNavDestination.vault;
      _mobileIndex = 0;
      _filterType = type;
      _filterCategory = category;
      if (_detailMode == DesktopDetailMode.create) {
        _detailMode = DesktopDetailMode.read;
      }
    });
  }

  void _selectDestination(VaultNavDestination destination) {
    ref.read(vaultProvider).registerActivity();
    setState(() {
      _destination = destination;
      _mobileIndex = switch (destination) {
        VaultNavDestination.vault => 0,
        VaultNavDestination.authenticator => 1,
        VaultNavDestination.generator => 2,
        VaultNavDestination.lanSync || VaultNavDestination.settings => 3,
      };
    });
  }

  Future<void> _showMobileAuthenticatorAddSheet() async {
    final l = AppLocalizations.of(context)!;
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isQrCameraSupported())
              ListTile(
                leading: const Icon(Icons.qr_code_scanner_rounded),
                title: Text(l.totpScanQr),
                onTap: () => Navigator.of(ctx).pop('scan'),
              ),
            ListTile(
              leading: const Icon(Icons.content_paste_go_rounded),
              title: Text(l.totpPasteUriOrMigration),
              onTap: () => Navigator.of(ctx).pop('paste'),
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: Text(l.totpAddManually),
              onTap: () => Navigator.of(ctx).pop('manual'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;

    if (action == 'manual') {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => const EntryFormScreen(expandTotpInitially: true),
        ),
      );
      return;
    }

    String? raw;
    if (action == 'scan') {
      raw = await scanTotpQrCode(context);
    } else if (action == 'paste') {
      raw = await showTotpQuickPasteDialog(context);
    }
    if (raw == null || !mounted) return;

    try {
      final parsed = TotpService.parseAnyInput(raw);
      if (!mounted) return;
      if (parsed.batch != null) {
        await showTotpImportBatchDialog(context, ref, parsed.batch!);
      } else if (parsed.single != null) {
        final single = parsed.single!;
        if (single.siteName.isEmpty && single.username.isEmpty) {
          await Navigator.of(context).push<void>(
            MaterialPageRoute<void>(
              builder: (_) => EntryFormScreen(
                expandTotpInitially: true,
                initialTotp: single,
              ),
            ),
          );
        } else {
          await showTotpImportSingleDialog(context, ref, single);
        }
      }
    } on TotpFormatException catch (err) {
      if (mounted) {
        showTopToast(context, localizeTotpParseError(l, err.code));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final updateState = ref.watch(updateProvider);
    final hasUpdateBadge = updateState.hasUnignoredUpdate;

    ref.listen<UpdateState>(updateProvider, (previous, next) {
      final release = next.availableRelease;
      if (next.status == UpdateStatus.available &&
          !next.isManualCheck &&
          next.hasUnignoredUpdate &&
          release != null &&
          _lastAutoPromptedTag != release.version.tag) {
        _lastAutoPromptedTag = release.version.tag;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            unawaited(showUpdateDialog(context));
          }
        });
      }
    });

    if (!Responsive.isDesktop(context)) {
      final pages = [
        const EntryListScreen(),
        const AuthenticatorScreen(),
        const PasswordGeneratorScreen(),
        const SettingsScreen(),
      ];
      return Scaffold(
        body: pages[_mobileIndex],
        floatingActionButton: switch (_mobileIndex) {
          0 => FloatingActionButton.extended(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const EntryFormScreen(),
              ),
            ),
            icon: const Icon(Icons.add),
            label: Text(l.add),
          ),
          1 => FloatingActionButton.extended(
            onPressed: _showMobileAuthenticatorAddSheet,
            icon: const Icon(Icons.add),
            label: Text(l.add),
          ),
          _ => null,
        },
        bottomNavigationBar: NavigationBar(
          selectedIndex: _mobileIndex,
          onDestinationSelected: (value) => setState(() {
            _mobileIndex = value;
            _destination = switch (value) {
              0 => VaultNavDestination.vault,
              1 => VaultNavDestination.authenticator,
              2 => VaultNavDestination.generator,
              _ => VaultNavDestination.settings,
            };
          }),
          destinations: [
            NavigationDestination(icon: const Icon(Icons.lock), label: l.vault),
            NavigationDestination(
              icon: const Icon(Icons.verified_user_outlined),
              label: l.authenticator,
            ),
            NavigationDestination(
              icon: const Icon(Icons.password),
              label: l.generator,
            ),
            NavigationDestination(
              icon: Badge(
                isLabelVisible: hasUpdateBadge,
                child: const Icon(Icons.settings),
              ),
              label: l.settings,
            ),
          ],
        ),
      );
    }

    final vault = ref.watch(vaultProvider);
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyF, meta: true):
            _focusSearch,
        const SingleActivator(LogicalKeyboardKey.keyF, control: true):
            _focusSearch,
        const SingleActivator(LogicalKeyboardKey.keyN, meta: true):
            _startCreate,
        const SingleActivator(LogicalKeyboardKey.keyN, control: true):
            _startCreate,
        const SingleActivator(LogicalKeyboardKey.keyL, meta: true): _lockVault,
        const SingleActivator(LogicalKeyboardKey.keyL, control: true):
            _lockVault,
        const SingleActivator(LogicalKeyboardKey.escape): _handleEscape,
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          body: Row(
            children: [
              _DesktopSidebar(
                entries: vault.sidebarEntries,
                destination: _destination,
                filterType: _filterType,
                filterCategory: _filterCategory,
                onNewEntry: _startCreate,
                onSelectFilter: _selectVaultFilter,
                onSelectDestination: _selectDestination,
                onLock: _lockVault,
                hasAvailableUpdate: hasUpdateBadge,
              ),
              Expanded(
                child: switch (_destination) {
                  VaultNavDestination.vault => DesktopVaultWorkspace(
                    filterType: _filterType,
                    filterCategory: _filterCategory,
                    selectedEntryId: _selectedEntryId,
                    detailMode: _detailMode,
                    expandTotpOnCreate: _expandTotpOnCreate,
                    searchController: _searchController,
                    searchFocusNode: _searchFocusNode,
                    onSelectEntry: (id) {
                      ref.read(vaultProvider).registerActivity();
                      setState(() {
                        _selectedEntryId = id;
                        _detailMode = DesktopDetailMode.read;
                      });
                    },
                    onStartCreate: _startCreate,
                    onStartEdit: () => setState(() {
                      _detailMode = DesktopDetailMode.edit;
                    }),
                    onCancelEdit: () => setState(() {
                      _detailMode = DesktopDetailMode.read;
                    }),
                    onSavedEntry: (id) => setState(() {
                      _selectedEntryId = id;
                      _detailMode = DesktopDetailMode.read;
                    }),
                    onDeletedEntry: () => setState(() {
                      _selectedEntryId = null;
                      _detailMode = DesktopDetailMode.read;
                    }),
                    onResetFilters: () =>
                        _selectVaultFilter(VaultFilterType.all),
                  ),
                  VaultNavDestination.authenticator => AuthenticatorScreen(
                    embedded: true,
                    onOpenEntry: (id) {
                      ref.read(vaultProvider).registerActivity();
                      setState(() {
                        _destination = VaultNavDestination.vault;
                        _filterType = VaultFilterType.all;
                        _filterCategory = null;
                        _selectedEntryId = id;
                        _detailMode = DesktopDetailMode.read;
                      });
                    },
                    onAddManualEntry: () => _startCreate(expandTotp: true),
                  ),
                  VaultNavDestination.generator =>
                    const PasswordGeneratorScreen(embedded: true),
                  VaultNavDestination.lanSync =>
                    const LanSyncScreen(embedded: true),
                  VaultNavDestination.settings => SettingsScreen(
                    embedded: true,
                    onOpenLanSync: () =>
                        _selectDestination(VaultNavDestination.lanSync),
                  ),
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DesktopSidebar extends StatelessWidget {
  const _DesktopSidebar({
    required this.entries,
    required this.destination,
    required this.filterType,
    required this.filterCategory,
    required this.onNewEntry,
    required this.onSelectFilter,
    required this.onSelectDestination,
    required this.onLock,
    this.hasAvailableUpdate = false,
  });

  final List<VaultEntry> entries;
  final VaultNavDestination destination;
  final VaultFilterType filterType;
  final String? filterCategory;
  final VoidCallback onNewEntry;
  final void Function(VaultFilterType type, [String? category]) onSelectFilter;
  final ValueChanged<VaultNavDestination> onSelectDestination;
  final VoidCallback onLock;
  final bool hasAvailableUpdate;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = AppTheme.colorsOf(context);
    final isMac = theme.platform == TargetPlatform.macOS;
    final mod = isMac ? '⌘' : 'Ctrl+';

    final favCount = entries.where((e) => e.isFavorite).length;
    final weakCount = entries.where((e) => e.isWeakPassword).length;
    final totpCount = entries.where((e) => e.hasTotp).length;
    final categoryCounts = <String, int>{};
    for (final entry in entries) {
      final cat = normalizeEntryCategory(entry.category);
      categoryCounts[cat] = (categoryCounts[cat] ?? 0) + 1;
    }
    final sortedCategories = categoryCounts.keys.toList()..sort();

    return Container(
      width: 224,
      decoration: BoxDecoration(
        color: colors.sidebar,
        border: Border(right: BorderSide(color: colors.border)),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 16, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: colors.primary.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: colors.primary.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Icon(
                        Icons.lock_outline_rounded,
                        size: 18,
                        color: colors.primary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        l.appTitle,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surfaceHigh,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'PC',
                        style: TextStyle(
                          fontSize: 11,
                          color: colors.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: colors.primary,
                    foregroundColor: colors.onPrimary,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: onNewEntry,
                  icon: const Icon(Icons.add, size: 18),
                  label: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(child: Text(l.newEntry)),
                      const SizedBox(width: 6),
                      Text(
                        '${mod}N',
                        style: TextStyle(
                          fontSize: 11,
                          color: colors.onPrimary.withValues(alpha: 0.72),
                          fontFamily: 'monospace',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              children: [
                _SidebarSectionTitle(l.vaultViews),
                _SidebarNavItem(
                  icon: Icons.shield_outlined,
                  iconColor: colors.primary,
                  label: l.allPasswords,
                  count: entries.length,
                  selected:
                      destination == VaultNavDestination.vault &&
                      filterType == VaultFilterType.all,
                  onTap: () => onSelectFilter(VaultFilterType.all),
                ),
                _SidebarNavItem(
                  icon: Icons.star_rounded,
                  iconColor: colors.star,
                  label: l.favorites,
                  count: favCount,
                  selected:
                      destination == VaultNavDestination.vault &&
                      filterType == VaultFilterType.favorites,
                  onTap: () => onSelectFilter(VaultFilterType.favorites),
                ),
                _SidebarNavItem(
                  icon: Icons.warning_amber_rounded,
                  iconColor: weakCount > 0 ? colors.error : colors.muted,
                  label: l.weakPasswords,
                  count: weakCount,
                  highlightCount: weakCount > 0,
                  selected:
                      destination == VaultNavDestination.vault &&
                      filterType == VaultFilterType.weak,
                  onTap: () => onSelectFilter(VaultFilterType.weak),
                ),
                _SidebarNavItem(
                  icon: Icons.verified_user_outlined,
                  iconColor: totpCount > 0 ? colors.primary : colors.muted,
                  label: l.authenticator,
                  count: totpCount,
                  selected: destination == VaultNavDestination.authenticator,
                  onTap: () =>
                      onSelectDestination(VaultNavDestination.authenticator),
                ),
                if (sortedCategories.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  _SidebarSectionTitle(l.categories),
                  for (final cat in sortedCategories)
                    _SidebarNavItem(
                      icon: Icons.label_outline_rounded,
                      iconColor:
                          destination == VaultNavDestination.vault &&
                              filterType == VaultFilterType.category &&
                              filterCategory == cat
                          ? colors.primary
                          : colors.muted,
                      label: cat,
                      count: categoryCounts[cat],
                      selected:
                          destination == VaultNavDestination.vault &&
                          filterType == VaultFilterType.category &&
                          filterCategory == cat,
                      onTap: () =>
                          onSelectFilter(VaultFilterType.category, cat),
                    ),
                ],
                const SizedBox(height: 14),
                _SidebarSectionTitle(l.toolsAndSettings),
                _SidebarNavItem(
                  icon: Icons.password,
                  label: l.generator,
                  selected: destination == VaultNavDestination.generator,
                  onTap: () =>
                      onSelectDestination(VaultNavDestination.generator),
                ),
                _SidebarNavItem(
                  icon: Icons.wifi_tethering,
                  label: l.lanSync,
                  selected: destination == VaultNavDestination.lanSync,
                  onTap: () => onSelectDestination(VaultNavDestination.lanSync),
                ),
                _SidebarNavItem(
                  icon: Icons.settings,
                  label: l.settings,
                  selected: destination == VaultNavDestination.settings,
                  showDot: hasAvailableUpdate,
                  onTap: () =>
                      onSelectDestination(VaultNavDestination.settings),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: colors.border)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.onBackground,
                    backgroundColor: colors.surface,
                    side: BorderSide(color: colors.borderStrong),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 11,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: onLock,
                  child: Row(
                    children: [
                      Icon(
                        Icons.lock_person,
                        size: 16,
                        color: colors.tertiary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: Text(l.lockNow)),
                      Text(
                        '${mod}L',
                        style: TextStyle(
                          fontSize: 11,
                          color: colors.muted,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: colors.primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l.localEncryptedVault,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SidebarSectionTitle extends StatelessWidget {
  const _SidebarSectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = AppTheme.colorsOf(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 6),
      child: Text(
        text.toUpperCase(),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: colors.muted,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}

class _SidebarNavItem extends StatelessWidget {
  const _SidebarNavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.iconColor,
    this.count,
    this.highlightCount = false,
    this.showDot = false,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? iconColor;
  final int? count;
  final bool highlightCount;
  final bool showDot;

  @override
  Widget build(BuildContext context) {
    final colors = AppTheme.colorsOf(context);
    final resolvedIconColor =
        iconColor ?? (selected ? colors.primary : colors.onSurfaceVariant);

    return Material(
      color: selected ? colors.surfaceHigh : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              Icon(icon, size: 17, color: resolvedIconColor),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected
                        ? colors.onBackground
                        : colors.onSurfaceVariant,
                  ),
                ),
              ),
              if (showDot)
                Container(
                  width: 8,
                  height: 8,
                  margin: const EdgeInsets.only(right: 6),
                  decoration: BoxDecoration(
                    color: colors.primary,
                    shape: BoxShape.circle,
                  ),
                ),
              if (count != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: highlightCount
                        ? Theme.of(
                            context,
                          ).colorScheme.errorContainer.withValues(alpha: 0.6)
                        : colors.surface,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$count',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: highlightCount ? colors.error : colors.muted,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
