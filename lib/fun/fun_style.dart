import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'particles.dart';

/// The words of look B's celebrations: short, bubbly, with an emoji; never the same line
/// twice in a row.
class CelebrationCopy {
  const CelebrationCopy({
    this.done = const [
      'Yay! 🎉',
      'Boom! 💥',
      'Nailed it! 💅',
      'Woohoo! 🙌',
      'Pop! 🫧',
      'Sweet! 🍬',
      'Easy peasy 🍋',
      'Crushed it 💪',
    ],
    this.combo = const ['Double pop! ✌️', 'Triple! 🔥', '×4 Pop-a-lot 🫧'],
    this.comboTop = '×{n} Unstoppable 🚀',
    this.jackpot = 'JACKPOT! {creature}',
    this.cleared = const [
      'All done! 🎈',
      'List cleared! 🥳',
      'Nothing left! 🏝️',
    ],
    this.clearedLine = 'Treat yourself.',
  });

  /// One per ordinary tick.
  final List<String> done;

  /// The stickers of combo steps 2, 3, 4 ...
  final List<String> combo;

  /// ... and of every step after those; `{n}` is the step.
  final String comboTop;

  /// The jackpot's sticker; `{creature}` is the piñata's emoji.
  final String jackpot;

  /// The big line of a cleared list.
  final List<String> cleared;

  /// The smaller line under it.
  final String clearedLine;

  /// The sticker for combo [step] (2 or more).
  String comboLine(int step) => step - 2 < combo.length
      ? combo[math.max(step - 2, 0)]
      : comboTop.replaceAll('{n}', '$step');
}

/// How celebrations look, move and sound. The defaults are look B, "Pop": an emoji
/// fountain with candy blobs, stickers, a piñata jackpot and balloons for a cleared list.
///
/// The engine reads it from [celebrationStyleProvider] at every call, so a new style
/// applies at once.
class CelebrationStyle {
  const CelebrationStyle({
    this.fountainEmoji = const ['✨', '⭐', '💖', '🎉', '🫧', '💫'],
    this.fountain = const BurstSpec(
      count: 8,
      shapes: {ParticleShape.emoji: 1},
      direction: -math.pi / 2,
      spread: 110 * math.pi / 180,
      speed: (380.0, 700.0),
      gravity: 1400,
      drag: 0,
      spin: 2 * math.pi,
      life: (1.1, 1.4),
      size: (18.0, 26.0),
      fadeOut: 0.3,
      endScale: 1,
      popIn: 0.08,
      emitRadius: 0,
      flutter: 0,
    ),
    this.blobs = const BurstSpec(
      count: 18,
      shapes: {ParticleShape.blob: 3, ParticleShape.roundedSquare: 2},
      direction: -math.pi / 2,
      spread: 110 * math.pi / 180,
      speed: (380.0, 700.0),
      gravity: 1400,
      drag: 0,
      spin: 2 * math.pi,
      life: (1.1, 1.4),
      size: (6.0, 10.0),
      fadeOut: 0.3,
      endScale: 1,
      popIn: 0.08,
      emitRadius: 0,
      flutter: 0,
    ),
    this.comboBonus = 8,
    this.maxBlobs = 60,
    this.creatures = const ['🦄', '🐙', '🦖', '🍩', '🌈', '🐳'],
    this.pinataRain = const BurstSpec(
      count: 60,
      shapes: {ParticleShape.emoji: 1},
      direction: math.pi / 2,
      spread: 0.5,
      speed: (80.0, 300.0),
      gravity: 500,
      drag: 0,
      spin: 300 * math.pi / 180,
      life: (1.2, 1.5),
      size: (18.0, 28.0),
      fadeOut: 0.3,
      endScale: 1,
      popIn: 0.08,
      flutter: 0,
      delay: (0.0, 0.5),
    ),
    this.pinataBlobs = const BurstSpec(
      count: 40,
      shapes: {ParticleShape.blob: 3, ParticleShape.roundedSquare: 2},
      direction: math.pi / 2,
      spread: 2 * math.pi,
      speed: (60.0, 240.0),
      gravity: 600,
      drag: 0,
      spin: 2 * math.pi,
      life: (1.1, 1.4),
      size: (6.0, 10.0),
      fadeOut: 0.3,
      endScale: 1,
      popIn: 0.08,
      emitRadius: 4,
      flutter: 0,
    ),
    this.balloonPuff = const BurstSpec(
      count: 10,
      shapes: {ParticleShape.blob: 3, ParticleShape.roundedSquare: 2},
      direction: -math.pi / 2,
      spread: 2 * math.pi,
      speed: (80.0, 260.0),
      gravity: 500,
      drag: 0,
      spin: 2 * math.pi,
      life: (1.1, 1.4),
      size: (6.0, 10.0),
      fadeOut: 0.3,
      endScale: 1,
      popIn: 0.08,
      emitRadius: 6,
      flutter: 0,
    ),
    this.balloons = 9,
    this.stickers = true,
    this.comboWindow = const Duration(seconds: 3),
    this.maxComboStep = 8,
    this.jackpotChance = 0.05,
    this.jackpotMinGap = 7,
    this.jackpotGuaranteeBy = 30,
    this.copy = const CelebrationCopy(),
    this.volume = 1,
    this.calmVolume = 0.35,
    this.listClearedDelay = const Duration(milliseconds: 700),
    this.displayFont = 'Fredoka',
    this.bodyFont = 'Nunito',
    this.maxParticles = 140,
  });

  /// Look B, the default.
  static const CelebrationStyle pop = CelebrationStyle();

  /// The fountain's emoji; two more come from the list itself.
  final List<String> fountainEmoji;

  /// The fountain's 8 emoji and its candy blobs.
  final BurstSpec fountain, blobs;

  /// Extra blobs per combo step above 1, and the most blobs in one fountain.
  final int comboBonus, maxBlobs;

  /// The piñata's creatures, used in turn.
  final List<String> creatures;

  /// The jackpot's emoji rain and the blobs where the piñata bursts.
  final BurstSpec pinataRain, pinataBlobs;

  /// The puff of blobs where a balloon pops, and how many balloons a cleared list gets.
  final BurstSpec balloonPuff;
  final int balloons;

  /// A sticker with the line pops up by the task (the screens show only "Done" + Undo).
  final bool stickers;

  /// How soon a tick must follow the last to raise the combo, and its top step.
  final Duration comboWindow;
  final int maxComboStep;

  /// Jackpot odds per eligible tick, gap and guarantee (see `JackpotRoller`): 1 in 20,
  /// never twice within 8 ticks, guaranteed by the 30th.
  final double jackpotChance;
  final int jackpotMinGap, jackpotGuaranteeBy;

  /// The words.
  final CelebrationCopy copy;

  /// Sound volume, 0..1, normally and in calm mode (a soft pop; 0 would make calm silent).
  final double volume, calmVolume;

  /// The cleared-list moment starts this long after the last tick.
  final Duration listClearedDelay;

  /// Font families of stickers and big lines, and of small lines (system fallback).
  final String displayFont, bodyFont;

  /// The most live particles on screen.
  final int maxParticles;
}

/// The celebration style. Tests and the playground can override it.
final celebrationStyleProvider = Provider<CelebrationStyle>(
  (ref) => CelebrationStyle.pop,
);
