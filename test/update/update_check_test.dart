import 'package:flutter_test/flutter_test.dart';
import 'package:tada/update/app_version.dart';
import 'package:tada/update/update_check.dart';

import 'fakes.dart';

void main() {
  final installed = AppVersion.tryParse('0.1.2+3')!;
  late DateTime now;
  late MemoryUpdatePrefs prefs;
  late int fetches;
  Object? json;
  Object? error;

  UpdateChecker checker() => UpdateChecker(
    fetchLatest: () async {
      fetches++;
      if (error != null) throw error!;
      return json;
    },
    prefs: prefs,
    now: () => now,
  );

  setUp(() {
    now = DateTime(2026, 11, 30, 9);
    prefs = MemoryUpdatePrefs();
    fetches = 0;
    json = githubRelease();
    error = null;
  });

  test('a newer release is available', () async {
    final result = await checker().check(installed);
    expect(result.status, UpdateStatus.available);
    expect(result.release!.version.toString(), '0.1.3+4');
    expect(prefs.last, now);
  });

  test('the installed release is up to date', () async {
    json = githubRelease(tag: 'v0.1.2', asset: 'tada-0.1.2-build3.apk');
    final result = await checker().check(installed);
    expect(result.status, UpdateStatus.upToDate);
    expect(result.release!.version, installed);
  });

  test('no release yet (404) is up to date', () async {
    json = null;
    expect((await checker().check(installed)).status, UpdateStatus.upToDate);
  });

  test('at most once a day, unless asked from the menu', () async {
    await checker().check(installed);
    now = now.add(const Duration(hours: 23));
    expect((await checker().check(installed)).status, UpdateStatus.skipped);
    expect(fetches, 1);
    expect(
      (await checker().check(installed, force: true)).status,
      UpdateStatus.available,
    );
    expect(fetches, 2);
    now = now.add(const Duration(hours: 24));
    expect((await checker().check(installed)).status, UpdateStatus.available);
    expect(fetches, 3);
  });

  test('failures are quiet and retry at the next launch', () async {
    error = Exception('SocketException: Failed host lookup');
    final result = await checker().check(installed);
    expect(result.status, UpdateStatus.failed);
    expect(prefs.last, isNull);
    error = null;
    now = now.add(const Duration(minutes: 5));
    expect((await checker().check(installed)).status, UpdateStatus.available);
  });

  test('a rate limit answer (403 JSON) or junk is not an update', () async {
    json = {'message': 'API rate limit exceeded for 1.2.3.4.'};
    expect((await checker().check(installed)).status, UpdateStatus.upToDate);
  });

  test('a clock set back does not block checks', () async {
    prefs.last = now.add(const Duration(days: 30));
    expect((await checker().check(installed)).status, UpdateStatus.available);
  });
}
