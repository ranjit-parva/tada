import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Theme;

import 'package:tada/theme/tada_theme.dart' show TadaTheme;

import 'calm.dart';
import 'celebrations.dart';
import 'combo.dart';
import 'copy_deck.dart';
import 'fun_haptics.dart';
import 'fun_layer.dart';
import 'fun_settings.dart';
import 'fun_sounds.dart';
import 'fun_style.dart';
import 'fun_paint.dart';
import 'jackpot.dart';
import 'particles.dart';

/// What one completion turned out to be (for tests, the playground and the screens).
@immutable
class CompletionMoment {
  const CompletionMoment({
    required this.step,
    required this.jackpot,
    required this.firstOfDay,
    required this.retick,
    required this.line,
    required this.message,
  });

  /// The combo step: 1 alone, 2 for x2, up to the style's top step.
  final int step;

  /// Whether it was a jackpot.
  final bool jackpot;

  /// The day's first completion.
  final bool firstOfDay;

  /// A task ticked again soon after an untick (never rolls the jackpot).
  final bool retick;

  /// The sticker's line ("Yay! 🎉", "Triple! 🔥").
  final String line;

  /// The same line, kept for screens that show it elsewhere.
  final String message;
}

/// The celebration engine, look B ("Pop"): squish and pop, an emoji fountain with candy
/// blobs, stickers, combos, a piñata jackpot and balloons for a cleared list, with sounds
/// and haptics.
///
/// Every call is fire and forget: it reads what it needs from `context` at once, schedules
/// effects on the [FunLayer] above the app, and returns. Nothing throws; a failure is
/// reported in debug builds and swallowed in release.
class FunEngine extends Celebrations {
  /// Settings and style are read at every call, so changes apply at once. Pass a seeded
  /// [random] and a fake [clock] for repeatable tests. [onComboStep] hears every change of
  /// the combo step (the provider wires it to `comboStepProvider`).
  FunEngine({
    FunSettings Function()? settings,
    CelebrationStyle Function()? style,
    FunSounds? sounds,
    FunHaptics? haptics,
    math.Random? random,
    Duration Function()? clock,
    this.onComboStep,
  }) : _settings = settings ?? (() => const FunSettings()),
       _style = style ?? (() => CelebrationStyle.pop),
       sounds = sounds ?? SilentFunSounds(),
       haptics = haptics ?? const PlatformFunHaptics(),
       _random = random ?? math.Random(),
       combo = ComboTracker(clock: clock),
       jackpot = JackpotRoller(random: random) {
    this.sounds.preload();
    _prime(_style());
  }

  final FunSettings Function() _settings;
  final CelebrationStyle Function() _style;
  final math.Random _random;

  /// Plays the sounds.
  final FunSounds sounds;

  /// Buzzes.
  final FunHaptics haptics;

  /// Tracks quick ticks.
  final ComboTracker combo;

  /// Rolls for jackpots; `jackpot.forceNext()` makes the next tick one.
  final JackpotRoller jackpot;

  /// Hears the combo step after every tick and untick.
  final void Function(int step)? onComboStep;

  final Map<List<String>, CopyDeck> _decks = {};
  int _reticks = 0;
  int _creature = 0;
  String? _lastMessage;
  CompletionMoment? _lastMoment;

  /// What the last tick turned out to be.
  CompletionMoment? get lastMoment => _lastMoment;

  @override
  String? get lastMessage => _lastMessage;

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _stickerInk = Color(0xFF2A2140);

  /// Warms up the emoji font for every emoji the style can show.
  static void _prime(CelebrationStyle style) => EmojiCache.prime([
    ...style.fountainEmoji,
    ...style.creatures,
    ...style.copy.done,
    ...style.copy.combo,
    style.copy.comboTop,
    ...style.copy.cleared,
  ]);

  String _draw(List<String> lines) => lines.isEmpty
      ? ''
      : (_decks[lines] ??= CopyDeck(lines, random: _random)).next();

  T _pick<T>(List<T> items) => items[_random.nextInt(items.length)];

