import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'update_models.dart';

/// Persistence interface for [UpdatePreferences].
abstract class UpdatePreferencesStore {
  Future<UpdatePreferences> read();
  Future<void> write(UpdatePreferences preferences);
}

/// JSON file store under application support directory (avoids Keychain prompts on unsigned macOS).
class FileUpdatePreferencesStore implements UpdatePreferencesStore {
  FileUpdatePreferencesStore({
    Future<Directory> Function()? directoryProvider,
  }) : _directoryProvider = directoryProvider ?? getApplicationSupportDirectory;

  static const _fileName = 'update_preferences.json';
  final Future<Directory> Function() _directoryProvider;

  Future<File> _resolveFile() async {
    final dir = await _directoryProvider();
    return File(p.join(dir.path, _fileName));
  }

  @override
  Future<UpdatePreferences> read() async {
    try {
      final file = await _resolveFile();
      if (!await file.exists()) {
        return const UpdatePreferences();
      }
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return UpdatePreferences.fromJson(decoded);
      }
      return const UpdatePreferences();
    } on MissingPluginException {
      return const UpdatePreferences();
    } on PlatformException {
      return const UpdatePreferences();
    } on FileSystemException {
      return const UpdatePreferences();
    } on FormatException {
      return const UpdatePreferences();
    }
  }

  @override
  Future<void> write(UpdatePreferences preferences) async {
    try {
      final file = await _resolveFile();
      await file.parent.create(recursive: true);
      final tempFile = File('${file.path}.tmp');
      await tempFile.writeAsString(jsonEncode(preferences.toJson()), flush: true);
      await tempFile.rename(file.path);
    } on MissingPluginException {
      // Ignore in test environments where path_provider is not registered.
    } on PlatformException {
      // Keep in-memory state functional if platform storage throws.
    }
  }
}
