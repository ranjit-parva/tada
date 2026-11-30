import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:tada/app.dart';
import 'package:tada/data/data.dart';
import 'package:tada/fun/celebrations.dart';
import 'package:tada/state/providers.dart';
import 'package:tada/theme/looks.dart';
import 'package:tada/theme/tada_theme.dart';
import 'package:tada/update/app_version.dart';
import 'package:tada/update/release.dart';
import 'package:tada/update/update_card.dart';
import 'package:tada/update/update_check.dart';
import 'package:tada/update/updates.dart';

import 'fakes.dart';

void main() {
  final release = Release.fromGitHub(githubRelease())!;

  Future<void> pumpCard(
    WidgetTester tester,
    UpdateStep step, {
    double progress = 0,
    VoidCallback? onUpdate,
    VoidCallback? onLater,
  }) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTadaTheme(popLook, Brightness.light),
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: UpdateCard(
              release: release,
              step: step,
              progress: progress,
              onUpdate: onUpdate,
              onLater: onLater,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('UpdateCard', () {
    testWidgets('offers the new version with its notes, Update and Later', (
      tester,
    ) async {
      var updates = 0, laters = 0;
      await pumpCard(
        tester,
        UpdateStep.offer,
        onUpdate: () => updates++,
        onLater: () => laters++,
      );
      expect(find.text('✨ Tada 0.1.3 is here'), findsOneWidget);
      expect(
        find.text('Tada now updates itself.\n\n• One tap installs it'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('update-update')));
      await tester.tap(find.byKey(const ValueKey('update-later')));
      expect((updates, laters), (1, 1));
      expect(find.text('Update'), findsOneWidget);
      expect(find.text('Later'), findsOneWidget);
    });

    testWidgets('fills the ring while downloading, with only Cancel', (
      tester,
    ) async {
      await pumpCard(tester, UpdateStep.downloading, progress: 0.42);
      expect(find.text('42%'), findsOneWidget);
      expect(find.text('Downloading…'), findsOneWidget);
      expect(find.text('24 of 56 MB'), findsOneWidget);
      final ring = tester.widget<CircularProgressIndicator>(
        find.byKey(const ValueKey('update-progress')),
      );
      expect(ring.value, closeTo(0.42, 0.001));
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
    });

    testWidgets('explains the one-time "Allow from this source"', (
      tester,
    ) async {
      await pumpCard(tester, UpdateStep.allow);
      expect(find.byKey(const ValueKey('update-allow-help')), findsOneWidget);
      expect(find.text('Allow'), findsOneWidget);
    });
  });

  group('the flow in the app', () {
    late FakeUpdatePlatform phone;
    late MemoryUpdatePrefs prefs;

    Future<void> pumpApp(WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final clock = FakeClock(DateTime(2026, 11, 30, 9));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            clockProvider.overrideWithValue(clock),
            repositoryProvider.overrideWithValue(
              TadaRepository.inMemory(clock: clock),
            ),
            celebrationsProvider.overrideWithValue(const NoopCelebrations()),
            updatePlatformProvider.overrideWithValue(phone),
            updatePrefsProvider.overrideWithValue(prefs),
          ],
          child: const TadaApp(),
        ),
      );
      await tester.pumpAndSettle();
    }

    /// Lets the launch check run.
    Future<void> launchCheck(WidgetTester tester) async {
      await tester.pump(UpdateWatcher.delay);
      await tester.pumpAndSettle();
    }

    setUp(() {
      phone = FakeUpdatePlatform(
        installed: AppVersion.tryParse('0.1.2+3'),
        json: githubRelease(),
      );
      prefs = MemoryUpdatePrefs();
    });

    testWidgets('a newer release: card, download, allow once, installer', (
      tester,
    ) async {
      await pumpApp(tester);
      expect(find.text('✨ Tada 0.1.3 is here'), findsNothing);
      await launchCheck(tester);
      expect(find.text('✨ Tada 0.1.3 is here'), findsOneWidget);
      expect(phone.fetches, 1);

      await tester.tap(find.byKey(const ValueKey('update-update')));
      await tester.pump();
      phone.progress!(0.5);
      await tester.pumpAndSettle();
      expect(find.text('50%'), findsOneWidget);

      // Downloaded, but "Allow from this source" is still off: guide through it.
      phone.finish('/cache/updates/tada-0.1.3-build4.apk');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('update-allow-help')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('update-allow')));
      await tester.pumpAndSettle();
      expect(phone.settingsOpened, 1);
      expect(phone.installs, isEmpty);

      // Back from Settings with the switch on: straight to Android's installer.
      phone.allowed = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(phone.installs, ['/cache/updates/tada-0.1.3-build4.apk']);
      expect(find.text("Opening Android's installer"), findsOneWidget);

      // The installer was cancelled (Tada is still running): Install tries again.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Ready when you are'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('update-install')));
      await tester.pumpAndSettle();
      expect(phone.installs, hasLength(2));
    });

    testWidgets('Later closes the card; a cancelled download stops', (
      tester,
    ) async {
      await pumpApp(tester);
      await launchCheck(tester);
      await tester.tap(find.byKey(const ValueKey('update-update')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('update-later'))); // Cancel
      await tester.pumpAndSettle();
      expect(phone.cancel!.isCancelled, isTrue);
      expect(find.byKey(const ValueKey('update-card')), findsNothing);
    });

    testWidgets('a failed download says so once, quietly', (tester) async {
      phone.allowed = true;
      await pumpApp(tester);
      await launchCheck(tester);
      await tester.tap(find.byKey(const ValueKey('update-update')));
      await tester.pump();
      phone.fail();
      await tester.pumpAndSettle();
      expect(
        find.text(
          "Couldn't download the update. Tada will try again next time.",
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('update-ok')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('update-card')), findsNothing);
    });

    testWidgets('offline at launch: no card, no fuss', (tester) async {
      phone.error = Exception('offline');
      await pumpApp(tester);
      await launchCheck(tester);
      expect(find.byKey(const ValueKey('update-card')), findsNothing);
      expect(prefs.last, isNull);
    });

    testWidgets('checked today already: the launch check waits for tomorrow', (
      tester,
    ) async {
      prefs.last = DateTime.now().subtract(const Duration(hours: 2));
      await pumpApp(tester);
      await launchCheck(tester);
      expect(phone.fetches, 0);
    });

    testWidgets('the menu shows the version and checks now', (tester) async {
      phone.json = githubRelease(tag: 'v0.1.2', asset: 'tada-0.1.2-build3.apk');
      prefs.last = DateTime.now(); // the launch check stays quiet
      await pumpApp(tester);
      await launchCheck(tester);
      await tester.tap(find.byKey(const ValueKey('home-menu')));
      await tester.pumpAndSettle();
      expect(find.text('Check for updates'), findsOneWidget);
      expect(find.text('v0.1.2'), findsOneWidget);
      await tester.tap(find.text('Check for updates'));
      await tester.pumpAndSettle();
      expect(phone.fetches, 1);
      expect(find.text("You're up to date: Tada 0.1.2 ✨"), findsOneWidget);

      phone.json = githubRelease();
      await tester.tap(find.byKey(const ValueKey('home-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Check for updates'));
      await tester.pumpAndSettle();
      expect(find.text('✨ Tada 0.1.3 is here'), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
    });

    testWidgets('no updater (web, tests): no menu item, no check', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(const ProviderScope(child: TadaApp()));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('home-menu')));
      await tester.pumpAndSettle();
      expect(find.text('Check for updates'), findsNothing);
    });
  });
}
