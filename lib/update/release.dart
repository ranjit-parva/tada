import 'package:flutter/foundation.dart';

import 'app_version.dart';

/// Where the updater looks: the latest release of github.com/ranjit-parva/tada, through
/// GitHub's API (no sign-in; 60 requests an hour per address, plenty for once a day). A
/// test build points it at a mock with `--dart-define=TADA_UPDATE_URL=http://...`.
const latestReleaseUrl = String.fromEnvironment(
  'TADA_UPDATE_URL',
  defaultValue:
      'https://api.github.com/repos/ranjit-parva/tada/releases/latest',
);

/// The newest published release of Tada, as the updater needs it.
@immutable
class Release {
  const Release({
    required this.version,
    required this.notes,
    required this.apkName,
    required this.apkUrl,
    required this.apkSize,
    this.pageUrl,
  });

  /// From the tag ("v0.1.2"), with the build number from the APK's name
  /// ("tada-0.1.2-build3.apk", as `tool/release.sh` names it) when it has one.
  final AppVersion version;

  /// What's new, as plain text for the card.
  final String notes;

  final String apkName;
  final Uri apkUrl;

  /// In bytes; 0 if GitHub didn't say.
  final int apkSize;

  /// The release's page on GitHub.
  final Uri? pageUrl;

  static final _buildInName = RegExp(r'[-_.]build(\d+)\.apk$');

  /// Reads the JSON of GitHub's "latest release" endpoint. Null when it isn't a release
  /// Tada can install: a draft or pre-release, no version in the tag, or no APK attached.
  static Release? fromGitHub(Object? json) {
    if (json is! Map) return null;
    if (json['draft'] == true || json['prerelease'] == true) return null;
    final tag = json['tag_name'];
    if (tag is! String) return null;
    var version = AppVersion.tryParse(tag);
    if (version == null) return null;

    Map? apk;
    final assets = json['assets'];
    if (assets is List) {
      for (final asset in assets) {
        if (asset is Map &&
            asset['name'] is String &&
            (asset['name'] as String).toLowerCase().endsWith('.apk') &&
            asset['browser_download_url'] is String &&
            (asset['state'] == null || asset['state'] == 'uploaded')) {
          apk = asset;
          break;
        }
      }
    }
    if (apk == null) return null;
    final url = Uri.tryParse(apk['browser_download_url'] as String);
    if (url == null || !url.hasScheme) return null;
    final name = apk['name'] as String;

    if (version.build == null) {
      final build = _buildInName.firstMatch(name.toLowerCase())?.group(1);
      if (build != null) version = version.withBuild(int.parse(build));
    }
    final page = json['html_url'];
    final size = apk['size'];
    final body = json['body'];
    return Release(
      version: version,
      notes: cleanNotes(body is String ? body : ''),
      apkName: name,
      apkUrl: url,
      apkSize: size is int ? size : 0,
      pageUrl: page is String ? Uri.tryParse(page) : null,
    );
  }
}

/// Release notes from Markdown to plain text for the card: no comments, headings' hashes,
/// bold or code marks, and "- " bullets as "• ".
String cleanNotes(String markdown) {
  var text = markdown
      .replaceAll('\r\n', '\n')
      .replaceAll(RegExp(r'<!--[\s\S]*?-->'), '');
  text = text
      .split('\n')
      .map((line) {
        var l = line.trimRight();
        l = l.replaceFirst(RegExp(r'^#{1,6}\s+'), '');
        l = l.replaceFirstMapped(
          RegExp(r'^(\s*)[-*+]\s+'),
          (m) => '${m.group(1)}• ',
        );
        return l.replaceAll('**', '').replaceAll('__', '').replaceAll('`', '');
      })
      .join('\n');
  return text.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
}
