import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tada/fun/celebrations.dart';
import 'package:tada/fun/fun_engine.dart';
import 'package:tada/fun/fun_haptics.dart';
import 'package:tada/fun/fun_layer.dart';
import 'package:tada/fun/fun_settings.dart';
import 'package:tada/fun/fun_sounds.dart';
import 'package:tada/fun/fun_style.dart';

class RecordingSounds extends FunSounds {
  final List<String> played = [];
  final List<double> volumes = [];

  @override
  void play(FunSound sound, {int step = 1, double volume = 1}) {
    played.add(sound == FunSound.chime ? 'chime$step' : sound.name);
    volumes.add(volume);
  }
}

class RecordingHaptics extends FunHaptics {
  final List<FunHaptic> played = [];

  @override
  void play(FunHaptic haptic) => played.add(haptic);
}

void main() {
  late RecordingSounds sounds;
  late RecordingHaptics haptics;
  late Duration now;
  late FunSettings settings;
  late CelebrationStyle style;
  late FunEngine engine;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    sounds = RecordingSounds();
    haptics = RecordingHaptics();
    now = Duration.zero;
    settings = const FunSettings();
    style = CelebrationStyle.neutral;
    engine = FunEngine(
      settings: () => settings,
      style: () => style,
      sounds: sounds,
      haptics: haptics,
      random: math.Random(1),
      clock: () => now,
    );
  });

  /// A screen with one button; returns its context.
  Future<BuildContext> pumpScreen(
    WidgetTester tester, {
    bool reduceMotion = false,
  }) async {
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(
          disableAnimations: reduceMotion,
          size: const Size(412, 915),
        ),
        child: const MaterialApp(
          home: Scaffold(body: Center(child: Text('Task'))),
        ),
      ),
    );
    return tester.element(find.text('Task'));
  }

  void complete(BuildContext context, {int doneToday = 2, int streakDays = 3}) {
    engine.taskCompleted(
      context,
      origin: const Offset(40, 120),
      color: const Color(0xFF6C5CFF),
      doneToday: doneToday,
      streakDays: streakDays,
    );
  }

  testWidgets(
    'a completion bursts on the overlay, sounds, buzzes and settles',
    (tester) async {
      final context = await pumpScreen(tester);
      complete(context);
      final layer = FunLayer.of(context)!;
      expect(layer.effectCount, greaterThan(0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(layer.particles.particles, isNotEmpty);
      expect(sounds.played, ['pop', 'chime1']);
      expect(haptics.played, [FunHaptic.light]);
      expect(engine.lastMessage, isNotNull);
      expect(style.copy.done, contains(engine.lastMessage));

      await tester.pumpAndSettle();
      expect(layer.isIdle, isTrue);
      expect(tester.binding.hasScheduledFrame, isFalse);
    },
  );

  testWidgets('quick completions make a combo with rising chimes', (
    tester,
  ) async {
    final context = await pumpScreen(tester);
    for (var i = 0; i < 3; i++) {
      complete(context);
      now += const Duration(milliseconds: 800);
    }
    expect(engine.lastMoment!.step, 3);
    expect(engine.lastMessage, startsWith('×3 · '));
    expect(sounds.played.where((s) => s.startsWith('chime')), [
      'chime1',
      'chime2',
      'chime3',
    ]);
    expect(haptics.played.last, FunHaptic.medium);
    await tester.pumpAndSettle();
  });

  testWidgets('a jackpot gets its own sound, bigger burst and a double buzz', (
    tester,
  ) async {
    final context = await pumpScreen(tester);
    engine.jackpot.forceNext();
    complete(context);
    expect(engine.lastMoment!.jackpot, isTrue);
    expect(sounds.played, contains('jackpot'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(FunLayer.of(context)!.particles.particles.length, greaterThan(90));
    await tester.pump(const Duration(milliseconds: 200));
    expect(haptics.played, [FunHaptic.heavy, FunHaptic.light]);
    await tester.pumpAndSettle();
  });

  testWidgets('a re-tick after an untick never rolls the jackpot', (
    tester,
  ) async {
    final context = await pumpScreen(tester);
    complete(context);
    engine.taskUncompleted(context, origin: const Offset(40, 120));
    expect(sounds.played.last, 'undo');
    engine.jackpot.forceNext();
    complete(context);
    expect(engine.lastMoment!.retick, isTrue);
    expect(engine.lastMoment!.jackpot, isFalse);
    complete(context);
    expect(engine.lastMoment!.jackpot, isTrue);
    await tester.pumpAndSettle();
  });

  testWidgets('the day\'s first completion celebrates the streak', (
    tester,
  ) async {
    final context = await pumpScreen(tester);
    complete(context, doneToday: 1, streakDays: 5);
    expect(engine.lastMessage, 'Day 5 in a row!');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(sounds.played, ['pop', 'chime1', 'streak']);
    await tester.pumpAndSettle();
  });

  testWidgets('calm mode: no particles, one soft sound', (tester) async {
    settings = const FunSettings(calm: true);
    final context = await pumpScreen(tester);
    complete(context);
    await tester.pump();
    final layer = FunLayer.of(context)!;
    expect(layer.isIdle, isTrue);
    expect(sounds.played, ['pop']);
    expect(sounds.volumes.single, style.calmVolume);
  });

  testWidgets('calm follows the platform until the user chooses', (
    tester,
  ) async {
    final context = await pumpScreen(tester, reduceMotion: true);
    complete(context);
    expect(FunLayer.of(context)!.isIdle, isTrue);

    settings = const FunSettings(calm: false);
    complete(context);
    expect(FunLayer.of(context)!.isIdle, isFalse);
    await tester.pumpAndSettle();
  });

  testWidgets('sound and haptics switches are respected', (tester) async {
    settings = const FunSettings(sound: false, haptics: false);
    final context = await pumpScreen(tester);
    complete(context);
    engine.checkPressed(context, origin: Offset.zero);
    engine.listCleared(
      context,
      listName: 'Work',
      color: const Color(0xFF2E9BFF),
    );
    await tester.pumpAndSettle();
    expect(sounds.volumes.every((v) => v == 0), isTrue);
    expect(haptics.played, isEmpty);
  });

  testWidgets('a cleared list shows its moment after a beat', (tester) async {
    final context = await pumpScreen(tester);
    engine.listCleared(
      context,
      listName: 'Groceries',
      color: const Color(0xFFFF9500),
    );
    expect(engine.lastMessage, startsWith('All clear.'));
    expect(sounds.played, isEmpty);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    expect(sounds.played, ['cleared']);
    await tester.pump(const Duration(milliseconds: 300));
    expect(haptics.played, [
      FunHaptic.light,
      FunHaptic.light,
      FunHaptic.medium,
    ]);
    expect(FunLayer.of(context)!.particles.particles, isNotEmpty);
    await tester.pumpAndSettle();
    expect(FunLayer.of(context)!.isIdle, isTrue);
  });

  testWidgets('without an overlay it still sounds and never throws', (
    tester,
  ) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Text('Bare'),
      ),
    );
    final context = tester.element(find.text('Bare'));
    expect(() => complete(context), returnsNormally);
    expect(
      () => engine.listCleared(
        context,
        listName: 'X',
        color: const Color(0xFF000000),
      ),
      returnsNormally,
    );
    expect(sounds.played, containsAll(['pop', 'cleared']));
  });

  testWidgets('a failing style is reported in debug, never thrown', (
    tester,
  ) async {
    style = CelebrationStyle(
      palette: (base, brightness) => throw StateError('boom'),
    );
    final context = await pumpScreen(tester);
    expect(() => complete(context), returnsNormally);
    expect(tester.takeException(), isA<StateError>());
  });

  testWidgets(
    'celebrationsProvider serves the engine, wired to the providers',
    (tester) async {
      final container = ProviderContainer(
        overrides: [
          funSoundsProvider.overrideWithValue(sounds),
          funHapticsProvider.overrideWithValue(haptics),
        ],
      );
      addTearDown(container.dispose);
      final celebrations = container.read(celebrationsProvider);
      expect(celebrations, isA<FunEngine>());

      final context = await pumpScreen(tester);
      await container.read(funSettingsProvider.notifier).setSound(false);
      celebrations.taskCompleted(
        context,
        origin: Offset.zero,
        color: const Color(0xFF12C98A),
        doneToday: 3,
        streakDays: 1,
      );
      expect(sounds.volumes.every((v) => v == 0), isTrue);
      expect(haptics.played, [FunHaptic.light]);
      await tester.pumpAndSettle();
    },
  );
}
