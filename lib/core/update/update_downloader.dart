import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'app_version.dart';
import 'github_release_client.dart';
import 'update_models.dart';

Future<String> _computeFileSha256InIsolate(String filePath) async {
  final digest = await crypto.sha256.bind(File(filePath).openRead()).first;
  return digest.toString().toLowerCase();
}

/// Cooperative cancellation token for active installer downloads.
class UpdateCancelToken {
  bool _cancelled = false;
  final List<VoidCallback> _listeners = [];

  bool get isCancelled => _cancelled;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    for (final listener in List<VoidCallback>.from(_listeners)) {
      listener();
    }
    _listeners.clear();
  }

  void addListener(VoidCallback listener) {
    if (_cancelled) {
      listener();
      return;
    }
    _listeners.add(listener);
  }

  void removeListener(VoidCallback listener) {
    _listeners.remove(listener);
  }
}

/// Streams release artifacts into a temporary cache directory and verifies SHA-256 digests.
class UpdateDownloader {
  UpdateDownloader({
    Future<Directory> Function()? tempDirectoryProvider,
    HttpClient Function()? httpClientFactory,
    @visibleForTesting bool Function(Uri uri)? trustValidator,
  }) : _tempDirectoryProvider = tempDirectoryProvider ?? getTemporaryDirectory,
       _httpClientFactory = httpClientFactory ?? _defaultHttpClientFactory,
       _trustValidator = trustValidator ?? GitHubReleaseClient.isTrustedDownloadUri;

  static const updatesDirName = 'neopass_updates';
  static const _connectTimeout = Duration(seconds: 20);
  static const _maxRedirects = 5;
  static const _staleAge = Duration(days: 7);
  static final RegExp _installerTagPattern = RegExp(
    r'^neopass-(v?\d+\.\d+(?:\.\d+)?(?:-[0-9A-Za-z.-]+)?)-',
  );

  final Future<Directory> Function() _tempDirectoryProvider;
  final HttpClient Function() _httpClientFactory;
  final bool Function(Uri uri) _trustValidator;

  static HttpClient _defaultHttpClientFactory() {
    return HttpClient()
      ..connectionTimeout = _connectTimeout
      ..autoUncompress = false;
  }

  Future<Directory> resolveUpdatesDirectory() async {
    final base = await _tempDirectoryProvider();
    return Directory(p.join(base.path, updatesDirName));
  }

  /// Sanitizes an asset filename to ensure it stays strictly inside [updatesDirName].
  static String sanitizeFileName(String rawName) {
    final trimmed = rawName.trim();
    if (trimmed.isEmpty ||
        trimmed == '.' ||
        trimmed == '..' ||
        trimmed.contains('/') ||
        trimmed.contains('\\')) {
      throw UpdateException(UpdateErrorCode.invalidManifest, rawName);
    }
    final base = p.basename(trimmed);
    if (base != trimmed) {
      throw UpdateException(UpdateErrorCode.invalidManifest, rawName);
    }
    return base;
  }

  /// Computes the lowercase SHA-256 hex digest of [file] in a background isolate.
  Future<String> computeFileSha256(File file) {
    return Isolate.run(() => _computeFileSha256InIsolate(file.path));
  }

