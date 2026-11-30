import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:tada/ui/snack.dart';

import 'app_version.dart';
import 'release.dart';
import 'update_card.dart';
import 'update_check.dart';
import 'update_platform.dart';

/// This platform's updater: Android's, or [NoUpdatePlatform] on the web and in tests.
final updatePlatformProvider = Provider<UpdatePlatform>(
  (ref) => platformUpdates(),
);

/// Where the last check's time is kept.
final updatePrefsProvider = Provider<UpdatePrefs>(
  (ref) => const SharedUpdatePrefs(),
);

/// Checks [latestReleaseUrl] against the installed version.
final updateCheckerProvider = Provider<UpdateChecker>((ref) {
  final platform = ref.watch(updatePlatformProvider);
  return UpdateChecker(
    fetchLatest: () => platform.fetchJson(Uri.parse(latestReleaseUrl)),
    prefs: ref.watch(updatePrefsProvider),
  );
});

/// The installed version (Android), or null where Tada doesn't update itself.
final installedVersionProvider = FutureProvider<AppVersion?>((ref) {
  final platform = ref.watch(updatePlatformProvider);
  return platform.supported ? platform.installedVersion() : Future.value();
});

/// The launch check, at most once a day: a few seconds after the home screen appears it
/// asks GitHub for the latest release and, when it's newer, shows the update card once
/// nothing else is open on top. Failures stay quiet and retry at the next launch.
/// Draws nothing, and does nothing where Tada doesn't update itself.
class UpdateWatcher extends ConsumerStatefulWidget {
  const UpdateWatcher({super.key});

  /// How long after the first frame the check starts, out of the way of the app's start.
  static const delay = Duration(seconds: 3);

  @override
  ConsumerState<UpdateWatcher> createState() => _UpdateWatcherState();
}

class _UpdateWatcherState extends ConsumerState<UpdateWatcher> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (ref.read(updatePlatformProvider).supported) {
      _timer = Timer(UpdateWatcher.delay, _check);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _check() async {
    final platform = ref.read(updatePlatformProvider);
    final checker = ref.read(updateCheckerProvider);
    final installed = await ref.read(installedVersionProvider.future);
    if (installed == null || !mounted) return;
    await platform.cleanUp(installed);
    final result = await checker.check(installed);
    if (result.status != UpdateStatus.available) return;
    // Not over a sheet or dialog the user is busy with: wait until home is on top.
    while (mounted && !(ModalRoute.of(context)?.isCurrent ?? true)) {
      await Future<void>.delayed(const Duration(seconds: 2));
    }
    if (mounted) unawaited(showUpdateCard(context, result.release!));
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// The ⋮ menu's "Check for updates": checks now, whatever the time of the last check;
/// shows the card when there's something newer, and otherwise says so in the snackbar.
Future<void> checkForUpdatesNow(BuildContext context, WidgetRef ref) async {
  final checker = ref.read(updateCheckerProvider);
  final snack = ref.read(snackProvider.notifier);
  final installed = await ref.read(installedVersionProvider.future);
  if (installed == null) return;
  final id = snack.show('Checking for updates…');
  final result = await checker.check(installed, force: true);
  if (!context.mounted) return;
  switch (result.status) {
    case UpdateStatus.available:
      snack.hide(id);
      unawaited(showUpdateCard(context, result.release!));
    case UpdateStatus.upToDate:
      snack.show("You're up to date: Tada ${installed.name} ✨");
    case UpdateStatus.failed:
      snack.show("Couldn't check for updates. Try again later.");
    case UpdateStatus.skipped:
      snack.hide(id);
  }
}

/// The installed version for the menu, "v0.1.2"; empty until known.
class InstalledVersionLabel extends ConsumerWidget {
  const InstalledVersionLabel({super.key, this.style});

  final TextStyle? style;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final version = ref.watch(installedVersionProvider).value;
    return Text(
      version == null ? '' : 'v${version.name}',
      key: const ValueKey('installed-version'),
      style: style,
    );
  }
}
