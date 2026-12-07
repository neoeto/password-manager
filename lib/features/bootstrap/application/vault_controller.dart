import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/security/password_tools.dart';
import '../../../core/security/platform_secret_storage.dart';
import '../../../core/security/totp_service.dart';
import '../../../core/security/vault_error_code.dart';
import '../../../core/sync/lan_sync_models.dart';
import '../../../core/webdav/webdav_service.dart';
import '../../entries/data/vault_repository.dart';
import '../../entries/domain/vault_entry.dart';

/// 保险库状态控制器：管理解锁状态、自动锁定、密码条目列表、密码生成器
class VaultController extends ChangeNotifier {
  VaultController(this._repository);

  final VaultRepository _repository;

  LanSyncStore get syncStore => _repository;
  Uint8List? currentDekIfUnlocked() => _dek;
  Uint8List? _dek; // 解锁后的 DEK 保存在内存中
  Timer? _autoLockTimer;
  bool _biometricAutoPromptEligible = false; // 是否在解锁页自动弹出生物识别

  bool initialized = false;
  bool hasVault = false;
  bool unlocked = false;
  bool biometricsEnabled = false;
  bool biometricAvailable = isBiometricSecurelySupported();
  int autoLockSeconds = 300;
  bool loading = false;
  VaultErrorCode? error;
  String searchQuery = '';
  List<VaultEntry> entries = const [];
  List<VaultEntry> allEntries = const [];
  PasswordGeneratorOptions generatorOptions = const PasswordGeneratorOptions();

  /// 用于桌面端侧边栏统计全部/收藏/弱密码/分类数量的完整条目快照
  List<VaultEntry> get sidebarEntries =>
      allEntries.isNotEmpty || entries.isEmpty ? allEntries : entries;

  /// 已配置 TOTP 两步验证的条目列表
  List<VaultEntry> get totpEntries =>
      sidebarEntries.where((e) => e.hasTotp).toList();
  String generatedPassword = PasswordGenerator().generate(
    const PasswordGeneratorOptions(),
  );

  Future<void> initialize() async {
    loading = true;
    notifyListeners();
    try {
      biometricAvailable = isBiometricSecurelySupported();
      hasVault = await _repository.hasVault();
      if (!biometricAvailable) {
        await _repository.purgeUnsupportedBiometricMaterial();
      }
      biometricsEnabled =
          biometricAvailable &&
          hasVault &&
          await _repository.setting('biometric_enabled') == 'true';
      autoLockSeconds = hasVault ? await _readAutoLockSeconds() : 300;
      _biometricAutoPromptEligible =
          biometricAvailable && hasVault && biometricsEnabled;
    } catch (e) {
      debugPrint('VaultController.initialize failed: $e');
      hasVault = false;
    }
    initialized = true;
    loading = false;
    notifyListeners();
  }

  Future<void> createVault(String password) async {
    await _guard(() async {
      _dek = await _repository.createVault(password);
      hasVault = true;
      unlocked = true;
      _biometricAutoPromptEligible = false;
      biometricsEnabled =
          biometricAvailable &&
          await _repository.setting('biometric_enabled') == 'true';
      autoLockSeconds = await _readAutoLockSeconds();
      await refreshEntries();
      _scheduleAutoLock();
    });
  }

  Future<void> unlock(String password) async {
    await _guard(() async {
      _dek = await _repository.unlockWithMasterPassword(password);
      unlocked = true;
      _biometricAutoPromptEligible = false;
      biometricsEnabled =
          biometricAvailable &&
          await _repository.setting('biometric_enabled') == 'true';
      autoLockSeconds = await _readAutoLockSeconds();
      await refreshEntries();
      _scheduleAutoLock();
    });
  }

  Future<void> unlockWithBiometrics({required String localizedReason}) async {
    await _guard(() async {
      final dek = await _repository.unlockWithBiometrics(
        localizedReason: localizedReason,
      );
      if (dek == null) {
        throw const VaultAuthException(VaultErrorCode.biometricFailed);
      }
      _dek = dek;
      unlocked = true;
      _biometricAutoPromptEligible = false;
      biometricsEnabled = true;
      autoLockSeconds = await _readAutoLockSeconds();
      await refreshEntries();
      _scheduleAutoLock();
    });
  }

