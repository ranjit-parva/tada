import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'app_version.dart';
import 'release.dart';
import 'update_platform.dart';

/// Android gets updates; other native platforms (macOS, iOS) and `flutter test` don't.
UpdatePlatform createUpdatePlatform() =>
    Platform.isAndroid && !Platform.environment.containsKey('FLUTTER_TEST')
    ? AndroidUpdatePlatform()
    : const NoUpdatePlatform();

/// Updates on Android: HTTP and the download in Dart (`dart:io`), and a small channel to
/// `UpdateInstaller.kt` for the version, the one-time install permission and the system
/// installer. The APK goes to the app's cache folder, `updates/`, which the manifest's
/// FileProvider shares with the installer.
class AndroidUpdatePlatform extends UpdatePlatform {
  AndroidUpdatePlatform();

  static const _channel = MethodChannel('dev.ranjit.tada/update');

  static final _apkName = RegExp(r'^tada-(\d+\.\d+\.\d+)-build(\d+)\.apk$');

  @override
  bool get supported => true;

  @override
  Future<AppVersion?> installedVersion() async {
    try {
      final info = await _channel.invokeMapMethod<String, Object?>('version');
      if (info == null) return null;
      return AppVersion.tryParse('${info['name']}+${info['build']}');
    } catch (_) {
      return null;
    }
  }

  HttpClient _client() => HttpClient()
    ..connectionTimeout = const Duration(seconds: 15)
    ..idleTimeout = const Duration(seconds: 15)
    ..userAgent = 'Tada-updater';

  @override
  Future<Object?> fetchJson(Uri url) async {
    final client = _client();
    try {
      final request = await client.getUrl(url);
      request.headers
        ..set(HttpHeaders.acceptHeader, 'application/vnd.github+json')
        ..set('X-GitHub-Api-Version', '2022-11-28');
      final response = await request.close().timeout(
        const Duration(seconds: 20),
      );
      if (response.statusCode == HttpStatus.notFound) {
        await response.drain<void>();
        return null;
      }
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        throw HttpException('HTTP ${response.statusCode}', uri: url);
      }
      final text = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 20));
      return jsonDecode(text);
    } finally {
      client.close(force: true);
    }
  }

  Future<Directory> _folder() async =>
      Directory('${(await getTemporaryDirectory()).path}/updates');

  @override
  Future<String> download(
    Release release, {
    required void Function(double progress) onProgress,
    required UpdateCancel cancel,
  }) async {
    final folder = await _folder();
    await folder.create(recursive: true);
    // Only a plain file name, never a path from the JSON.
    final name = release.apkName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final file = File('${folder.path}/$name');
    if (release.apkSize > 0 &&
        await file.exists() &&
        await file.length() == release.apkSize) {
      onProgress(1);
      return file.path;
    }
    // One download at a time: earlier ones and half-finished files go.
    await for (final old in folder.list()) {
      if (old.path != file.path) await _delete(old);
    }

    final part = File('${file.path}.part');
    final client = _client();
    cancel.onCancel(() => client.close(force: true));
    IOSink? sink;
    try {
      final request = await client.getUrl(release.apkUrl);
      final response = await request.close().timeout(
        const Duration(seconds: 30),
      );
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        throw HttpException('HTTP ${response.statusCode}', uri: release.apkUrl);
      }
      final total = response.contentLength > 0
          ? response.contentLength
          : release.apkSize;
      sink = part.openWrite();
      var received = 0;
      var shown = -1;
      // A stall of 30 s without a byte counts as a failure.
      await for (final chunk in response.timeout(const Duration(seconds: 30))) {
        if (cancel.isCancelled) throw const _Cancelled();
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) {
          final percent = received * 100 ~/ total;
          if (percent != shown) {
            shown = percent;
            onProgress((received / total).clamp(0, 1).toDouble());
          }
        }
      }
      await sink.close();
      sink = null;
      if (cancel.isCancelled) throw const _Cancelled();
      if (release.apkSize > 0 && received != release.apkSize) {
        throw HttpException(
          'Got $received of ${release.apkSize} bytes',
          uri: release.apkUrl,
        );
      }
      await part.rename(file.path);
      onProgress(1);
      return file.path;
    } catch (_) {
      await sink?.close().catchError((_) {});
      await _delete(part);
      rethrow;
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<bool> canInstall() async {
    try {
      return await _channel.invokeMethod<bool>('canInstall') ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> openInstallSettings() async {
    try {
      await _channel.invokeMethod<bool>('openInstallSettings');
    } catch (_) {
      // No settings page to open: the installer itself offers the switch.
    }
  }

  @override
  Future<bool> install(String path) async {
    try {
      return await _channel.invokeMethod<bool>('install', {'path': path}) ??
          false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> cleanUp(AppVersion installed) async {
    try {
      final folder = await _folder();
      if (!await folder.exists()) return;
      await for (final entry in folder.list()) {
        final match = _apkName.firstMatch(entry.uri.pathSegments.last);
        final version = match == null
            ? null
            : AppVersion.tryParse('${match.group(1)}+${match.group(2)}');
        if (version == null || !version.isNewerThan(installed)) {
          await _delete(entry);
        }
      }
    } catch (_) {
      // Leftovers cost a little space and go next time.
    }
  }

  static Future<void> _delete(FileSystemEntity entity) async {
    try {
      await entity.delete(recursive: true);
    } catch (_) {}
  }
}

class _Cancelled implements Exception {
  const _Cancelled();
}
