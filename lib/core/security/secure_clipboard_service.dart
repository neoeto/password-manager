import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/app_localizations.dart';
import 'clipboard_security_preferences.dart';
import 'platform_secure_clipboard.dart';

/// 敏感复制结果摘要，用于向用户展示对应的 Toast 反馈
@immutable
class SecureCopyOutcome {
  const SecureCopyOutcome({
    required this.autoClearSeconds,
    required this.markedSensitive,
  });

  final int autoClearSeconds;
  final bool markedSensitive;
}

class _PendingSensitiveItem {
  const _PendingSensitiveItem({
    required this.generation,
    required this.token,
    required this.expectedSha256,
    required this.expiresAt,
  });

  final int generation;
  final String? token;
  final String expectedSha256;
  final DateTime? expiresAt;

  _PendingSensitiveItem withClearedExpiry() {
    return _PendingSensitiveItem(
      generation: generation,
      token: token,
      expectedSha256: expectedSha256,
      expiresAt: null,
    );
  }
}

/// 统一管理敏感/普通剪贴板写入、定时自动清空、生命周期补清与锁库清理
class SecureClipboardService {
  SecureClipboardService({
    required PlatformSecureClipboard platform,
    required ClipboardSecurityPreferences Function() readPreferences,
    DateTime Function()? now,
  }) : _platform = platform,
       _readPreferences = readPreferences,
       _now = now ?? DateTime.now;

  final PlatformSecureClipboard _platform;
  final ClipboardSecurityPreferences Function() _readPreferences;
  final DateTime Function() _now;

  var _generation = 0;
  Timer? _clearTimer;
  _PendingSensitiveItem? _pending;
  var _disposed = false;

  @visibleForTesting
  bool get hasPendingSensitiveItem => _pending != null;

  @visibleForTesting
  bool get hasActiveTimer => _clearTimer != null && _clearTimer!.isActive;

  /// 写入敏感内容（如密码、TOTP 验证码/密钥），按偏好附加原生敏感标记并启动自动清空
  Future<SecureCopyOutcome> copySensitive(String text) async {
    if (_disposed) {
      return const SecureCopyOutcome(
        autoClearSeconds: 0,
        markedSensitive: false,
      );
    }

    final gen = ++_generation;
    _clearTimer?.cancel();
    _clearTimer = null;
    _pending = null;

    final prefs = _readPreferences();
    final expectedSha256 = clipboardTextSha256(text);
    final clearSeconds = prefs.autoClearSeconds > 0 ? prefs.autoClearSeconds : 0;

    final result = await _platform.write(
      text: text,
      sensitive: prefs.markAsSensitive,
      clearAfterSeconds: clearSeconds > 0 ? clearSeconds : null,
    );

    if (_disposed || _generation != gen) {
      return SecureCopyOutcome(
        autoClearSeconds: clearSeconds,
        markedSensitive: result.markedSensitive,
      );
    }

    final expiresAt = clearSeconds > 0
        ? _now().add(Duration(seconds: clearSeconds))
        : null;
    _pending = _PendingSensitiveItem(
      generation: gen,
      token: result.token,
      expectedSha256: expectedSha256,
      expiresAt: expiresAt,
    );

    if (clearSeconds > 0) {
      _clearTimer = Timer(Duration(seconds: clearSeconds), () {
        unawaited(_clearIfCurrent(gen));
      });
    }

    return SecureCopyOutcome(
      autoClearSeconds: clearSeconds,
      markedSensitive: result.markedSensitive,
    );
  }

  /// 写入普通内容（如用户名、网址），不打敏感标记，同时取消前一条敏感内容的自动清空倒计时
  Future<void> copyPlain(String text) async {
    if (_disposed) return;
    _generation++;
    _clearTimer?.cancel();
    _clearTimer = null;
    _pending = null;

    await _platform.write(text: text, sensitive: false);
  }

  /// 立即清空当前仍匹配的敏感剪贴板内容
  Future<bool> clearNow() async {
    _clearTimer?.cancel();
    _clearTimer = null;
    final pending = _pending;
    _pending = null;
    _generation++;
    if (pending == null || _disposed) {
      return false;
    }
    return _platform.clearIfMatches(
      token: pending.token,
      expectedSha256: pending.expectedSha256,
    );
  }

  /// 保险库锁定时调用：若开启“锁定时立即清空”，尝试安全清除剪贴板
  Future<bool> onVaultLocked() async {
    if (!_readPreferences().clearOnLock) {
      return false;
    }
    return clearNow();
  }

  /// 应用恢复前台时检查倒计时是否已过期（弥补移动端切后台后 Dart Timer 被挂起的情况）
  Future<void> onAppResumed() async {
    final pending = _pending;
    if (_disposed || pending == null || pending.expiresAt == null) {
      return;
    }
    final remaining = pending.expiresAt!.difference(_now());
    if (remaining <= Duration.zero) {
      await _clearIfCurrent(pending.generation);
      return;
    }
    _clearTimer?.cancel();
    final gen = pending.generation;
    _clearTimer = Timer(remaining, () {
      unawaited(_clearIfCurrent(gen));
    });
  }

  /// 偏好变更时同步调整当前进行中的定时器
  void onPreferencesChanged(ClipboardSecurityPreferences prefs) {
    final pending = _pending;
    if (_disposed || pending == null) return;
    if (prefs.autoClearSeconds <= 0) {
      _clearTimer?.cancel();
      _clearTimer = null;
      // 保留 pending（仅清空 expiresAt），以便锁库时仍可执行 clearOnLock
      _pending = pending.withClearedExpiry();
    }
  }

  Future<bool> _clearIfCurrent(int gen) async {
    final pending = _pending;
    if (_disposed || pending == null || pending.generation != gen) {
      return false;
    }
    _clearTimer?.cancel();
    _clearTimer = null;
    _pending = null;
    return _platform.clearIfMatches(
      token: pending.token,
      expectedSha256: pending.expectedSha256,
    );
  }

  void dispose() {
    _disposed = true;
    _clearTimer?.cancel();
    _clearTimer = null;
    _pending = null;
  }
}

final secureClipboardProvider = Provider<SecureClipboardService>((ref) {
  final service = SecureClipboardService(
    platform: ref.watch(platformSecureClipboardProvider),
    readPreferences: () => ref.read(clipboardPreferencesProvider),
  );
  ref.onDispose(service.dispose);
  return service;
});

/// 根据复制结果构造包含自动清空时长提示的本地化 Toast 文案
String formatSensitiveCopiedMessage(
  AppLocalizations l,
  String baseMessage,
  SecureCopyOutcome outcome,
) {
  if (outcome.autoClearSeconds > 0) {
    return l.clipboardCopiedWithAutoClear(baseMessage, outcome.autoClearSeconds);
  }
  return baseMessage;
}
