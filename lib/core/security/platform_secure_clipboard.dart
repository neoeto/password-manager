import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 计算文本的 SHA-256 十六进制摘要，用于在降级场景下安全比对剪贴板内容而不在内存中留存明文
String clipboardTextSha256(String text) {
  return sha256.convert(utf8.encode(text)).toString();
}

/// 写入系统剪贴板后返回的平台元数据
@immutable
class ClipboardWriteResult {
  const ClipboardWriteResult({
    required this.token,
    required this.markedSensitive,
    required this.nativeAutoClear,
  });

  final String? token;
  final bool markedSensitive;
  final bool nativeAutoClear;
}

/// 跨平台安全剪贴板能力抽象
abstract class PlatformSecureClipboard {
  Future<ClipboardWriteResult> write({
    required String text,
    required bool sensitive,
    int? clearAfterSeconds,
  });

  Future<bool> clearIfMatches({String? token, String? expectedSha256});
}

/// 基于原生 MethodChannel 的安全剪贴板实现，测试或未实现平台上自动降级到 Flutter Clipboard
class MethodChannelSecureClipboard implements PlatformSecureClipboard {
  MethodChannelSecureClipboard({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(channelName);

  static const channelName = 'com.neopass/secure_clipboard';

  final MethodChannel _channel;

  @override
  Future<ClipboardWriteResult> write({
    required String text,
    required bool sensitive,
    int? clearAfterSeconds,
  }) async {
    try {
      final raw = await _channel.invokeMethod<dynamic>('write', {
        'text': text,
        'sensitive': sensitive,
        'clearAfterSeconds': clearAfterSeconds,
      });
      if (raw is Map) {
        final token = raw['token']?.toString();
        final markedSensitive = raw['markedSensitive'] == true;
        final nativeAutoClear = raw['nativeAutoClear'] == true;
        return ClipboardWriteResult(
          token: (token == null || token.isEmpty) ? null : token,
          markedSensitive: markedSensitive,
          nativeAutoClear: nativeAutoClear,
        );
      }
      return ClipboardWriteResult(
        token: null,
        markedSensitive: sensitive,
        nativeAutoClear: false,
      );
    } on MissingPluginException {
      await Clipboard.setData(ClipboardData(text: text));
      return const ClipboardWriteResult(
        token: null,
        markedSensitive: false,
        nativeAutoClear: false,
      );
    }
  }

  @override
  Future<bool> clearIfMatches({String? token, String? expectedSha256}) async {
    try {
      final result = await _channel.invokeMethod<dynamic>('clearIfMatches', {
        'token': token,
        'expectedSha256': expectedSha256,
      });
      return result == true;
    } on MissingPluginException {
      if (expectedSha256 == null) {
        return false;
      }
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final currentText = data?.text;
      if (currentText == null || currentText.isEmpty) {
        return false;
      }
      if (clipboardTextSha256(currentText) != expectedSha256) {
        return false;
      }
      await Clipboard.setData(const ClipboardData(text: ''));
      return true;
    }
  }
}

final platformSecureClipboardProvider = Provider<PlatformSecureClipboard>(
  (ref) => MethodChannelSecureClipboard(),
);
