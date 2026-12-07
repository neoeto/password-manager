import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 设备级剪贴板安全偏好配置
@immutable
class ClipboardSecurityPreferences {
  const ClipboardSecurityPreferences({
    this.autoClearSeconds = defaultAutoClearSeconds,
    this.markAsSensitive = true,
    this.clearOnLock = true,
  });

  static const defaultAutoClearSeconds = 30;
  static const allowedAutoClearSeconds = <int>[15, 30, 60, 120, 0];

  final int autoClearSeconds;
  final bool markAsSensitive;
  final bool clearOnLock;

  static int normalizeAutoClearSeconds(int? raw) {
    if (raw != null && allowedAutoClearSeconds.contains(raw)) {
      return raw;
    }
    return defaultAutoClearSeconds;
  }

  ClipboardSecurityPreferences copyWith({
    int? autoClearSeconds,
    bool? markAsSensitive,
    bool? clearOnLock,
  }) {
    return ClipboardSecurityPreferences(
      autoClearSeconds: autoClearSeconds != null
          ? normalizeAutoClearSeconds(autoClearSeconds)
          : this.autoClearSeconds,
      markAsSensitive: markAsSensitive ?? this.markAsSensitive,
      clearOnLock: clearOnLock ?? this.clearOnLock,
    );
  }

  Map<String, Object?> toJson() => {
    'autoClearSeconds': autoClearSeconds,
    'markAsSensitive': markAsSensitive,
    'clearOnLock': clearOnLock,
  };

  factory ClipboardSecurityPreferences.fromJson(Map<String, dynamic> json) {
    return ClipboardSecurityPreferences(
      autoClearSeconds: normalizeAutoClearSeconds(
        (json['autoClearSeconds'] as num?)?.toInt(),
      ),
      markAsSensitive: json['markAsSensitive'] as bool? ?? true,
      clearOnLock: json['clearOnLock'] as bool? ?? true,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ClipboardSecurityPreferences &&
          runtimeType == other.runtimeType &&
          autoClearSeconds == other.autoClearSeconds &&
          markAsSensitive == other.markAsSensitive &&
          clearOnLock == other.clearOnLock;

  @override
  int get hashCode =>
      Object.hash(autoClearSeconds, markAsSensitive, clearOnLock);
}

/// 剪贴板安全配置持久化接口
abstract class ClipboardPreferencesStore {
  Future<ClipboardSecurityPreferences> read();
  Future<void> write(ClipboardSecurityPreferences preferences);
}

/// 基于应用支持目录 JSON 文件的剪贴板安全配置存储
class FileClipboardPreferencesStore implements ClipboardPreferencesStore {
  FileClipboardPreferencesStore({
    Future<Directory> Function()? directoryProvider,
  }) : _directoryProvider = directoryProvider ?? getApplicationSupportDirectory;

  static const _fileName = 'clipboard_preferences.json';
  final Future<Directory> Function() _directoryProvider;

  Future<File> _resolveFile() async {
    final dir = await _directoryProvider();
    return File(p.join(dir.path, _fileName));
  }

  @override
  Future<ClipboardSecurityPreferences> read() async {
    try {
      final file = await _resolveFile();
      if (!await file.exists()) {
        return const ClipboardSecurityPreferences();
      }
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return ClipboardSecurityPreferences.fromJson(decoded);
      }
      return const ClipboardSecurityPreferences();
    } on MissingPluginException {
      return const ClipboardSecurityPreferences();
    } on PlatformException {
      return const ClipboardSecurityPreferences();
    } on FileSystemException {
      return const ClipboardSecurityPreferences();
    } on FormatException {
      return const ClipboardSecurityPreferences();
    }
  }

  @override
  Future<void> write(ClipboardSecurityPreferences preferences) async {
    try {
      final file = await _resolveFile();
      await file.parent.create(recursive: true);
      final tempFile = File('${file.path}.tmp');
      await tempFile.writeAsString(
        jsonEncode(preferences.toJson()),
        flush: true,
      );
      await tempFile.rename(file.path);
    } on MissingPluginException {
      // 测试环境中未注册 path_provider 插件时忽略持久化
    } on PlatformException {
      // 忽略平台存储通道异常，保持内存状态可用
    } on FileSystemException {
      // 忽略文件系统写入异常，保持内存状态可用
    }
  }
}

final clipboardPreferencesStoreProvider = Provider<ClipboardPreferencesStore>(
  (ref) => FileClipboardPreferencesStore(),
);

/// 剪贴板安全配置状态管理
class ClipboardPreferencesNotifier extends Notifier<ClipboardSecurityPreferences> {
  var _userUpdated = false;

  @override
  ClipboardSecurityPreferences build() {
    _userUpdated = false;
    unawaited(_init());
    return const ClipboardSecurityPreferences();
  }

  Future<void> _init() async {
    final loaded = await ref.read(clipboardPreferencesStoreProvider).read();
    if (ref.mounted && !_userUpdated) {
      state = loaded;
    }
  }

  Future<void> setAutoClearSeconds(int seconds) async {
    _userUpdated = true;
    final next = state.copyWith(autoClearSeconds: seconds);
    state = next;
    await ref.read(clipboardPreferencesStoreProvider).write(next);
  }

  Future<void> setMarkAsSensitive(bool enabled) async {
    _userUpdated = true;
    final next = state.copyWith(markAsSensitive: enabled);
    state = next;
    await ref.read(clipboardPreferencesStoreProvider).write(next);
  }

  Future<void> setClearOnLock(bool enabled) async {
    _userUpdated = true;
    final next = state.copyWith(clearOnLock: enabled);
    state = next;
    await ref.read(clipboardPreferencesStoreProvider).write(next);
  }
}

final clipboardPreferencesProvider =
    NotifierProvider<ClipboardPreferencesNotifier, ClipboardSecurityPreferences>(
      ClipboardPreferencesNotifier.new,
    );
