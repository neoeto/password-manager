import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// 语言偏好管理：持久化存储在安全存储中，支持跟随系统、中文、英文
class LocaleNotifier extends Notifier<Locale?> {
  static const _storage = FlutterSecureStorage();
  static const _key = 'app_locale';

  @override
  Locale? build() {
    _init();
    return null;
  }

  Future<void> _init() async {
    final value = await _storage.read(key: _key);
    if (value == 'zh') {
      state = const Locale('zh');
    } else if (value == 'en') {
      state = const Locale('en');
    }
  }

  Future<void> setLocale(Locale? locale) async {
    state = locale;
    if (locale == null) {
      await _storage.delete(key: _key);
    } else {
      await _storage.write(key: _key, value: locale.languageCode);
    }
  }
}

final localeProvider = NotifierProvider<LocaleNotifier, Locale?>(
  LocaleNotifier.new,
);
