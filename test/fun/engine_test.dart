import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tada/fun/celebrations.dart';
import 'package:tada/fun/combo.dart';
import 'package:tada/fun/fun_engine.dart';
import 'package:tada/fun/fun_haptics.dart';
import 'package:tada/fun/fun_layer.dart';
import 'package:tada/fun/fun_settings.dart';
import 'package:tada/fun/fun_sounds.dart';
import 'package:tada/fun/fun_style.dart';
import 'package:tada/fun/particles.dart';

class RecordingSounds extends FunSounds {
  final List<String> played = [];
  final List<double> volumes = [];

  @override
  void play(FunSound sound, {int step = 1, double volume = 1}) {
    played.add(sound == FunSound.pop ? 'pop$step' : sound.name);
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
  late List<int> steps;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    sounds = RecordingSounds();
    haptics = RecordingHaptics();
    now = Duration.zero;
    settings = const FunSettings();
    style = CelebrationStyle.pop;
    steps = [];
    engine = FunEngine(
      settings: () => settings,
      style: () => style,
      sounds: sounds,
      haptics: haptics,
      random: math.Random(1),
      clock: () => now,
      onComboStep: steps.add,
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

  testWidgets('a tick: pop, fountain and sticker, then it settles', (
    tester,
  ) async {
    final context = await pumpScreen(tester);
    engine.checkPressed(context, origin: const Offset(40, 120));
    expect(sounds.played, ['squish']);
    expect(haptics.played, [FunHaptic.light]);

    engine.taskCompletedWithEmoji(
      context,
      origin: const Offset(40, 120),
      color: const Color(0xFF7C5CFF),
      emoji: '🏡',
      doneToday: 2,
      streakDays: 3,
    );
    final layer = FunLayer.of(context)!;
    expect(layer.effectCount, greaterThan(0));
    expect(sounds.played, ['squish', 'pop1']);
    expect(haptics.played, [FunHaptic.light, FunHaptic.medium]);
    expect(style.copy.done, contains(engine.lastMessage));
    expect(steps, [1]);

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final particles = layer.particles.particles;
    // 8 emoji (two of them the list's) and 18 candy blobs.
    expect(
      particles.where((p) => p.shape == ParticleShape.emoji),
      hasLength(8),
    );
    expect(
      particles.where((p) => p.shape != ParticleShape.emoji),
      hasLength(18),
    );

    await tester.pumpAndSettle();
    expect(layer.isIdle, isTrue);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('quick ticks: rising pops and level-up stickers', (tester) async {
    final context = await pumpScreen(tester);
    final lines = <String?>[];
    for (var i = 0; i < 5; i++) {
      complete(context);
      lines.add(engine.lastMessage);
      now += const Duration(milliseconds: 800);
    }
    expect(steps, [1, 2, 3, 4, 5]);
    expect(lines.skip(1), [
      'Double pop! ✌️',
      'Triple! 🔥',
      '×4 Pop-a-lot 🫧',
      '×5 Unstoppable 🚀',
    ]);
    expect(sounds.played, ['pop1', 'pop2', 'pop3', 'pop4', 'pop5']);

    now += const Duration(seconds: 5);
    complete(context);
    expect(steps.last, 1);
    await tester.pumpAndSettle();
  });

  testWidgets('blobs grow by 8 per combo step under the cap', (tester) async {
    final context = await pumpScreen(tester);
    for (var i = 0; i < 8; i++) {
      complete(context);
      now += const Duration(milliseconds: 300);
    }
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    final layer = FunLayer.of(context)!;
    expect(layer.particles.particles.length, lessThanOrEqualTo(140));
    expect(layer.particles.particles.length, greaterThan(60));
    await tester.pumpAndSettle();
  });

  testWidgets('the piñata: toy piano, a creature, then a sparkling burst', (
    tester,
  ) async {
    final context = await pumpScreen(tester);
    engine.jackpot.forceNext();
    complete(context);
    expect(engine.lastMoment!.jackpot, isTrue);
    expect(engine.lastMessage, 'JACKPOT! 🦄');
    expect(sounds.played, ['pop1', 'pinata']);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 160));
    expect(haptics.played, [FunHaptic.heavy, FunHaptic.light]);
    expect(sounds.played, isNot(contains('sparkle')));
    for (var i = 0; i < 14; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(sounds.played.last, 'sparkle');
    expect(FunLayer.of(context)!.particles.particles.length, greaterThan(60));
    await tester.pumpAndSettle();

    // The next jackpot brings the next creature.
    engine.jackpot.forceNext();
    complete(context);
    expect(engine.lastMessage, 'JACKPOT! 🐙');
    await tester.pumpAndSettle();
  });

  testWidgets('a re-tick after an untick never rolls the jackpot', (
    tester,
  ) async {
    final context = await pumpScreen(tester);
    complete(context);
    engine.taskUncompleted(context, origin: const Offset(40, 120));
    expect(sounds.played.last, 'undo');
    expect(steps, [1, 0]);
    engine.jackpot.forceNext();
    complete(context);
    expect(engine.lastMoment!.retick, isTrue);
    expect(engine.lastMoment!.jackpot, isFalse);
    complete(context);
    expect(engine.lastMoment!.jackpot, isTrue);
    await tester.pumpAndSettle();
  });

  testWidgets('the day\'s first tick lights the streak', (tester) async {
    final context = await pumpScreen(tester);
    complete(context, doneToday: 1, streakDays: 5);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(sounds.played, ['pop1', 'streak']);
    await tester.pumpAndSettle();
  });

  testWidgets(
    'calm mode is gentle: a soft pop and a small sticker, no particles',
    (tester) async {
      settings = const FunSettings(calm: true);
      final context = await pumpScreen(tester);
      engine.checkPressed(context, origin: Offset.zero);
      complete(context);
      engine.listCleared(
        context,
        listName: 'Work',
        color: const Color(0xFF3DA5FF),
      );
      final layer = FunLayer.of(context)!;
      // The sticker, and the cleared words (no balloons).
      expect(layer.effectCount, 2);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(layer.particles.particles, isEmpty);
      // No squish; one soft pop at the calm volume, without the combo's climb.
      expect(sounds.played, ['pop1']);
      expect(sounds.volumes, [style.calmVolume]);
      await tester.pumpAndSettle();
      expect(layer.isIdle, isTrue);
    },
  );

  testWidgets('calm follows the platform until the user chooses', (
    tester,
  ) async {
    final context = await pumpScreen(tester, reduceMotion: true);
    final layer = FunLayer.of(context)!;
    complete(context);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(layer.particles.particles, isEmpty);

    settings = const FunSettings(calm: false);
    complete(context);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(layer.particles.particles, isNotEmpty);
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
      color: const Color(0xFF3DA5FF),
    );
    await tester.pumpAndSettle();
    expect(sounds.played, isEmpty);
    expect(haptics.played, isEmpty);
  });

  testWidgets('a cleared list lets the balloons go', (tester) async {
    final context = await pumpScreen(tester);
    engine.listCleared(
      context,
      listName: 'Groceries',
      color: const Color(0xFFFF8A3D),
    );
    expect(
      style.copy.cleared.map((t) => '$t Treat yourself.'),
      contains(engine.lastMessage),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(sounds.played, isEmpty);
    await tester.pump(const Duration(milliseconds: 150));
    expect(sounds.played, ['toot']);

    // Every balloon pops within 0.7 + 8 * 0.09 + 2.2 s, on a pentatonic step.
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final pops = sounds.played.where((s) => s.startsWith('pop')).toList();
    expect(pops, hasLength(9));
    expect(
      pops.toSet().difference({'pop1', 'pop2', 'pop3', 'pop5', 'pop6', 'pop8'}),
      isEmpty,
    );
    expect(haptics.played, List.filled(5, FunHaptic.light));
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
    expect(sounds.played, ['pop1']);
  });

  testWidgets('odd styles never throw', (tester) async {
    style = const CelebrationStyle(creatures: []);
    final context = await pumpScreen(tester);
    engine.jackpot.forceNext();
    expect(() => complete(context), returnsNormally);
    await tester.pumpAndSettle();
    style = const CelebrationStyle(copy: CelebrationCopy(done: []));
    expect(() => complete(context), returnsNormally);
    await tester.pumpAndSettle();
  });

  testWidgets('a fake overriding only taskCompleted hears the emoji call', (
    tester,
  ) async {
    final fake = _FakeCelebrations();
    final context = await pumpScreen(tester);
    fake.taskCompletedWithEmoji(
      context,
      origin: Offset.zero,
      color: const Color(0xFF19C9A0),
      emoji: '💪',
      doneToday: 1,
      streakDays: 1,
    );
    expect(fake.calls, ['completed 1 1']);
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
        color: const Color(0xFF19C9A0),
        doneToday: 3,
        streakDays: 1,
      );
      expect(sounds.played, isEmpty);
      expect(haptics.played, [FunHaptic.medium]);
      expect(container.read(comboStepProvider), 1);
      await tester.pumpAndSettle();
    },
  );
}

class _FakeCelebrations extends NoopCelebrations {
  final List<String> calls = [];

  @override
  void taskCompleted(
    BuildContext context, {
    required Offset origin,
    required Color color,
    required int doneToday,
    required int streakDays,
  }) => calls.add('completed $doneToday $streakDays');
}
