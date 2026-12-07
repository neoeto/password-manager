import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'app_version.dart';
import 'update_models.dart';

/// Fetches release metadata from GitHub (`update-manifest.json` primary + REST API fallback).
class GitHubReleaseClient {
  GitHubReleaseClient({
    this.repoOwner = defaultRepoOwner,
    this.repoName = defaultRepoName,
    HttpClient Function()? httpClientFactory,
    Uri? manifestUriOverride,
    Uri? apiReleasesUriOverride,
    @visibleForTesting bool Function(Uri uri)? trustValidator,
  }) : _httpClientFactory = httpClientFactory ?? _defaultHttpClientFactory,
       _manifestUriOverride = manifestUriOverride,
       _apiReleasesUriOverride = apiReleasesUriOverride,
       _trustValidator = trustValidator ?? isTrustedDownloadUri;

  static const defaultRepoOwner = 'neoeto';
  static const defaultRepoName = 'password-manager';
  static const _requestTimeout = Duration(seconds: 15);
  static const _maxRedirects = 5;
  static const _userAgent = 'NeoPass-Updater';

  final String repoOwner;
  final String repoName;
  final HttpClient Function() _httpClientFactory;
  final Uri? _manifestUriOverride;
  final Uri? _apiReleasesUriOverride;
  final bool Function(Uri uri) _trustValidator;

  Uri get latestManifestUri =>
      _manifestUriOverride ??
      Uri.parse(
        'https://github.com/$repoOwner/$repoName/releases/latest/download/update-manifest.json',
      );

  Uri get apiReleasesUri =>
      _apiReleasesUriOverride ??
      Uri.parse(
        'https://api.github.com/repos/$repoOwner/$repoName/releases?per_page=15',
      );

  Uri releaseTagPageUri(String tag) =>
      Uri.parse('https://github.com/$repoOwner/$repoName/releases/tag/$tag');

  static HttpClient _defaultHttpClientFactory() {
    return HttpClient()..connectionTimeout = _requestTimeout;
  }

  /// Validates that [uri] uses HTTPS and points to a trusted GitHub host.
  static bool isTrustedDownloadUri(Uri uri) {
    if (uri.scheme.toLowerCase() != 'https') return false;
    final host = uri.host.toLowerCase();
    if (host.isEmpty) return false;
    if (host == 'github.com' || host == 'api.github.com') {
      return true;
    }
    if (host.length > '.githubusercontent.com'.length &&
        host.endsWith('.githubusercontent.com')) {
      return true;
    }
    return false;
  }

