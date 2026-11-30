import 'app_version.dart';
import 'release.dart';
import 'update_platform_io.dart'
    if (dart.library.js_interop) 'update_platform_web.dart'
    as platform;

/// What the updater needs from the phone. Android has the real one; the web (the Mac app
/// updates through `tool/mac.sh`), other platforms and `flutter test` get
/// [NoUpdatePlatform]. The conditional import keeps `dart:io` out of the web build.
abstract class UpdatePlatform {
  const UpdatePlatform();

  /// Whether this platform updates itself from GitHub releases (Android only).
  bool get supported;

  /// The installed app's version, from Android's package manager; null if unknown.
  Future<AppVersion?> installedVersion();

  /// GETs [url] and decodes its JSON; null for 404 (no release yet). Throws for anything
  /// else: offline, rate limit, server error.
  Future<Object?> fetchJson(Uri url);

  /// Downloads [release]'s APK, or reuses a complete earlier download, calling
  /// [onProgress] with 0 to 1; returns the file's path. [cancel] stops it.
  Future<String> download(
    Release release, {
    required void Function(double progress) onProgress,
    required UpdateCancel cancel,
  });

  /// Whether Android lets Tada install apps: "Install unknown apps" on Android 8 and
  /// later, switched on once per app; Android 7 always lets a sideloaded app.
  Future<bool> canInstall();

  /// Opens Tada's "Install unknown apps" page in Android's settings.
  Future<void> openInstallSettings();

  /// Hands the APK at [path] to Android's installer; false when none opened.
  Future<bool> install(String path);

  /// Deletes downloaded APKs that are no newer than [installed].
  Future<void> cleanUp(AppVersion installed);
}

/// Stops a download.
class UpdateCancel {
  bool _cancelled = false;
  final List<void Function()> _listeners = [];

  bool get isCancelled => _cancelled;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    for (final listener in List.of(_listeners)) {
      listener();
    }
  }

  /// Calls [listener] on cancel (at once if already cancelled).
  void onCancel(void Function() listener) {
    if (_cancelled) {
      listener();
    } else {
      _listeners.add(listener);
    }
  }
}

/// The web, desktop and tests: no updates.
class NoUpdatePlatform extends UpdatePlatform {
  const NoUpdatePlatform();

  @override
  bool get supported => false;

  @override
  Future<AppVersion?> installedVersion() async => null;

  @override
  Future<Object?> fetchJson(Uri url) =>
      Future.error(UnsupportedError('No updates on this platform'));

  @override
  Future<String> download(
    Release release, {
    required void Function(double progress) onProgress,
    required UpdateCancel cancel,
  }) => Future.error(UnsupportedError('No updates on this platform'));

  @override
  Future<bool> canInstall() async => false;

  @override
  Future<void> openInstallSettings() async {}

  @override
  Future<bool> install(String path) async => false;

  @override
  Future<void> cleanUp(AppVersion installed) async {}
}

/// This platform's updater.
UpdatePlatform platformUpdates() => platform.createUpdatePlatform();
