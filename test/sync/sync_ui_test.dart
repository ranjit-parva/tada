import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tada/app.dart';
import 'package:tada/data/clock.dart';
import 'package:tada/fun/celebrations.dart';
import 'package:tada/state/providers.dart';
import 'package:tada/sync/sync_controller.dart';
import 'package:tada/sync/sync_providers.dart';

import '../ui/harness.dart' show RecordingCelebrations, testNow;
import 'fakes.dart';

Future<void> pumpApp(WidgetTester tester, Device? device) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        clockProvider.overrideWithValue(FakeClock(testNow)),
        if (device != null) ...[
          repositoryProvider.overrideWithValue(device.repo),
          syncControllerProvider.overrideWithValue(device.sync),
        ],
        celebrationsProvider.overrideWithValue(RecordingCelebrations()),
      ],
      child: const TadaApp(),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> openSyncSheet(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('home-menu')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('menu-sync')));
  await tester.pumpAndSettle();
}

void main() {
  late Device device;

  setUp(() {
    device = Device(FakeFirebaseFirestore(), now: testNow);
  });

  tearDown(() => device.close());

  testWidgets('a build without sync shows no sign of it', (tester) async {
    await pumpApp(tester, null);
    expect(find.byKey(const ValueKey('sync-hint')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('home-menu')));
    await tester.pumpAndSettle();
    expect(find.text('Sync with Google'), findsNothing);
  });

  testWidgets('⋮ › Sync with Google: the card, sign in, the account, sign out', (tester) async {
    await device.firstRun();
    await device.start();
    await pumpApp(tester, device);

    await openSyncSheet(tester);
    expect(find.text('☁️ Sync with Google'), findsOneWidget);
    expect(find.text('The same lists on your phone and your Mac.'), findsOneWidget);
    expect(find.byKey(const ValueKey('sync-explainer')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('sync-sign-in-with-google')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(device.phase, SyncPhase.on);
    expect(find.text('☁️ Synced with Google'), findsOneWidget);
    expect(find.text('Ranjit'), findsOneWidget);
    expect(find.text('ranjit@example.com'), findsOneWidget);
    expect(find.byKey(const ValueKey('sync-health')), findsOneWidget);

    // Sign out asks first.
    await tester.tap(find.byKey(const ValueKey('sync-sign-out')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('sync-signout-help')), findsOneWidget);
    expect(device.phase, SyncPhase.on);
    await tester.tap(find.byKey(const ValueKey('sync-sign-out')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(device.phase, SyncPhase.off);
    expect(find.text('☁️ Sync with Google'), findsOneWidget);
  });

  testWidgets('the menu row says when sync is on', (tester) async {
    await device.firstRun();
    await device.start();
    await device.sync.signIn();
    await pumpApp(tester, device);
    await tester.tap(find.byKey(const ValueKey('home-menu')));
    await tester.pumpAndSettle();
    final label = tester.widget<Text>(find.byKey(const ValueKey('sync-menu-label')));
    expect(label.data, isIn(['On', 'Offline']));
  });

  testWidgets('the home hint shows once: dismissed, it stays gone', (tester) async {
    await device.firstRun();
    await device.start();
    await pumpApp(tester, device);
    expect(find.byKey(const ValueKey('sync-hint')), findsOneWidget);
    expect(find.text('Your lists on your phone and Mac'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('sync-hint-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('sync-hint')), findsNothing);
    expect(device.prefs.prefs.hintDone, isTrue);
    expect(device.prefs.values['sync.hintDone'], isTrue);

    // The next start doesn't bring it back.
    await device.close();
    await device.start();
    await pumpApp(tester, device);
    expect(find.byKey(const ValueKey('sync-hint')), findsNothing);
  });

  testWidgets('tapping the hint opens the card', (tester) async {
    await device.firstRun();
    await device.start();
    await pumpApp(tester, device);
    await tester.tap(find.text('Your lists on your phone and Mac'));
    await tester.pumpAndSettle();
    expect(find.text('☁️ Sync with Google'), findsOneWidget);
    expect(find.byKey(const ValueKey('sync-hint')), findsNothing);
  });
}