  /// Downloads [asset] and verifies its SHA-256 checksum before committing to its final path.
  Future<String> downloadAndVerify({
    required UpdateAsset asset,
    required void Function(int received, int? total) onProgress,
    required VoidCallback onVerifying,
    UpdateCancelToken? cancelToken,
  }) async {
    if (!_trustValidator(asset.downloadUrl)) {
      throw UpdateException(
        UpdateErrorCode.untrustedDownloadHost,
        asset.downloadUrl.toString(),
      );
    }

    final expectedSha256 = asset.sha256?.trim().toLowerCase();
    if (expectedSha256 == null ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(expectedSha256)) {
      throw const UpdateException(UpdateErrorCode.checksumMissing);
    }

    final fileName = sanitizeFileName(asset.name);
    final updatesDir = await resolveUpdatesDirectory();
    await updatesDir.create(recursive: true);

    final finalFile = File(p.join(updatesDir.path, fileName));
    if (await finalFile.exists()) {
      final existingSize = await finalFile.length();
      if (asset.size != null && existingSize != asset.size) {
        await _safeDeleteFile(finalFile);
      } else {
        onVerifying();
        final existingHash = await computeFileSha256(finalFile);
        if (existingHash == expectedSha256) {
          onProgress(existingSize, existingSize);
          return finalFile.path;
        }
        await _safeDeleteFile(finalFile);
      }
    }

    // Remove previous partial or older cached files before starting a fresh download.
    await _deleteUnrelatedEntries(updatesDir, keepName: fileName);

    final partFile = File('${finalFile.path}.part');
    await _safeDeleteFile(partFile);

    if (cancelToken?.isCancelled == true) {
      throw const UpdateException(UpdateErrorCode.downloadCancelled);
    }

    final client = _httpClientFactory();
    VoidCallback? cancelListener;
    if (cancelToken != null) {
      cancelListener = () => client.close(force: true);
      cancelToken.addListener(cancelListener);
    }

    RandomAccessFile? raf;
    try {
      final response = await _openTrustedResponse(client, asset.downloadUrl);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        await response.drain<void>();
        if (response.statusCode == HttpStatus.forbidden ||
            response.statusCode == HttpStatus.tooManyRequests) {
          throw const UpdateException(UpdateErrorCode.rateLimited);
        }
        throw UpdateException(
          UpdateErrorCode.networkError,
          'HTTP ${response.statusCode}',
        );
      }

      final contentEncoding = response.headers
          .value(HttpHeaders.contentEncodingHeader)
          ?.trim()
          .toLowerCase();
      if (contentEncoding != null &&
          contentEncoding.isNotEmpty &&
          contentEncoding != 'identity') {
        await response.drain<void>();
        final detail = 'Unexpected Content-Encoding: $contentEncoding';
        debugPrint('[UpdateDownloader] ${asset.name} $detail');
        throw UpdateException(UpdateErrorCode.networkError, detail);
      }

      final responseContentLength = response.contentLength > 0
          ? response.contentLength
          : null;
      if (responseContentLength != null &&
          asset.size != null &&
          responseContentLength != asset.size) {
        await response.drain<void>();
        final detail =
            'size mismatch: server $responseContentLength B != expected ${asset.size} B';
        debugPrint('[UpdateDownloader] ${asset.name} $detail');
        throw UpdateException(UpdateErrorCode.networkError, detail);
      }

      final expectedTotal = asset.size ?? responseContentLength;
      raf = await partFile.open(mode: FileMode.write);

      var received = 0;
      var lastReportedBytes = 0;
      var lastReportedAt = DateTime.now();

      await for (final chunk in response) {
        if (cancelToken?.isCancelled == true) {
          throw const UpdateException(UpdateErrorCode.downloadCancelled);
        }
        await raf.writeFrom(chunk);
        received += chunk.length;

        final now = DateTime.now();
        final enoughBytes = received - lastReportedBytes >= 64 * 1024;
        final enoughTime = now.difference(lastReportedAt).inMilliseconds >= 80;
        final finished = expectedTotal != null && received >= expectedTotal;
        if (enoughBytes || enoughTime || finished) {
          lastReportedBytes = received;
          lastReportedAt = now;
          onProgress(received, expectedTotal);
        }
      }

      if (cancelToken?.isCancelled == true) {
        throw const UpdateException(UpdateErrorCode.downloadCancelled);
      }

      onProgress(received, expectedTotal);
      await raf.flush();
      await raf.close();
      raf = null;

      final diskSize = await partFile.length();
      if (diskSize != received) {
        await _safeDeleteFile(partFile);
        final detail = 'disk write incomplete: $diskSize / $received B';
        debugPrint('[UpdateDownloader] ${asset.name} $detail');
        throw UpdateException(UpdateErrorCode.networkError, detail);
      }
      if (responseContentLength != null && received != responseContentLength) {
        await _safeDeleteFile(partFile);
        final detail =
            'incomplete download: $received / $responseContentLength B';
        debugPrint('[UpdateDownloader] ${asset.name} $detail');
        throw UpdateException(UpdateErrorCode.networkError, detail);
      }
      if (asset.size != null && diskSize != asset.size) {
        await _safeDeleteFile(partFile);
        final detail = 'incomplete download: $diskSize / ${asset.size} B';
        debugPrint('[UpdateDownloader] ${asset.name} $detail');
        throw UpdateException(UpdateErrorCode.networkError, detail);
      }

      onVerifying();
      final actualSha256 = await computeFileSha256(partFile);
      if (actualSha256 != expectedSha256) {
        await _safeDeleteFile(partFile);
        debugPrint(
          '[UpdateDownloader] ${asset.name} checksum mismatch: '
          'received=$received diskSize=$diskSize '
          'contentLength=$responseContentLength expectedSize=${asset.size} '
          'expected=$expectedSha256 actual=$actualSha256',
        );
        final sizeSummary = asset.size != null
            ? '$diskSize / ${asset.size} B'
            : '$diskSize B';
        final detail =
            'size: $sizeSummary, sha256: ${actualSha256.substring(0, 12)}… != ${expectedSha256.substring(0, 12)}…';
        throw UpdateException(UpdateErrorCode.checksumMismatch, detail);
      }

      if (await finalFile.exists()) {
        await _safeDeleteFile(finalFile);
      }
      await partFile.rename(finalFile.path);
      return finalFile.path;
    } on UpdateException {
      await _closeRafQuietly(raf);
      await _safeDeleteFile(partFile);
      rethrow;
    } catch (e) {
      await _closeRafQuietly(raf);
      await _safeDeleteFile(partFile);
      if (cancelToken?.isCancelled == true) {
        throw const UpdateException(UpdateErrorCode.downloadCancelled);
      }
      throw UpdateException(UpdateErrorCode.networkError, e.toString());
    } finally {
      if (cancelToken != null && cancelListener != null) {
        cancelToken.removeListener(cancelListener);
      }
      client.close(force: true);
    }
  }

  /// Removes partial downloads, staging folders, and cached installers whose version
  /// is less than or equal to [currentVersion].
  Future<void> cleanupStalePackages({required AppVersion currentVersion}) async {
    try {
      final updatesDir = await resolveUpdatesDirectory();
      if (!await updatesDir.exists()) return;

      final now = DateTime.now();
      await for (final entity in updatesDir.list(followLinks: false)) {
        try {
          if (entity is Directory) {
            await entity.delete(recursive: true);
            continue;
          }
          if (entity is! File) continue;

          final name = p.basename(entity.path);
          if (name.endsWith('.part')) {
            await entity.delete();
            continue;
          }

          final tagMatch = _installerTagPattern.firstMatch(name);
          if (tagMatch != null) {
            final fileVersion = AppVersion.tryParse(tagMatch.group(1)!);
            if (fileVersion != null && !fileVersion.isNewerThan(currentVersion)) {
              await entity.delete();
              continue;
            }
          }

          final stat = await entity.stat();
          if (now.difference(stat.modified) > _staleAge) {
            await entity.delete();
          }
        } on FileSystemException {
          // File may still be open or mounted (e.g. macOS DMG); retry next launch.
        }
      }
    } on MissingPluginException {
      // Ignore in test environments without path_provider registration.
    } on PlatformException {
      // Ignore platform temporary directory errors on cleanup.
    } on FileSystemException {
      // Ignore cleanup failures.
    }
  }

  Future<HttpClientResponse> _openTrustedResponse(
    HttpClient client,
    Uri initialUri,
  ) async {
    var currentUri = initialUri;
    for (var hop = 0; hop <= _maxRedirects; hop++) {
      if (!_trustValidator(currentUri)) {
        throw UpdateException(
          UpdateErrorCode.untrustedDownloadHost,
          currentUri.toString(),
        );
      }
      final request = await client.getUrl(currentUri).timeout(_connectTimeout);
      request.followRedirects = false;
      request.headers.set(HttpHeaders.userAgentHeader, 'NeoPass-Updater');
      request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
      final response = await request.close().timeout(_connectTimeout);

      final isRedirect =
          response.statusCode == HttpStatus.movedPermanently ||
          response.statusCode == HttpStatus.found ||
          response.statusCode == HttpStatus.seeOther ||
          response.statusCode == HttpStatus.temporaryRedirect ||
          response.statusCode == HttpStatus.permanentRedirect;
      if (isRedirect) {
        final location = response.headers.value(HttpHeaders.locationHeader);
        await response.drain<void>();
        if (location == null || location.isEmpty) {
          throw const UpdateException(UpdateErrorCode.networkError, 'Empty redirect');
        }
        currentUri = currentUri.resolve(location);
        continue;
      }
      return response;
    }
    throw const UpdateException(UpdateErrorCode.networkError, 'Too many redirects');
  }

  Future<void> _deleteUnrelatedEntries(
    Directory updatesDir, {
    required String keepName,
  }) async {
    try {
      await for (final entity in updatesDir.list(followLinks: false)) {
        try {
          if (entity is Directory) {
            await entity.delete(recursive: true);
          } else if (entity is File && p.basename(entity.path) != keepName) {
            await entity.delete();
          }
        } on FileSystemException {
          // Ignore locked files.
        }
      }
    } on FileSystemException {
      // Ignore directory listing failures.
    }
  }

  Future<void> _closeRafQuietly(RandomAccessFile? raf) async {
    if (raf == null) return;
    try {
      await raf.close();
    } catch (_) {}
  }

  Future<void> _safeDeleteFile(File file) async {
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }
}
