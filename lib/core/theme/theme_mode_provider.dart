import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

ThemeMode parseThemeMode(String? raw) {
  return switch (raw) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };
}

String serializeThemeMode(ThemeMode mode) {
  return switch (mode) {
    ThemeMode.light => 'light',
    ThemeMode.dark => 'dark',
    ThemeMode.system => 'system',
  };
}

/// 色彩模式持久化存储接口
abstract class ThemeModeStore {
  Future<String?> read();
  Future<void> write(String? value);
}

/// 基于应用支持目录 JSON 文件的色彩模式存储（不依赖 Keychain，避免未签名 macOS 报错）
class FileThemeModeStore implements ThemeModeStore {
  FileThemeModeStore({Future<Directory> Function()? directoryProvider})
    : _directoryProvider = directoryProvider ?? getApplicationSupportDirectory;

  static const _fileName = 'theme_preference.json';
  final Future<Directory> Function() _directoryProvider;

  Future<File> _resolveFile() async {
    final dir = await _directoryProvider();
    return File(p.join(dir.path, _fileName));
  }

  @override
  Future<String?> read() async {
    try {
      final file = await _resolveFile();
      if (!await file.exists()) {
        return null;
      }
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        final mode = decoded['themeMode'];
        return mode is String ? mode : null;
      }
      return null;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
  }

  @override
  Future<void> write(String? value) async {
    try {
      final file = await _resolveFile();
      if (value == null || value == 'system') {
        if (await file.exists()) {
          await file.delete();
        }
        return;
      }
      await file.parent.create(recursive: true);
      final tempFile = File('${file.path}.tmp');
      await tempFile.writeAsString(jsonEncode({'themeMode': value}), flush: true);
      await tempFile.rename(file.path);
    } on MissingPluginException {
      // 测试环境中未注册 path_provider 插件时忽略持久化
    } on PlatformException {
      // 忽略平台存储通道异常，保持内存状态可用
    }
  }
}

final themeModeStoreProvider = Provider<ThemeModeStore>(
  (ref) => FileThemeModeStore(),
);

/// 色彩模式状态管理：默认跟随系统，支持亮色、暗色与持久化恢复
class ThemeModeNotifier extends Notifier<ThemeMode> {
  var _userUpdated = false;

  @override
  ThemeMode build() {
    _userUpdated = false;
    unawaited(_init());
    return ThemeMode.system;
  }

  Future<void> _init() async {
    final raw = await ref.read(themeModeStoreProvider).read();
    if (ref.mounted && !_userUpdated) {
      state = parseThemeMode(raw);
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _userUpdated = true;
    state = mode;
    await ref
        .read(themeModeStoreProvider)
        .write(mode == ThemeMode.system ? null : serializeThemeMode(mode));
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);
