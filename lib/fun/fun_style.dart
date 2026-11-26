import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'particles.dart';

/// Builds a burst's colours from the list's colour; repeat a colour to weight it.
typedef PaletteBuilder = List<Color> Function(
  Color base,
  Brightness brightness,
);

/// Neutral confetti colours from the list's colour: the colour itself (40%), its two hue
/// neighbours (30%), a warm gold (15%) and a light sparkle (15%, a tint on light pages so
/// it never vanishes into white).
List<Color> neutralPalette(Color base, Brightness brightness) {
  final hsl = HSLColor.fromColor(base);
  Color shifted(double degrees) => hsl
      .withHue((hsl.hue + degrees) % 360)
      .withSaturation(math.max(hsl.saturation, 0.55))
      .toColor();
  final sparkle = brightness == Brightness.dark
      ? const Color(0xFFFFFFFF)
      : Color.lerp(base, const Color(0xFFFFFFFF), 0.45)!;
  const gold = Color(0xFFFFC93C);
  return [
    base, base, base, base, base, base, base, base, //
    shifted(-30),
    shifted(-30),
    shifted(-30),
    shifted(32),
    shifted(32),
    shifted(32),
    gold, gold, gold, sparkle, sparkle, sparkle,
  ];
}

/// Every hue at once, for the jackpot.
List<Color> rainbowPalette(Color base, Brightness brightness) => const [
  Color(0xFFFF5A47),
  Color(0xFFFF9500),
  Color(0xFFFFC800),
  Color(0xFF12C98A),
  Color(0xFF2E9BFF),
  Color(0xFF6C5CFF),
  Color(0xFFC24DFF),
  Color(0xFFFF4F9A),
];

/// The words of the celebrations. Short, warm, never the same line twice in a row.
class CelebrationCopy {
  const CelebrationCopy({
    this.done = const [
      'Done!',
      'Nice.',
      'One less.',
      'Lighter already.',
      'Handled.',
      'Crossed off.',
      'Boom.',
      'Nailed it.',
      'Off the list.',
      'Look at you go.',
      'That felt good.',
      'Onward!',
    ],
    this.combo = const [
      'Two in a row!',
      'On a roll!',
      'Unstoppable!',
      'Okay, wow.',
      'On fire!',
      'Can\'t stop now!',
      'Combo master!',
    ],
    this.jackpot = const [
      'Jackpot!',
      'Legendary!',
      'Rare one. Savour it.',
      'Whoa, a big one!',
    ],
    this.firstOfDay = const [
      'First one today!',
      'And you\'re off!',
      'Great start.',
    ],
    this.streak = 'Day {n} in a row!',
    this.clearedTitle = 'All clear.',
    this.cleared = const [
      'Clean slate.',
      'Nothing left. Enjoy it.',
      'List conquered.',
      'Go treat yourself.',
    ],
  });

  /// One per ordinary completion.
  final List<String> done;

  /// One per combo step, from x2 up; the last repeats beyond.
  final List<String> combo;

  /// One per jackpot.
  final List<String> jackpot;

  /// The day's first completion.
  final List<String> firstOfDay;

  /// The day's first completion on a streak of 2 or more days; `{n}` is the day count.
  final String streak;

  /// The big line when a list is cleared.
  final String clearedTitle;

  /// The smaller line under [clearedTitle].
  final List<String> cleared;

  /// The combo line for [step] (2 or more).
  String comboLine(int step) => combo[(step - 2).clamp(0, combo.length - 1)];
}

/// How celebrations look, move and sound: the knobs phase 2 tunes to the picked look.
///
/// The engine reads it from [celebrationStyleProvider] at every call, so a new style
/// applies at once. The defaults are neutral: confetti in the list's colours.
class CelebrationStyle {
  const CelebrationStyle({
    this.check = const BurstSpec(),
    this.comboBonus = 5,
    this.maxBurst = 64,
    this.jackpot = const BurstSpec(
      count: 90,
      speed: (260.0, 760.0),
      life: (0.9, 1.5),
      size: (8.0, 12.0),
      drag: 2.1,
    ),
    this.jackpotEcho = const BurstSpec(
      count: 36,
      shapes: {
        ParticleShape.star: 2,
        ParticleShape.spark: 3,
        ParticleShape.dot: 1,
      },
      speed: (160.0, 420.0),
      life: (0.7, 1.1),
    ),
    this.twinkles = const BurstSpec(
      count: 12,
      shapes: {ParticleShape.star: 1},
      speed: (0.0, 20.0),
      gravity: 0,
      spin: 2,
      life: (0.7, 1.0),
      size: (10.0, 16.0),
      twinkle: true,
    ),
    this.fireworks = const BurstSpec(
      count: 36,
      shapes: {
        ParticleShape.spark: 3,
        ParticleShape.confetti: 3,
        ParticleShape.dot: 2,
        ParticleShape.star: 1,
      },
      speed: (180.0, 520.0),
      gravity: 520,
      life: (0.9, 1.4),
    ),
    this.palette = neutralPalette,
    this.jackpotPalette = rainbowPalette,
    this.shockwave = true,
    this.floatingMessage = true,
    this.comboBadgeColor = const Color(0xFFFFC93C),
    this.comboWindow = const Duration(seconds: 3),
    this.maxComboStep = 8,
    this.jackpotChance = 1 / 15,
    this.jackpotMinGap = 8,
    this.jackpotGuaranteeBy = 30,
    this.copy = const CelebrationCopy(),
    this.volume = 0.9,
    this.calmVolume = 0.35,
    this.listClearedDelay = const Duration(milliseconds: 650),
    this.listClearedHold = const Duration(milliseconds: 1900),
    this.maxParticles = 140,
  });

  /// The neutral default.
  static const CelebrationStyle neutral = CelebrationStyle();

  /// The burst of an ordinary completion.
  final BurstSpec check;

  /// Extra particles per combo step above 1.
  final int comboBonus;

  /// The most particles one completion may launch, combo included.
  final int maxBurst;

  /// The jackpot's main burst, its echo 180 ms later, and the stars across the screen.
  final BurstSpec jackpot, jackpotEcho, twinkles;

  /// Each of the three bursts when a list is cleared.
  final BurstSpec fireworks;

  /// Colours from the list's colour, for ordinary bursts and the cleared list.
  final PaletteBuilder palette;

  /// Colours for the jackpot.
  final PaletteBuilder jackpotPalette;

  /// A ring that expands from the check box.
  final bool shockwave;

  /// The micro-copy floats up from the check box in a pill (turn off if the screens show
  /// [Celebrations.lastMessage] in their snackbar instead).
  final bool floatingMessage;

  /// The badge with a combo's "x3".
  final Color comboBadgeColor;

  /// How soon a completion must follow the last to raise the combo, and its top step.
  final Duration comboWindow;
  final int maxComboStep;

  /// Jackpot odds per eligible completion, gap and guarantee (see [JackpotRoller]).
  final double jackpotChance;
  final int jackpotMinGap, jackpotGuaranteeBy;

  /// The words.
  final CelebrationCopy copy;

  /// Sound volume, 0..1, normally and in calm mode (0 mutes calm mode).
  final double volume, calmVolume;

  /// The cleared-list moment starts this long after the last completion and holds this long.
  final Duration listClearedDelay, listClearedHold;

  /// The most live particles on screen.
  final int maxParticles;
}

/// The celebration style. Phase 2 sets the picked look's; tests and the playground can
/// override it.
final celebrationStyleProvider = Provider<CelebrationStyle>(
  (ref) => CelebrationStyle.neutral,
);
