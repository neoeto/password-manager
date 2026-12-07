import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Semantic version representation for application releases and comparisons.
@immutable
class AppVersion implements Comparable<AppVersion> {
  const AppVersion({
    required this.major,
    required this.minor,
    required this.patch,
    this.prerelease = const [],
    this.buildNumber,
    required this.raw,
  });

  final int major;
  final int minor;
  final int patch;
  final List<String> prerelease;
  final int? buildNumber;
  final String raw;

  static final RegExp _corePattern = RegExp(r'^(\d+)\.(\d+)(?:\.(\d+))?$');
  static final RegExp _prereleaseSegmentPattern = RegExp(r'^[0-9A-Za-z-]+$');
  static final RegExp _digitsOnlyPattern = RegExp(r'^\d+$');

  /// Attempts to parse a version string such as `v1.2.3`, `1.2.3-beta.1+42`, or `1.2`.
  static AppVersion? tryParse(String raw) {
    var trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    if (trimmed.startsWith('v') || trimmed.startsWith('V')) {
      trimmed = trimmed.substring(1).trim();
    }
    if (trimmed.isEmpty) return null;

    int? buildNumber;
    final plusIndex = trimmed.indexOf('+');
    var withoutBuild = trimmed;
    if (plusIndex != -1) {
      final buildPart = trimmed.substring(plusIndex + 1).trim();
      withoutBuild = trimmed.substring(0, plusIndex);
      if (buildPart.isEmpty) return null;
      buildNumber = int.tryParse(buildPart);
    }

    var corePart = withoutBuild;
    var prereleaseParts = const <String>[];
    final dashIndex = withoutBuild.indexOf('-');
    if (dashIndex != -1) {
      corePart = withoutBuild.substring(0, dashIndex);
      final prereleaseRaw = withoutBuild.substring(dashIndex + 1);
      if (prereleaseRaw.isEmpty) return null;
      final splitParts = prereleaseRaw.split('.');
      for (final segment in splitParts) {
        if (segment.isEmpty || !_prereleaseSegmentPattern.hasMatch(segment)) {
          return null;
        }
      }
      prereleaseParts = List<String>.unmodifiable(splitParts);
    }

    final match = _corePattern.firstMatch(corePart);
    if (match == null) return null;

    final major = int.tryParse(match.group(1)!);
    final minor = int.tryParse(match.group(2)!);
    final patch = match.group(3) != null ? int.tryParse(match.group(3)!) : 0;
    if (major == null || minor == null || patch == null) return null;

    return AppVersion(
      major: major,
      minor: minor,
      patch: patch,
      prerelease: prereleaseParts,
      buildNumber: buildNumber,
      raw: raw.trim(),
    );
  }

  /// Parses [raw] into an [AppVersion], throwing [FormatException] if invalid.
  static AppVersion parse(String raw) {
    final parsed = tryParse(raw);
    if (parsed == null) {
      throw FormatException('Invalid semantic version: "$raw"');
    }
    return parsed;
  }

  bool get isPrerelease => prerelease.isNotEmpty;

  String get versionName =>
      '$major.$minor.$patch${prerelease.isEmpty ? '' : '-${prerelease.join('.')}'}';

  String get tag => 'v$versionName';

  String get displayVersion =>
      buildNumber != null ? '$tag (Build $buildNumber)' : tag;

  /// Returns `true` if `this` has higher SemVer precedence than [other].
  bool isNewerThan(AppVersion other) => compareTo(other) > 0;

  @override
  int compareTo(AppVersion other) {
    final majorCmp = major.compareTo(other.major);
    if (majorCmp != 0) return majorCmp;

    final minorCmp = minor.compareTo(other.minor);
    if (minorCmp != 0) return minorCmp;

    final patchCmp = patch.compareTo(other.patch);
    if (patchCmp != 0) return patchCmp;

    // A normal version has higher precedence than a pre-release version.
    if (prerelease.isEmpty && other.prerelease.isEmpty) return 0;
    if (prerelease.isEmpty) return 1;
    if (other.prerelease.isEmpty) return -1;

    final minLen = prerelease.length < other.prerelease.length
        ? prerelease.length
        : other.prerelease.length;
    for (var i = 0; i < minLen; i++) {
      final a = prerelease[i];
      final b = other.prerelease[i];
      if (a == b) continue;

      final aIsNum = _digitsOnlyPattern.hasMatch(a);
      final bIsNum = _digitsOnlyPattern.hasMatch(b);
      if (aIsNum && bIsNum) {
        final cmp = int.parse(a).compareTo(int.parse(b));
        if (cmp != 0) return cmp;
      } else if (aIsNum != bIsNum) {
        // Numeric identifiers always have lower precedence than non-numeric.
        return aIsNum ? -1 : 1;
      } else {
        final cmp = a.compareTo(b);
        if (cmp != 0) return cmp;
      }
    }

    return prerelease.length.compareTo(other.prerelease.length);
  }

  AppVersion copyWith({int? buildNumber, String? raw}) {
    return AppVersion(
      major: major,
      minor: minor,
      patch: patch,
      prerelease: prerelease,
      buildNumber: buildNumber ?? this.buildNumber,
      raw: raw ?? this.raw,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppVersion &&
          major == other.major &&
          minor == other.minor &&
          patch == other.patch &&
          listEquals(prerelease, other.prerelease) &&
          buildNumber == other.buildNumber;

  @override
  int get hashCode =>
      Object.hash(major, minor, patch, Object.hashAll(prerelease), buildNumber);

  @override
  String toString() => displayVersion;
}

/// Reads the currently running app version, preferring `APP_RELEASE_TAG` dart-define
/// when provided by CI so prerelease tags (e.g. `v1.1.0-beta.1`) are preserved.
Future<AppVersion> readCurrentAppVersion({
  Future<PackageInfo> Function()? packageInfoLoader,
  String? releaseTagOverride,
}) async {
  const compileTimeTag = String.fromEnvironment('APP_RELEASE_TAG');
  final tagCandidate = (releaseTagOverride ?? compileTimeTag).trim();

  PackageInfo? info;
  try {
    info = await (packageInfoLoader ?? PackageInfo.fromPlatform)();
  } on MissingPluginException {
    info = null;
  } on PlatformException {
    info = null;
  }

  final buildNumber = info != null ? int.tryParse(info.buildNumber.trim()) : null;

  if (tagCandidate.isNotEmpty) {
    final parsedTag = AppVersion.tryParse(tagCandidate);
    if (parsedTag != null) {
      return parsedTag.copyWith(
        buildNumber: buildNumber ?? parsedTag.buildNumber,
      );
    }
  }

  if (info != null) {
    final parsedInfo = AppVersion.tryParse(info.version);
    if (parsedInfo != null) {
      return parsedInfo.copyWith(
        buildNumber: buildNumber ?? parsedInfo.buildNumber,
      );
    }
  }

  return AppVersion.parse('1.0.0+1');
}
