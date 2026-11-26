import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Theme;

import 'calm.dart';
import 'celebrations.dart';
import 'combo.dart';
import 'copy_deck.dart';
import 'fun_haptics.dart';
import 'fun_layer.dart';
import 'fun_settings.dart';
import 'fun_sounds.dart';
import 'fun_style.dart';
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

  /// The micro-copy line ("On a roll!").
  final String line;

  /// The full message for a snackbar ("x3 · On a roll!").
  final String message;
}

/// The celebration engine: confetti, combos, jackpots, words, sounds and haptics.
///
/// Every call is fire and forget: it reads what it needs from `context` at once, schedules
/// effects on the [FunLayer] above the app, and returns. Nothing throws; a failure is
/// reported in debug builds and swallowed in release.
class FunEngine extends Celebrations {
  /// Settings and style are read at every call, so changes apply at once. Pass a seeded
  /// [random] and a fake [clock] for repeatable tests.
  FunEngine({
    FunSettings Function()? settings,
    CelebrationStyle Function()? style,
    FunSounds? sounds,
    FunHaptics? haptics,
    math.Random? random,
    Duration Function()? clock,
  }) : _settings = settings ?? (() => const FunSettings()),
       _style = style ?? (() => CelebrationStyle.neutral),
       sounds = sounds ?? SilentFunSounds(),
       haptics = haptics ?? const PlatformFunHaptics(),
       _random = random ?? math.Random(),
       combo = ComboTracker(clock: clock),
       jackpot = JackpotRoller(random: random) {
    this.sounds.preload();
    _prime(_style());
  }

  /// Warms up the emoji font for any emoji the style's bursts use.
  static void _prime(CelebrationStyle style) => EmojiCache.prime([
    for (final burst in [
      style.check,
      style.jackpot,
      style.jackpotEcho,
      style.twinkles,
      style.fireworks,
    ])
      ...burst.emoji,
  ]);

  final FunSettings Function() _settings;
  final CelebrationStyle Function() _style;
  final math.Random _random;

  /// Plays the sounds.
  final FunSounds sounds;

  /// Buzzes.
  final FunHaptics haptics;

  /// Tracks quick completions.
  final ComboTracker combo;

  /// Rolls for jackpots; `jackpot.forceNext()` makes the next completion one.
  final JackpotRoller jackpot;

  final Map<List<String>, CopyDeck> _decks = {};
  int _reticks = 0;
  String? _lastMessage;
  CompletionMoment? _lastMoment;

  /// What the last completion turned out to be.
  CompletionMoment? get lastMoment => _lastMoment;

  @override
  String? get lastMessage => _lastMessage;

  static const Color _ink = Color(0xFF1C1B18);
  static const Color _white = Color(0xFFFFFFFF);

  String _draw(List<String> lines) => lines.isEmpty
      ? ''
      : (_decks[lines] ??= CopyDeck(lines, random: _random)).next();

  /// White or ink on [color], whichever reads better.
  static Color _onColor(Color color) {
    final l = color.computeLuminance();
    return (1.05 / (l + 0.05)) >=
            ((l + 0.05) / (_ink.computeLuminance() + 0.05))
        ? _white
        : _ink;
  }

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

  /// Runs [action] after [delay] on [layer]'s clock, or at once without a layer.
  void _later(FunLayer? layer, Duration delay, VoidCallback action) {
    if (layer == null || delay == Duration.zero) {
      action();
    } else {
      layer.after(delay, action);
    }
  }

  @override
  void checkPressed(BuildContext context, {required Offset origin}) {
    _guard('checkPressed', () {
      final settings = _settings();
      final calm = resolveCalm(context, settings.calm);
      sounds
        ..preload()
        ..play(FunSound.tick, volume: _volume(settings, _style(), calm) * 0.7);
      if (settings.haptics) haptics.play(FunHaptic.selection);
    });
  }

