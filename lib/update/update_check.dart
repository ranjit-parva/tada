import 'package:shared_preferences/shared_preferences.dart';

import 'app_version.dart';
import 'release.dart';

/// What a check found.
enum UpdateStatus {
  /// Not checked: the last check was less than a day ago.
  skipped,

  /// Nothing newer than what's installed (or no release yet).
  upToDate,

  /// [UpdateCheck.release] is newer.
  available,

  /// Offline, rate-limited, or GitHub said something unexpected. Nothing is saved, so the
  /// next launch tries again.
  failed,
}

/// The result of [UpdateChecker.check].
class UpdateCheck {
  const UpdateCheck(this.status, {this.release, this.error});

  final UpdateStatus status;

  /// The latest release, when there is one Tada can install.
  final Release? release;
  final Object? error;
}

/// The once-a-day check: asks GitHub for the latest release and compares it with the
/// installed version.
class UpdateChecker {
  UpdateChecker({
    required this.fetchLatest,
    required this.prefs,
    DateTime Function()? now,
    this.interval = const Duration(days: 1),
  }) : now = now ?? DateTime.now;

  /// The latest release's JSON, decoded; null when there's no release yet. Throws when it
  /// can't tell (offline, rate limit, server error).
  final Future<Object?> Function() fetchLatest;
  final UpdatePrefs prefs;
  final DateTime Function() now;

  /// How long after a successful check the next automatic one may run.
  final Duration interval;

  /// Checks for a version newer than [installed]. Unless [force] (the menu's "Check for
  /// updates"), it runs at most once per [interval]; failures don't count, so they retry
  /// at the next launch.
  Future<UpdateCheck> check(AppVersion installed, {bool force = false}) async {
    final at = now();
    if (!force) {
      final last = await prefs.lastCheck();
      // A clock set back (last check "in the future") doesn't block checks for days.
      if (last != null && !last.isAfter(at) && at.difference(last) < interval) {
        return const UpdateCheck(UpdateStatus.skipped);
      }
    }
    final Object? json;
    try {
      json = await fetchLatest();
    } catch (error) {
      return UpdateCheck(UpdateStatus.failed, error: error);
    }
    await prefs.setLastCheck(at);
    final release = Release.fromGitHub(json);
    if (release != null && release.version.isNewerThan(installed)) {
      return UpdateCheck(UpdateStatus.available, release: release);
    }
    return UpdateCheck(UpdateStatus.upToDate, release: release);
  }
}

/// When the last successful check ran.
abstract class UpdatePrefs {
  Future<DateTime?> lastCheck();
  Future<void> setLastCheck(DateTime at);
}

/// [UpdatePrefs] in `shared_preferences`, under `update.lastCheck` (milliseconds since
/// the epoch).
class SharedUpdatePrefs implements UpdatePrefs {
  const SharedUpdatePrefs();

  static const _key = 'update.lastCheck';

  @override
  Future<DateTime?> lastCheck() async {
    try {
      final ms = (await SharedPreferences.getInstance()).getInt(_key);
      return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> setLastCheck(DateTime at) async {
    try {
      await (await SharedPreferences.getInstance()).setInt(
        _key,
        at.millisecondsSinceEpoch,
      );
    } catch (_) {
      // Not saved: the next launch checks again, which is harmless.
    }
  }
}

/// [UpdatePrefs] in memory, for tests.
class MemoryUpdatePrefs implements UpdatePrefs {
  MemoryUpdatePrefs([this.last]);

  DateTime? last;

  @override
  Future<DateTime?> lastCheck() async => last;

  @override
  Future<void> setLastCheck(DateTime at) async => last = at;
}