  /// Parses `SHA256SUMS.txt` content (`<64-hex>  <filename>`) into `{filename: sha256}`.
  static Map<String, String> parseSha256Sums(String content) {
    final result = <String, String>{};
    final linePattern = RegExp(r'^([0-9a-fA-F]{64})\s+[* ]?(.+?)\s*$');
    for (final rawLine in LineSplitter.split(content)) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      final match = linePattern.firstMatch(line);
      if (match == null) continue;
      final digest = match.group(1)!.toLowerCase();
      final name = match.group(2)!.trim();
      if (name.isNotEmpty) {
        result[name] = digest;
      }
    }
    return result;
  }

  /// Checks GitHub for the newest applicable release for [platform].
  Future<UpdateCheckResult> fetchLatestRelease({
    required UpdateTargetPlatform platform,
    required bool includePrereleases,
    String? cachedEtag,
  }) async {
    if (platform == UpdateTargetPlatform.unsupported) {
      throw const UpdateException(UpdateErrorCode.unsupportedPlatform);
    }

    if (!includePrereleases) {
      final manifestCandidate = await _tryFetchManifest(
        latestManifestUri,
        platform: platform,
      );
      if (manifestCandidate != null) {
        return UpdateCheckResult(release: manifestCandidate);
      }
    }

    return _fetchFromReleasesApi(
      platform: platform,
      includePrereleases: includePrereleases,
      cachedEtag: cachedEtag,
    );
  }

  Future<UpdateReleaseInfo?> _tryFetchManifest(
    Uri uri, {
    required UpdateTargetPlatform platform,
  }) async {
    try {
      final response = await _getWithTrustedRedirects(
        uri,
        headers: const {'Accept': 'application/json'},
      );
      if (response.statusCode != HttpStatus.ok) {
        return null;
      }
      return _parseManifestJson(response.body, platform: platform);
    } on UpdateException {
      return null;
    } on FormatException {
      return null;
    } on IOException {
      return null;
    }
  }

  UpdateReleaseInfo? _parseManifestJson(
    String rawBody, {
    required UpdateTargetPlatform platform,
  }) {
    final decoded = jsonDecode(rawBody);
    if (decoded is! Map<String, dynamic>) {
      throw const UpdateException(UpdateErrorCode.invalidManifest);
    }
    final schemaVersion = (decoded['schemaVersion'] as num?)?.toInt();
    if (schemaVersion != 1) {
      throw const UpdateException(UpdateErrorCode.invalidManifest);
    }

    final tag = (decoded['tag'] as String?)?.trim() ?? '';
    final versionField = (decoded['version'] as String?)?.trim() ?? '';
    final buildNumber = (decoded['buildNumber'] as num?)?.toInt();
    final parsedBase =
        AppVersion.tryParse(tag) ?? AppVersion.tryParse(versionField);
    if (parsedBase == null) {
      throw const UpdateException(UpdateErrorCode.invalidManifest);
    }
    final version = parsedBase.copyWith(
      buildNumber: buildNumber ?? parsedBase.buildNumber,
    );

    final assetsRaw = decoded['assets'];
    if (assetsRaw is! Map<String, dynamic>) {
      return null;
    }
    final platformRaw = assetsRaw[platform.name];
    if (platformRaw is! Map<String, dynamic>) {
      // Partial release that skipped this platform: fall back to API list.
      return null;
    }

    final assetName = (platformRaw['name'] as String?)?.trim() ?? '';
    final assetUrlRaw = (platformRaw['url'] as String?)?.trim() ?? '';
    final assetUri = Uri.tryParse(assetUrlRaw);
    if (assetName.isEmpty || assetUri == null || !_trustValidator(assetUri)) {
      throw UpdateException(
        UpdateErrorCode.untrustedDownloadHost,
        assetUrlRaw,
      );
    }

    final sha256Raw = (platformRaw['sha256'] as String?)?.trim().toLowerCase();
    final size = (platformRaw['size'] as num?)?.toInt();

    final releaseUrlRaw = (decoded['releaseUrl'] as String?)?.trim();
    final parsedReleaseUrl = releaseUrlRaw != null
        ? Uri.tryParse(releaseUrlRaw)
        : null;
    final releaseUrl =
        parsedReleaseUrl != null && _trustValidator(parsedReleaseUrl)
        ? parsedReleaseUrl
        : releaseTagPageUri(tag.isNotEmpty ? tag : version.tag);

    final publishedAtRaw = decoded['publishedAt'] as String?;
    final publishedAt = publishedAtRaw != null
        ? DateTime.tryParse(publishedAtRaw)?.toUtc()
        : null;

    return UpdateReleaseInfo(
      tag: tag.isNotEmpty ? tag : version.tag,
      version: version,
      publishedAt: publishedAt,
      isPrerelease: decoded['prerelease'] as bool? ?? version.isPrerelease,
      releaseNotes: (decoded['notes'] as String?) ?? '',
      releaseUrl: releaseUrl,
      asset: UpdateAsset(
        name: assetName,
        downloadUrl: assetUri,
        size: size,
        sha256: sha256Raw != null && _isValidSha256(sha256Raw)
            ? sha256Raw
            : null,
      ),
    );
  }

  Future<UpdateCheckResult> _fetchFromReleasesApi({
    required UpdateTargetPlatform platform,
    required bool includePrereleases,
    String? cachedEtag,
  }) async {
    final headers = <String, String>{
      'Accept': 'application/vnd.github+json',
      if (cachedEtag != null && cachedEtag.isNotEmpty)
        'If-None-Match': cachedEtag,
    };

    final _HttpTextResponse response;
    try {
      response = await _getWithTrustedRedirects(
        apiReleasesUri,
        headers: headers,
      );
    } on UpdateException {
      rethrow;
    } on IOException catch (e) {
      throw UpdateException(UpdateErrorCode.networkError, e.toString());
    }

    if (response.statusCode == HttpStatus.notModified) {
      return UpdateCheckResult(etag: response.etag ?? cachedEtag, notModified: true);
    }
    if (response.statusCode == HttpStatus.forbidden ||
        response.statusCode == HttpStatus.tooManyRequests) {
      throw const UpdateException(UpdateErrorCode.rateLimited);
    }
    if (response.statusCode == HttpStatus.notFound) {
      return UpdateCheckResult(etag: response.etag);
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw UpdateException(
        UpdateErrorCode.networkError,
        'HTTP ${response.statusCode}',
      );
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! List) {
      throw const UpdateException(UpdateErrorCode.invalidManifest);
    }

    _ApiReleaseCandidate? bestCandidate;
    for (final item in decoded) {
      if (item is! Map<String, dynamic>) continue;
      if (item['draft'] == true) continue;
      final isPrerelease = item['prerelease'] == true;
      if (isPrerelease && !includePrereleases) continue;

      final tagName = (item['tag_name'] as String?)?.trim() ?? '';
      final parsedVersion = AppVersion.tryParse(tagName);
      if (parsedVersion == null) continue;

      final assetsList = item['assets'];
      if (assetsList is! List) continue;

      final matchedAsset = _findPlatformAsset(assetsList, platform);
      if (matchedAsset == null) continue;

      if (bestCandidate == null ||
          parsedVersion.isNewerThan(bestCandidate.version)) {
        bestCandidate = _ApiReleaseCandidate(
          json: item,
          tag: tagName,
          version: parsedVersion,
          isPrerelease: isPrerelease,
          assetJson: matchedAsset,
          allAssets: assetsList.whereType<Map<String, dynamic>>().toList(),
        );
      }
    }

    if (bestCandidate == null) {
      return UpdateCheckResult(etag: response.etag);
    }

    // Prefer manifest inside this release if present (provides buildNumber & sha256).
    final manifestAsset = _findAssetByName(
      bestCandidate.allAssets,
      'update-manifest.json',
    );
    if (manifestAsset != null) {
      final manifestDownloadUrl =
          (manifestAsset['browser_download_url'] as String?)?.trim() ?? '';
      final manifestUri = Uri.tryParse(manifestDownloadUrl);
      if (manifestUri != null && _trustValidator(manifestUri)) {
        final fromManifest = await _tryFetchManifest(
          manifestUri,
          platform: platform,
        );
        if (fromManifest != null) {
          return UpdateCheckResult(
            release: fromManifest,
            etag: response.etag,
          );
        }
      }
    }

    final assetName = (bestCandidate.assetJson['name'] as String?)?.trim() ?? '';
    final assetUrlRaw =
        (bestCandidate.assetJson['browser_download_url'] as String?)?.trim() ??
        '';
    final assetUri = Uri.tryParse(assetUrlRaw);
    if (assetName.isEmpty || assetUri == null || !_trustValidator(assetUri)) {
      throw UpdateException(
        UpdateErrorCode.untrustedDownloadHost,
        assetUrlRaw,
      );
    }

    String? sha256;
    final sumsAsset = _findAssetByName(
      bestCandidate.allAssets,
      'SHA256SUMS.txt',
    );
    if (sumsAsset != null) {
      final sumsUrlRaw =
          (sumsAsset['browser_download_url'] as String?)?.trim() ?? '';
      final sumsUri = Uri.tryParse(sumsUrlRaw);
      if (sumsUri != null && _trustValidator(sumsUri)) {
        try {
          final sumsResponse = await _getWithTrustedRedirects(sumsUri);
          if (sumsResponse.statusCode == HttpStatus.ok) {
            final sums = parseSha256Sums(sumsResponse.body);
            sha256 = sums[assetName];
          }
        } on IOException {
          // Propagate checksumMissing cleanly when downloader verifies or allow inspection.
        } on UpdateException {
          // Ignore manifest/sums fetch error; sha256 stays null.
        }
      }
    }

    final htmlUrlRaw = (bestCandidate.json['html_url'] as String?)?.trim();
    final htmlUri = htmlUrlRaw != null ? Uri.tryParse(htmlUrlRaw) : null;
    final releaseUrl = htmlUri != null && _trustValidator(htmlUri)
        ? htmlUri
        : releaseTagPageUri(bestCandidate.tag);

    final publishedAtRaw = bestCandidate.json['published_at'] as String?;
    final publishedAt = publishedAtRaw != null
        ? DateTime.tryParse(publishedAtRaw)?.toUtc()
        : null;

    return UpdateCheckResult(
      etag: response.etag,
      release: UpdateReleaseInfo(
        tag: bestCandidate.tag,
        version: bestCandidate.version,
        publishedAt: publishedAt,
        isPrerelease: bestCandidate.isPrerelease,
        releaseNotes: (bestCandidate.json['body'] as String?) ?? '',
        releaseUrl: releaseUrl,
        asset: UpdateAsset(
          name: assetName,
          downloadUrl: assetUri,
          size: (bestCandidate.assetJson['size'] as num?)?.toInt(),
          sha256: sha256,
        ),
      ),
    );
  }

  Map<String, dynamic>? _findAssetByName(
    List<Map<String, dynamic>> assets,
    String targetName,
  ) {
    for (final asset in assets) {
      if ((asset['name'] as String?)?.trim() == targetName) {
        return asset;
      }
    }
    return null;
  }

  Map<String, dynamic>? _findPlatformAsset(
    List<dynamic> assets,
    UpdateTargetPlatform platform,
  ) {
    final preferredSuffix = switch (platform) {
      UpdateTargetPlatform.android => '-android.apk',
      UpdateTargetPlatform.windows => '-windows-x64.zip',
      UpdateTargetPlatform.macos => '-macos-unsigned.dmg',
      UpdateTargetPlatform.ios => '-ios-unsigned.ipa',
      UpdateTargetPlatform.unsupported => '',
    };
    final fallbackExtension = switch (platform) {
      UpdateTargetPlatform.android => '.apk',
      UpdateTargetPlatform.windows => '.zip',
      UpdateTargetPlatform.macos => '.dmg',
      UpdateTargetPlatform.ios => '.ipa',
      UpdateTargetPlatform.unsupported => '',
    };

    Map<String, dynamic>? fallback;
    for (final raw in assets) {
      if (raw is! Map<String, dynamic>) continue;
      final name = ((raw['name'] as String?) ?? '').trim().toLowerCase();
      if (name.isEmpty) continue;
      if (preferredSuffix.isNotEmpty && name.endsWith(preferredSuffix)) {
        return raw;
      }
      if (fallback == null &&
          fallbackExtension.isNotEmpty &&
          name.endsWith(fallbackExtension)) {
        fallback = raw;
      }
    }
    return fallback;
  }

  Future<_HttpTextResponse> _getWithTrustedRedirects(
    Uri initialUri, {
    Map<String, String> headers = const {},
  }) async {
    final client = _httpClientFactory();
    try {
      var currentUri = initialUri;
      for (var redirectCount = 0; redirectCount <= _maxRedirects; redirectCount++) {
        if (!_trustValidator(currentUri)) {
          throw UpdateException(
            UpdateErrorCode.untrustedDownloadHost,
            currentUri.toString(),
          );
        }

        final request = await client.getUrl(currentUri).timeout(_requestTimeout);
        request.followRedirects = false;
        request.headers.set(HttpHeaders.userAgentHeader, _userAgent);
        headers.forEach((key, value) {
          request.headers.set(key, value);
        });

        final response = await request.close().timeout(_requestTimeout);
        if (_isRedirectStatus(response.statusCode)) {
          final location = response.headers.value(HttpHeaders.locationHeader);
          await response.drain<void>();
          if (location == null || location.isEmpty) {
            throw const UpdateException(UpdateErrorCode.networkError, 'Empty redirect');
          }
          currentUri = currentUri.resolve(location);
          continue;
        }

        final body = await utf8.decoder.bind(response).join().timeout(_requestTimeout);
        return _HttpTextResponse(
          statusCode: response.statusCode,
          body: body,
          etag: response.headers.value(HttpHeaders.etagHeader),
        );
      }
      throw const UpdateException(
        UpdateErrorCode.networkError,
        'Too many redirects',
      );
    } finally {
      client.close(force: true);
    }
  }

  static bool _isRedirectStatus(int statusCode) =>
      statusCode == HttpStatus.movedPermanently ||
      statusCode == HttpStatus.found ||
      statusCode == HttpStatus.seeOther ||
      statusCode == HttpStatus.temporaryRedirect ||
      statusCode == HttpStatus.permanentRedirect;

  static bool _isValidSha256(String value) =>
      RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(value);
}

class _HttpTextResponse {
  const _HttpTextResponse({
    required this.statusCode,
    required this.body,
    this.etag,
  });

  final int statusCode;
  final String body;
  final String? etag;
}

class _ApiReleaseCandidate {
  const _ApiReleaseCandidate({
    required this.json,
    required this.tag,
    required this.version,
    required this.isPrerelease,
    required this.assetJson,
    required this.allAssets,
  });

  final Map<String, dynamic> json;
  final String tag;
  final AppVersion version;
  final bool isPrerelease;
  final Map<String, dynamic> assetJson;
  final List<Map<String, dynamic>> allAssets;
}
