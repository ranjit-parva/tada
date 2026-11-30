import 'package:flutter/foundation.dart';

/// A version the way pubspec.yaml writes it: a name, major.minor.patch, and a build
/// number, as in "0.1.2+3". Android shows the name; it installs an update only when the
/// build number (its versionCode) is higher than the installed one.
@immutable
class AppVersion {
  const AppVersion(this.major, this.minor, this.patch, {this.build});

  final int major;
  final int minor;
  final int patch;

  /// The build number, or null when unknown (a tag such as "v0.1.2" doesn't say).
  final int? build;

  static final _pattern = RegExp(
    r'^v?(\d+)(?:\.(\d+))?(?:\.(\d+))?(?:\+(\d+))?$',
  );

  /// Reads "0.1.2+3", "0.1.2", "v0.1.2" or "1.4"; null for anything else.
  static AppVersion? tryParse(String text) {
    final match = _pattern.firstMatch(text.trim());
    if (match == null) return null;
    int? part(int group) =>
        match.group(group) == null ? null : int.parse(match.group(group)!);
    return AppVersion(part(1)!, part(2) ?? 0, part(3) ?? 0, build: part(4));
  }

  /// "0.1.2": what Android and the update card show.
  String get name => '$major.$minor.$patch';

  /// The same version with [build] as its build number.
  AppVersion withBuild(int? build) =>
      AppVersion(major, minor, patch, build: build);

  /// Compares names only: negative when this one is older, 0 when equal.
  int compareName(AppVersion other) {
    if (major != other.major) return major.compareTo(other.major);
    if (minor != other.minor) return minor.compareTo(other.minor);
    return patch.compareTo(other.patch);
  }

  /// Whether this version should replace [installed]: a newer name, or the same name with
  /// a higher build. When both build numbers are known, a build that isn't higher never
  /// counts, whatever the name says: Android would refuse to install it.
  bool isNewerThan(AppVersion installed) {
    final byName = compareName(installed);
    final mine = build, theirs = installed.build;
    if (mine != null && theirs != null) {
      return mine > theirs && byName >= 0;
    }
    return byName > 0;
  }

  @override
  bool operator ==(Object other) =>
      other is AppVersion &&
      other.major == major &&
      other.minor == minor &&
      other.patch == patch &&
      other.build == build;

  @override
  int get hashCode => Object.hash(major, minor, patch, build);

  /// "0.1.2+3", or "0.1.2" without a build number.
  @override
  String toString() => build == null ? name : '$name+$build';
}