  void _guard(String what, VoidCallback body) {
    try {
      body();
    } catch (error, stack) {
      assert(() {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stack,
            library: 'tada fun engine',
            context: ErrorDescription('while celebrating ($what)'),
          ),
        );
        return true;
      }());
    }
  }

  double _volume(FunSettings settings, CelebrationStyle style, bool calm) =>
      settings.sound ? (calm ? style.calmVolume : style.volume) : 0;

  void _play(FunSound sound, double volume, {int step = 1}) {
    if (volume > 0) sounds.play(sound, step: step, volume: volume);
  }

  /// Runs [action] after [delay] on [layer]'s clock, or at once without a layer.
  void _later(FunLayer? layer, Duration delay, VoidCallback action) {
    if (layer == null || delay == Duration.zero) {
      action();
    } else {
      layer.after(delay, action);
    }
  }

  TextStyle _font(BuildContext context, String family) {
    final base = DefaultTextStyle.of(context).style;
    return base.copyWith(
      fontFamily: family,
      fontFamilyFallback: [
        if (base.fontFamily != null && base.fontFamily != family)
          base.fontFamily!,
        ...?base.fontFamilyFallback,
      ],
      decoration: TextDecoration.none,
      letterSpacing: 0,
    );
  }

  @override
  void checkPressed(BuildContext context, {required Offset origin}) {
    _guard('checkPressed', () {
      final settings = _settings();
      final calm = resolveCalm(context, settings.calm);
      sounds.preload();
      if (!calm) _play(FunSound.squish, _volume(settings, _style(), calm));
      if (settings.haptics) haptics.play(FunHaptic.light);
    });
  }

  @override
  void taskCompleted(
    BuildContext context, {
    required Offset origin,
    required Color color,
    required int doneToday,
    required int streakDays,
  }) => _complete(context, origin, color, null, doneToday, streakDays);

  @override
  void taskCompletedWithEmoji(
    BuildContext context, {
    required Offset origin,
    required Color color,
    required String emoji,
    required int doneToday,
    required int streakDays,
  }) => _complete(context, origin, color, emoji, doneToday, streakDays);

  void _complete(
    BuildContext context,
    Offset origin,
    Color color,
    String? emoji,
    int doneToday,
    int streakDays,
  ) {
    _guard('taskCompleted', () {
      final settings = _settings();
      final style = _style();
      final calm = resolveCalm(context, settings.calm);
      _prime(style);

      final retick = _reticks > 0;
      if (retick) _reticks--;
      combo
        ..window = style.comboWindow
        ..maxStep = style.maxComboStep;
      final step = combo.hit();
      onComboStep?.call(step);
      jackpot
        ..chance = style.jackpotChance
        ..minGap = style.jackpotMinGap
        ..guaranteeBy = style.jackpotGuaranteeBy;
      final isJackpot = !retick && jackpot.roll();
      final firstOfDay = doneToday == 1 && !retick;
      final creature = isJackpot && style.creatures.isNotEmpty
          ? style.creatures[_creature++ % style.creatures.length]
          : '';

      final copy = style.copy;
      final String line;
      if (isJackpot) {
        line = copy.jackpot.replaceAll('{creature}', creature).trim();
      } else if (step >= 2) {
        line = copy.comboLine(step);
      } else {
        line = _draw(copy.done);
      }
      _lastMessage = line;
      _lastMoment = CompletionMoment(
        step: step,
        jackpot: isJackpot,
        firstOfDay: firstOfDay,
        retick: retick,
        line: line,
        message: line,
      );

      final layer = FunLayer.of(context);
      final volume = _volume(settings, style, calm);
      if (layer != null && calm) {
        // Calm is gentle, not silent: the check fills and strikes as usual (the widgets'
        // calm timing), a soft pop plays, and a small sticker says the line. No particles.
        _drawCalmSticker(context, layer, style, origin, color, line);
      } else if (layer != null) {
        _drawTick(
          context,
          layer,
          style,
          origin,
          color,
          emoji == null || emoji.isEmpty ? null : emoji,
          step,
          line,
          creature,
          volume,
        );
      }

      _play(FunSound.pop, volume, step: calm ? 1 : step);
      if (isJackpot && !calm) _play(FunSound.pinata, volume);
      if (firstOfDay && streakDays >= 1 && !calm) {
        _later(layer, const Duration(milliseconds: 160), () {
          _play(FunSound.streak, volume);
        });
      }
      if (settings.haptics) {
        if (isJackpot && !calm) {
          haptics.play(FunHaptic.heavy);
          _later(layer, const Duration(milliseconds: 150), () {
            haptics.play(FunHaptic.light);
          });
        } else {
          haptics.play(calm ? FunHaptic.light : FunHaptic.medium);
        }
      }
    });
  }

  void _drawTick(
    BuildContext context,
    FunLayer layer,
    CelebrationStyle style,
    Offset origin,
    Color color,
    String? emoji,
    int step,
    String line,
    String creature,
    double volume,
  ) {
    final at = layer.toLocal(origin);
    final size = layer.size;
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1;
    final textScaler =
        MediaQuery.maybeTextScalerOf(context) ?? TextScaler.noScaling;
    final paint = FunPaint.of(context, color);
    layer.particles.maxParticles = style.maxParticles;

    // The fountain, 30 ms in: two of the list's own emoji and the rest from the set, with
    // candy blobs in the list colour, its light shade and two candy complements.
    const fountainAt = Duration(milliseconds: 30);
    final fountain = style.fountain;
    final own = emoji == null ? 0 : 2;
    if (own > 0) {
      layer.add(
        BurstEffect(
          fountain.copyWith(count: own, emoji: [emoji!]),
          origin: at,
          palette: const [_white],
          devicePixelRatio: dpr,
        ),
        delay: fountainAt,
      );
    }
    layer
      ..add(
        BurstEffect(
          fountain.copyWith(
            count: math.max(fountain.count - own, 0),
            emoji: style.fountainEmoji,
          ),
          origin: at,
          palette: const [_white],
          devicePixelRatio: dpr,
        ),
        delay: fountainAt,
      )
      ..add(
        BurstEffect(
          style.blobs,
          origin: at,
          palette: [
            paint.base,
            paint.light,
            _pick(paint.others),
            _pick(paint.others),
          ],
          count: math.min(
            style.maxBlobs,
            style.blobs.count + style.comboBonus * (step - 1),
          ),
          devicePixelRatio: dpr,
        ),
        delay: fountainAt,
      );

    final stickerStyle = _font(context, style.displayFont).copyWith(
      fontSize: 18,
      height: 24 / 18,
      fontWeight: FontWeight.w600,
      color: _stickerInk,
    );
    final bounds = (Offset.zero & size).deflate(8);
    if (creature.isEmpty) {
      // The sticker pops up by the right end of the task's card, 180 ms in.
      if (style.stickers && line.isNotEmpty) {
        layer.add(
          StickerEffect(
            text: line,
            anchor: Offset(size.width - 162, at.dy),
            border: paint.base,
            style: stickerStyle,
            bounds: bounds,
            textScaler: textScaler,
          ),
          delay: const Duration(milliseconds: 180),
        );
      }
      return;
    }

    // The piñata: the creature bounces up to the middle, wiggles and bursts at 1.45 s into
    // a rain of emoji from the top and blobs from where it was.
    const burst = Duration(milliseconds: 1450);
    layer
      ..add(
        PinataEffect(
          image: layer.emoji.imageFor(creature, dpr, size: PinataEffect.side),
          screen: size,
        ),
      )
      ..add(
        BurstEffect(
          style.pinataRain.copyWith(
            emoji: [...style.fountainEmoji, creature, ?emoji],
          ),
          origin: Offset.zero,
          area: Rect.fromLTWH(10, -20, math.max(size.width - 20, 1), 1),
          palette: const [_white],
          devicePixelRatio: dpr,
        ),
        delay: burst,
      )
      ..add(
        BurstEffect(
          style.pinataBlobs,
          origin: PinataEffect.burstPoint(size),
          palette: [paint.base, paint.light, ...paint.others],
          devicePixelRatio: dpr,
        ),
        delay: burst,
      )
      ..add(
        StickerEffect(
          text: line,
          anchor: Offset(90 * size.width / 412, 318 * size.height / 915),
          border: paint.base,
          style: stickerStyle,
          overshoot: 1.2,
          life: 1,
          bounds: bounds,
          textScaler: textScaler,
        ),
        delay: burst,
      )
      ..after(burst, () => _play(FunSound.sparkle, volume));
  }

  @override
  void taskUncompleted(BuildContext context, {required Offset origin}) {
    _guard('taskUncompleted', () {
      final settings = _settings();
      final calm = resolveCalm(context, settings.calm);
      _reticks = math.min(_reticks + 1, 3);
      combo.undo();
      onComboStep?.call(combo.step);
      _play(FunSound.undo, _volume(settings, _style(), calm));
      if (settings.haptics) haptics.play(FunHaptic.selection);
    });
  }

  @override
  void listCleared(
    BuildContext context, {
    required String listName,
    required Color color,
  }) {
    _guard('listCleared', () {
      final settings = _settings();
      final style = _style();
      final calm = resolveCalm(context, settings.calm);
      final copy = style.copy;
      final title = _draw(copy.cleared);
      _lastMessage = '$title ${copy.clearedLine}';

      final view = View.maybeOf(context);
      if (view != null) {
        SemanticsService.sendAnnouncement(
          view,
          '$listName is all done.',
          Directionality.maybeOf(context) ?? TextDirection.ltr,
        ).ignore();
      }

      final layer = FunLayer.of(context);
      if (calm) {
        // Calm: the words, without balloons, toots or puffs.
        if (layer != null) {
          layer.add(
            _clearedWords(context, layer, style, title),
            delay: style.listClearedDelay,
          );
        }
        if (settings.haptics) haptics.play(FunHaptic.light);
        return;
      }
      if (layer == null) return;
      _drawBalloons(context, layer, style, settings, color, title);
    });
  }

  /// Calm mode's tick: a smaller, flatter sticker with the line by the task's card.
  void _drawCalmSticker(
    BuildContext context,
    FunLayer layer,
    CelebrationStyle style,
    Offset origin,
    Color color,
    String line,
  ) {
    if (!style.stickers || line.isEmpty) return;
    final size = layer.size;
    final at = layer.toLocal(origin);
    layer.add(
      StickerEffect(
        text: line,
        anchor: Offset(size.width - 150, at.dy),
        border: FunPaint.of(context, color).base,
        style: _font(context, style.displayFont).copyWith(
          fontSize: 15,
          height: 20 / 15,
          fontWeight: FontWeight.w600,
          color: _stickerInk,
        ),
        tilt: -4 * math.pi / 180,
        overshoot: 1,
        rise: 12,
        bounds: (Offset.zero & size).deflate(8),
        textScaler:
            MediaQuery.maybeTextScalerOf(context) ?? TextScaler.noScaling,
      ),
      delay: const Duration(milliseconds: 120),
    );
  }

  /// "All done! 🎈" and "Treat yourself." in the middle of the screen.
  ClearedTextEffect _clearedWords(
    BuildContext context,
    FunLayer layer,
    CelebrationStyle style,
    String title,
  ) {
    final size = layer.size;
    final theme = Theme.of(context);
    final tada = theme.extension<TadaTheme>();
    final ink = tada?.colors.ink ?? theme.colorScheme.onSurface;
    final ink2 = tada?.colors.ink2 ?? theme.colorScheme.onSurfaceVariant;
    // A soft halo in the page colour keeps the words readable over whatever is below.
    final page = tada?.colors.bg ?? theme.colorScheme.surface;
    final halo = [
      Shadow(color: page.withValues(alpha: 0.9), blurRadius: 12),
      Shadow(color: page.withValues(alpha: 0.7), blurRadius: 28),
    ];
    return ClearedTextEffect(
      title: title,
      line: style.copy.clearedLine,
      titleStyle: _font(context, style.displayFont).copyWith(
        fontSize: 34,
        height: 40 / 34,
        fontWeight: FontWeight.w600,
        color: ink,
        shadows: halo,
      ),
      lineStyle: _font(context, style.bodyFont).copyWith(
        fontSize: 15,
        height: 20 / 15,
        fontWeight: FontWeight.w700,
        color: ink2,
        shadows: halo,
      ),
      center: size.center(Offset.zero),
      textScaler: MediaQuery.maybeTextScalerOf(context) ?? TextScaler.noScaling,
      maxWidth: math.max(size.width - 48, 120),
    );
  }

  void _drawBalloons(
    BuildContext context,
    FunLayer layer,
    CelebrationStyle style,
    FunSettings settings,
    Color color,
    String title,
  ) {
    final size = layer.size;
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1;
    final paint = FunPaint.of(context, color);
    final volume = _volume(settings, style, false);
    final delay = style.listClearedDelay;
    final colors = [paint.base, ...paint.others.take(3)];
    const popSteps = [1, 2, 3, 5, 6, 8]; // the major pentatonic

    layer.after(delay, () => _play(FunSound.toot, volume));
    for (var i = 0; i < style.balloons; i++) {
      final balloonColor = colors[i % colors.length];
      final balloon = BalloonEffect(
        left: (20 + _random.nextDouble() * 330) * size.width / 412,
        top: (110 + _random.nextDouble() * 210) * size.height / 915,
        color: balloonColor,
        duration: 1.6 + _random.nextDouble() * 0.6,
        sway: 8 + _random.nextDouble() * 4,
        screen: size,
      );
      final launch = delay + Duration(milliseconds: 90 * i);
      final pop =
          launch +
          Duration(
            microseconds: (balloon.duration * Duration.microsecondsPerSecond)
                .round(),
          );
      layer
        ..add(balloon, delay: launch)
        ..add(
          BurstEffect(
            style.balloonPuff,
            origin: balloon.popPoint,
            palette: [balloonColor, _white],
            devicePixelRatio: dpr,
          ),
          delay: pop,
        )
        ..after(pop, () {
          _play(
            FunSound.pop,
            volume * 0.6,
            step: popSteps[i % popSteps.length],
          );
          if (i < 5 && settings.haptics) haptics.play(FunHaptic.light);
        });
    }

    layer.add(_clearedWords(context, layer, style, title), delay: delay);
  }
}
