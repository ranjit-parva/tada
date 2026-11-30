import 'dart:async';

import 'package:tada/update/app_version.dart';
import 'package:tada/update/release.dart';
import 'package:tada/update/update_platform.dart';

/// GitHub's "latest release" JSON, trimmed to what matters, as for `tool/release.sh`'s
/// releases: tag `v<name>`, one APK named `tada-<name>-build<N>.apk`.
Map<String, Object?> githubRelease({
  String tag = 'v0.1.3',
  String? asset = 'tada-0.1.3-build4.apk',
  String body = 'Tada now updates itself.\n\n- One tap installs it',
  int size = 58720256,
  bool draft = false,
  bool prerelease = false,
}) => {
  'url': 'https://api.github.com/repos/ranjit-parva/tada/releases/261',
  'html_url': 'https://github.com/ranjit-parva/tada/releases/tag/$tag',
  'id': 261,
  'tag_name': tag,
  'target_commitish': 'main',
  'name': 'Tada ${tag.substring(1)}',
  'draft': draft,
  'prerelease': prerelease,
  'created_at': '2026-11-30T10:00:00Z',
  'published_at': '2026-11-30T10:01:00Z',
  'assets': [
    if (asset != null)
      {
        'url':
            'https://api.github.com/repos/ranjit-parva/tada/releases/assets/9',
        'id': 9,
        'name': asset,
        'label': '',
        'content_type': 'application/vnd.android.package-archive',
        'state': 'uploaded',
        'size': size,
        'download_count': 0,
        'browser_download_url':
            'https://github.com/ranjit-parva/tada/releases/download/$tag/$asset',
      },
  ],
  'tarball_url': 'https://api.github.com/repos/ranjit-parva/tada/tarball/$tag',
  'body': body,
};

/// A phone for the updater: answers from fields, records what it was asked.
class FakeUpdatePlatform extends UpdatePlatform {
  FakeUpdatePlatform({this.installed, this.json, this.error});

  AppVersion? installed;
  Object? json;
  Object? error;
  bool allowed = false;
  int fetches = 0;
  int settingsOpened = 0;
  final List<String> installs = [];

  /// The running download: report progress with [progress], finish with [finish].
  void Function(double progress)? progress;
  Completer<String>? _download;
  UpdateCancel? cancel;

  void finish([String path = '/cache/updates/tada.apk']) =>
      _download!.complete(path);

  void fail() => _download!.completeError(Exception('offline'));

  @override
  bool get supported => true;

  @override
  Future<AppVersion?> installedVersion() async => installed;

  @override
  Future<Object?> fetchJson(Uri url) async {
    fetches++;
    if (error != null) throw error!;
    return json;
  }

  @override
  Future<String> download(
    Release release, {
    required void Function(double progress) onProgress,
    required UpdateCancel cancel,
  }) {
    progress = onProgress;
    this.cancel = cancel;
    return (_download = Completer<String>()).future;
  }

  @override
  Future<bool> canInstall() async => allowed;

  @override
  Future<void> openInstallSettings() async => settingsOpened++;

  @override
  Future<bool> install(String path) async {
    installs.add(path);
    return true;
  }

  @override
  Future<void> cleanUp(AppVersion installed) async {}
}