  /// 锁定保险库：清零并清除内存中的 DEK，关闭 SQLCipher 数据库连接，重置条目列表
  void lock({bool allowBiometricAutoPrompt = false}) {
    final dek = _dek;
    if (dek != null) {
      dek.fillRange(0, dek.length, 0);
    }
    _dek = null;
    unlocked = false;
    entries = const [];
    allEntries = const [];
    _biometricAutoPromptEligible =
        allowBiometricAutoPrompt && biometricsEnabled;
    _autoLockTimer?.cancel();
    unawaited(_repository.lock());
    notifyListeners();
  }

  /// 用户操作后重置自动锁定计时器
  void registerActivity() {
    if (!unlocked) return;
    _scheduleAutoLock();
  }

  bool takeBiometricAutoPromptEligibility() {
    if (!_biometricAutoPromptEligible) return false;
    _biometricAutoPromptEligible = false;
    return true;
  }

  Future<void> refreshEntries() async {
    final dek = _requireDek();
    entries = await _repository.entries(dek, query: searchQuery);
    if (searchQuery.isEmpty) {
      allEntries = entries;
    } else if (allEntries.isEmpty) {
      allEntries = await _repository.entries(dek);
    }
    notifyListeners();
  }

  Future<void> _refreshEntriesAfterMutation() async {
    if (searchQuery.isEmpty) {
      await refreshEntries();
      return;
    }
    final dek = _requireDek();
    entries = await _repository.entries(dek, query: searchQuery);
    allEntries = await _repository.entries(dek);
    notifyListeners();
  }

  Future<void> setSearchQuery(String query) async {
    searchQuery = query;
    registerActivity();
    await refreshEntries();
  }

  Future<VaultEntry> loadEntry(String id) =>
      _repository.entry(id, _requireDek());

  Future<void> saveEntry(VaultEntry entry) async {
    await _guard(() async {
      await _repository.saveEntry(entry, _requireDek());
      await _refreshEntriesAfterMutation();
    });
  }

  Future<void> saveEntriesBatch(List<VaultEntry> upserts) async {
    if (upserts.isEmpty) return;
    await _guard(() async {
      final dek = _requireDek();
      for (final entry in upserts) {
        await _repository.saveEntry(entry, dek);
      }
      await _refreshEntriesAfterMutation();
    });
  }

  Future<void> toggleFavorite(VaultEntry entry) async {
    await saveEntry(
      entry.copyWith(
        isFavorite: !entry.isFavorite,
        updatedAt: DateTime.now(),
      ),
    );
  }

  VaultEntry buildEntry({
    VaultEntry? existing,
    required String siteName,
    required String username,
    required String password,
    required String website,
    required String notes,
    required String category,
    required bool isFavorite,
    TotpConfig? totp,
    bool clearTotp = false,
  }) {
    if (existing == null) {
      return _repository.newEntry(
        siteName: siteName,
        username: username,
        password: password,
        website: website,
        notes: notes,
        category: category,
        isFavorite: isFavorite,
        totp: clearTotp ? null : totp,
      );
    }
    return existing.copyWith(
      siteName: siteName,
      username: username,
      password: password,
      website: website,
      notes: notes,
      category: category,
      isFavorite: isFavorite,
      strengthScore: evaluatePassword(password).score,
      updatedAt: DateTime.now(),
      totp: totp,
      clearTotp: clearTotp,
    );
  }

  Future<void> deleteEntry(String id) async {
    await _guard(() async {
      await _repository.deleteEntry(id);
      await _refreshEntriesAfterMutation();
    });
  }

  void updateGeneratorOptions(PasswordGeneratorOptions options) {
    generatorOptions = options;
    notifyListeners();
  }

  void regeneratePassword() {
    generatedPassword = PasswordGenerator().generate(generatorOptions);
    notifyListeners();
  }