  @override
  void taskCompleted(
    BuildContext context, {
    required Offset origin,
    required Color color,
    required int doneToday,
    required int streakDays,
  }) {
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
      jackpot
        ..chance = style.jackpotChance
        ..minGap = style.jackpotMinGap
        ..guaranteeBy = style.jackpotGuaranteeBy;
      final isJackpot = !retick && jackpot.roll();
      final firstOfDay = doneToday == 1 && !retick;

      final copy = style.copy;
      final String line;
      if (isJackpot) {
        line = _draw(copy.jackpot);
      } else if (step >= 2) {
        line = copy.comboLine(step);
      } else if (firstOfDay && streakDays >= 2) {
        line = copy.streak.replaceAll('{n}', '$streakDays');
      } else if (firstOfDay) {
        line = _draw(copy.firstOfDay);
      } else {
        line = _draw(copy.done);
      }
      final message = step >= 2 && !isJackpot ? '×$step · $line' : line;
      _lastMessage = message;
      _lastMoment = CompletionMoment(
        step: step,
        jackpot: isJackpot,
        firstOfDay: firstOfDay,
        retick: retick,
        line: line,
        message: message,
      );

      final layer = calm ? null : FunLayer.of(context);
      if (layer != null) {
        _drawCompletion(
          context,
          layer,
          style,
          origin,
          color,
          step,
          isJackpot,
          line,
        );
      }

      final volume = _volume(settings, style, calm);
      if (volume > 0) {
        if (calm) {
          sounds.play(FunSound.pop, volume: volume);
        } else {
          sounds
            ..play(FunSound.pop, volume: volume * 0.8)
            ..play(
              isJackpot ? FunSound.jackpot : FunSound.chime,
              step: step,
              volume: volume,
            );
          if (firstOfDay && streakDays >= 2 && !isJackpot) {
            _later(layer, const Duration(milliseconds: 140), () {
              sounds.play(FunSound.streak, volume: volume * 0.8);
            });
          }
        }
      }
      if (settings.haptics) {
        if (isJackpot && !calm) {
          haptics.play(FunHaptic.heavy);
          _later(
            layer,
            const Duration(milliseconds: 180),
            () => haptics.play(FunHaptic.light),
          );
        } else {
          haptics.play(step >= 3 && !calm ? FunHaptic.medium : FunHaptic.light);
        }
      }
    });
  }

  void _drawCompletion(
    BuildContext context,
    FunLayer layer,
    CelebrationStyle style,
    Offset origin,
    Color color,
    int step,
    bool isJackpot,
    String line,
  ) {
    final at = layer.toLocal(origin);
    final size = layer.size;
    final brightness = Theme.of(context).brightness;
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1;
    final textScaler =
        MediaQuery.maybeTextScalerOf(context) ?? TextScaler.noScaling;
    final base = DefaultTextStyle.of(context).style;
    layer.particles.maxParticles = style.maxParticles;

    final palette = style.palette(color, brightness);
    final count = math.min(
      style.check.count + style.comboBonus * (step - 1),
      style.maxBurst,
    );
    layer.add(
      BurstEffect(
        style.check,
        origin: at,
        palette: palette,
        count: count,
        devicePixelRatio: dpr,
      ),
    );
    if (style.shockwave) {
      layer
        ..add(GlowEffect(center: at, color: color))
        ..add(RingEffect(center: at, color: color, to: 50.0 + 4 * step));
    }

    if (isJackpot) {
      final rainbow = style.jackpotPalette(color, brightness);
      layer
        ..add(WashEffect(color: color, center: at, opacity: 0.22, hold: 0.18))
        ..add(
          RingEffect(
            center: at,
            color: color,
            to: 150,
            width: 4,
            duration: 0.6,
          ),
        )
        ..add(
          BurstEffect(
            style.jackpot,
            origin: at,
            palette: rainbow,
            devicePixelRatio: dpr,
          ),
        )
        ..add(
          BurstEffect(
            style.jackpotEcho,
            origin: at,
            palette: rainbow,
            devicePixelRatio: dpr,
          ),
          delay: const Duration(milliseconds: 180),
        )
        ..add(
          BurstEffect(
            style.twinkles,
            origin: at,
            area: Rect.fromLTWH(
              24,
              60,
              math.max(size.width - 48, 1),
              math.max(size.height * 0.6, 1),
            ),
            palette: [const Color(0xFFFFC93C), const Color(0xFFFFE08A), color],
            devicePixelRatio: dpr,
          ),
          delay: const Duration(milliseconds: 90),
        );
    }

    if (style.floatingMessage && line.isNotEmpty) {
      final background = isJackpot ? style.comboBadgeColor : color;
      final textColor = _onColor(background);
      final textStyle = base.copyWith(
        fontSize: isJackpot ? 17 : 15,
        fontWeight: FontWeight.w700,
        color: textColor,
        decoration: TextDecoration.none,
        letterSpacing: 0.1,
        height: 1.2,
      );
      final badge = step >= 2 && !isJackpot ? '×$step' : null;
      layer.add(
        LabelEffect(
          text: line,
          anchor: at + const Offset(24, -2),
          style: textStyle,
          background: background,
          badge: badge,
          badgeStyle: textStyle.copyWith(
            color: _onColor(style.comboBadgeColor),
            fontWeight: FontWeight.w800,
          ),
          badgeBackground: style.comboBadgeColor,
          bounds: (Offset.zero & size).deflate(12),
          tilt: (_random.nextDouble() - 0.5) * 0.12,
          life: isJackpot ? 1.6 : 1.15,
          rise: isJackpot ? 40 : 28,
          textScaler: textScaler,
        ),
        delay: const Duration(milliseconds: 60),
      );
    }
  }

  @override
  void taskUncompleted(BuildContext context, {required Offset origin}) {
    _guard('taskUncompleted', () {
      final settings = _settings();
      final calm = resolveCalm(context, settings.calm);
      _reticks = math.min(_reticks + 1, 3);
      combo.undo();
      sounds.play(
        FunSound.undo,
        volume: _volume(settings, _style(), calm) * 0.8,
      );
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
      final subtitle = _draw(copy.cleared);
      _lastMessage = '${copy.clearedTitle} $subtitle';

      final view = View.maybeOf(context);
      if (view != null) {
        SemanticsService.sendAnnouncement(
          view,
          '${copy.clearedTitle} $listName is done.',
          Directionality.maybeOf(context) ?? TextDirection.ltr,
        ).ignore();
      }

      final layer = FunLayer.of(context);
      final volume = _volume(settings, style, calm);
      final delay = style.listClearedDelay;
      if (layer != null) {
        _drawCleared(context, layer, style, color, subtitle, calm);
      }
      _later(layer, delay, () => sounds.play(FunSound.cleared, volume: volume));
      if (settings.haptics) {
        final beats = calm ? const [0] : const [0, 120, 240];
        for (final (i, ms) in beats.indexed) {
          _later(layer, delay + Duration(milliseconds: ms), () {
            haptics.play(
              i == beats.length - 1 && !calm
                  ? FunHaptic.medium
                  : FunHaptic.light,
            );
          });
        }
      }
    });
  }

  void _drawCleared(
    BuildContext context,
    FunLayer layer,
    CelebrationStyle style,
    Color color,
    String subtitle,
    bool calm,
  ) {
    final size = layer.size;
    final theme = Theme.of(context);
    final ink = theme.colorScheme.onSurface;
    final base = DefaultTextStyle.of(context).style
        .copyWith(decoration: TextDecoration.none);
    final textScaler =
        MediaQuery.maybeTextScalerOf(context) ?? TextScaler.noScaling;
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1;
    final delay = style.listClearedDelay;
    final hold =
        style.listClearedHold.inMicroseconds / Duration.microsecondsPerSecond;
    final center = Offset(size.width / 2, size.height * 0.42);

    layer.add(
      CardEffect(
        title: style.copy.clearedTitle,
        subtitle: subtitle,
        color: color,
        checkColor: _onColor(color),
        surface: theme.colorScheme.surfaceContainerLowest,
        titleStyle: base
            .merge(theme.textTheme.headlineMedium)
            .copyWith(
              color: ink,
              fontWeight: FontWeight.w800,
              fontSize: 32,
              letterSpacing: -0.6,
              height: 1.15,
            ),
        subtitleStyle: base
            .merge(theme.textTheme.bodyLarge)
            .copyWith(
              color: ink.withValues(alpha: 0.68),
              fontSize: 17,
              height: 1.3,
            ),
        center: center,
        hold: hold,
        calm: calm,
        textScaler: textScaler,
        maxWidth: math.max(size.width - 64, 120),
      ),
      delay: delay,
    );
    if (calm) return;
    layer.add(
      WashEffect(
        color: color,
        opacity: 0.32,
        fadeIn: 0.7,
        hold: hold - 0.2,
        fadeOut: 0.6,
      ),
      delay: delay,
    );
    final palette = style.palette(color, theme.brightness);
    for (var i = 0; i < 3; i++) {
      final point = Offset(
        size.width * (0.22 + 0.56 * _random.nextDouble()),
        size.height * (0.14 + 0.2 * _random.nextDouble()),
      );
      layer.add(
        BurstEffect(
          style.fireworks,
          origin: point,
          palette: palette,
          devicePixelRatio: dpr,
        ),
        delay: delay + Duration(milliseconds: 250 * i),
      );
    }
  }
}