  Future<void> enableBiometrics({required String localizedReason}) async {
    await _guard(() async {
      final ok = await _repository.enableBiometrics(
        _requireDek(),
        localizedReason: localizedReason,
      );
      if (!ok) {
        throw const VaultAuthException(VaultErrorCode.biometricSetupIncomplete);
      }
      biometricsEnabled = true;
    });
  }

  Future<void> disableBiometrics() async {
    await _guard(() async {
      await _repository.disableBiometrics();
      biometricsEnabled = false;
    });
  }

  Future<void> setAutoLockSeconds(int seconds) async {
    await _repository.setSetting('auto_lock_seconds', seconds.toString());
    autoLockSeconds = seconds;
    if (unlocked) {
      _scheduleAutoLock();
    } else {
      _autoLockTimer?.cancel();
    }
    notifyListeners();
  }

  Future<void> changeMasterPassword(String current, String next) async {
    await _guard(
      () => _repository.changeMasterPassword(
        currentPassword: current,
        newPassword: next,
      ),
    );
  }

  Future<String> exportVault() => _repository.exportVault(_requireDek());

  /// 覆盖导入：清空密码条目后用备份数据替换，保留当前设置和密钥不变
  Future<void> importVault(String rawJson, String masterPassword) async {
    await _guard(() async {
      await _repository.importVault(rawJson, masterPassword, _requireDek());
      await _refreshEntriesAfterMutation();
      // 不修改设置、不锁定 app — 仅替换密码条目
    });
  }

  /// 合并导入：保留现有数据，将备份中不重复的条目添加进来
  Future<({int added, int skipped})?> mergeImportVault(
    String rawJson,
    String masterPassword,
  ) async {
    ({int added, int skipped})? result;
    await _guard(() async {
      result = await _repository.mergeImportVault(
        rawJson,
        masterPassword,
        _requireDek(),
      );
      await _refreshEntriesAfterMutation();
    });
    return result;
  }

  /// Load WebDAV config (decrypted with DEK); requires vault to be unlocked
  Future<WebDavConfig?> loadWebDavConfig() async {
    return _repository.loadWebDavConfig(_requireDek());
  }

  /// Save WebDAV config (encrypted with DEK); requires vault to be unlocked
  Future<void> saveWebDavConfig(WebDavConfig config) async {
    await _repository.saveWebDavConfig(config, _requireDek());
  }

  /// Clear stored WebDAV config
  Future<void> clearWebDavConfig() async {
    await _repository.clearWebDavConfig();
  }

  Future<void> resetVault({required String localizedReason}) async {
    await _guard(() async {
      await _repository.resetVaultWithBiometrics(
        localizedReason: localizedReason,
      );
      hasVault = false;
      biometricsEnabled = false;
      autoLockSeconds = 300;
      lock();
    });
  }

  /// 定时自动锁定：超过指定秒数无操作后自动清除 DEK 并锁定
  void _scheduleAutoLock() {
    _autoLockTimer?.cancel();
    if (!unlocked || autoLockSeconds <= 0) return;
    _autoLockTimer = Timer(Duration(seconds: autoLockSeconds), () => lock());
  }

  Future<int> _readAutoLockSeconds() async {
    final value = await _repository.setting('auto_lock_seconds');
    return int.tryParse(value ?? '') ?? 300;
  }

  /// 确保 DEK 可用，保险库未解锁时抛出 vaultLocked 异常
  Uint8List _requireDek() {
    final dek = _dek;
    if (dek == null) throw const VaultAuthException(VaultErrorCode.vaultLocked);
    return dek;
  }

  /// 统一异常处理：设置 loading 状态，捕获异常并转为错误码
  Future<void> _guard(Future<void> Function() action) async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      await action();
    } on VaultAuthException catch (e) {
      error = e.code;
    } on Object catch (e) {
      debugPrint('Unexpected error: $e');
      error = VaultErrorCode.unexpected;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _autoLockTimer?.cancel();
    super.dispose();
  }
}
