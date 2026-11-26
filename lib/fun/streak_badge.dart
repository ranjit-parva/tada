import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Theme;

import 'package:tada/fun/calm.dart';

/// The header's streak: look B's white pill "🔥 6", the days in a row with a finished task.
///
/// When [days] goes up or the day's first tick lights the streak ([lit] turns true), the
/// flame wiggles (500 ms) and the new number flips in (300 ms). On the milestone days (7, 30
/// and 100 by default) the pill wears a gold border. Other changes swap plainly; calm mode
/// never moves.
///
/// ```dart
/// StreakBadge(
///   days: stats.streakDays,
///   lit: stats.doneToday > 0,
///   background: colors.surface,
///   shadowColor: paint.base,
/// )
/// ```
class StreakBadge extends StatefulWidget {
  /// Creates a badge for a streak of [days].
  const StreakBadge({
    super.key,
    required this.days,
    this.lit = true,
    this.size = 17,
    this.textStyle,
    this.idleColor,
    this.background,
    this.shadowColor = const Color(0xFF000000),
    this.milestones = const {7, 30, 100},
    this.calm,
    this.semanticLabel,
  });

  /// Days in a row with at least one finished task.
  final int days;

  /// Whether a task is done today. Look B shows the same pill either way; lighting it
  /// (false to true) plays the wiggle and flip.
  final bool lit;

  /// The flame emoji's size, in logical pixels.
  final double size;

  /// The number's style, merged over Fredoka 15, weight 600, tabular figures.
  final TextStyle? textStyle;

  /// The number's colour while not [lit]; null keeps [textStyle]'s.
  final Color? idleColor;

  /// The pill; defaults to white on a light theme and #241D3F on a dark one.
  final Color? background;

  /// The pill's shadow colour, drawn at 18% (blur 16, 6 down) and 10% (a 2 px ledge).
  /// Look B uses the list's colour.
  final Color shadowColor;

  /// The streak lengths that earn the gold border.
  final Set<int> milestones;

  /// Calm mode: `true` or `false` wins, `null` follows the platform's reduce-motion setting.
  final bool? calm;

  /// What screen readers say; defaults to '$days day streak'.
  final String? semanticLabel;

  @override
  State<StreakBadge> createState() => _StreakBadgeState();
}

class _StreakBadgeState extends State<StreakBadge>
    with TickerProviderStateMixin {
  static const _gold = Color(0xFFFFC93C);

  /// The wiggle: rotate 0 -> -25 deg at 1.3x -> +20 deg at 1.3x -> 0, in even thirds.
  static final Animatable<double> _wiggleAngle = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(
        begin: 0.0,
        end: -25 * math.pi / 180,
      ).chain(CurveTween(curve: Curves.easeInOut)),
      weight: 1,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: -25 * math.pi / 180,
        end: 20 * math.pi / 180,
      ).chain(CurveTween(curve: Curves.easeInOut)),
      weight: 1,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: 20 * math.pi / 180,
        end: 0.0,
      ).chain(CurveTween(curve: Curves.easeInOut)),
      weight: 1,
    ),
  ]);

  static final Animatable<double> _wiggleScale = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(
        begin: 1.0,
        end: 1.3,
      ).chain(CurveTween(curve: Curves.easeInOut)),
      weight: 1,
    ),
    TweenSequenceItem(tween: ConstantTween(1.3), weight: 1),
    TweenSequenceItem(
      tween: Tween(
        begin: 1.3,
        end: 1.0,
      ).chain(CurveTween(curve: Curves.easeInOut)),
      weight: 1,
    ),
  ]);

  late final AnimationController _wiggle = AnimationController(
    vsync: this,
    animationBehavior: AnimationBehavior.preserve,
    duration: const Duration(milliseconds: 500),
  );

  /// The number flipping in: 0 edge-on, 1 flat.
  late final AnimationController _flip = AnimationController(
    vsync: this,
    animationBehavior: AnimationBehavior.preserve,
    duration: const Duration(milliseconds: 300),
    value: 1,
  );

  @override
  void didUpdateWidget(StreakBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    final up = widget.days > oldWidget.days;
    final lighting = widget.lit && !oldWidget.lit;
    if ((up || lighting) && !resolveCalm(context, widget.calm)) {
      _wiggle.forward(from: 0);
      _flip.forward(from: 0);
    } else if (widget.days != oldWidget.days) {
      // Down, or calm: swap plainly.
      _wiggle.value = 0;
      _flip.value = 1;
    }
  }

  @override
  void dispose() {
    _wiggle.dispose();
    _flip.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ambient = DefaultTextStyle.of(context).style;
    var style = ambient
        .merge(
          const TextStyle(
            fontFamily: 'Fredoka',
            fontSize: 15,
            fontWeight: FontWeight.w600,
            height: 1,
          ),
        )
        .merge(widget.textStyle)
        .copyWith(fontFeatures: const [ui.FontFeature.tabularFigures()]);
    final idle = widget.idleColor;
    if (!widget.lit && idle != null) style = style.copyWith(color: idle);
    final gold = widget.milestones.contains(widget.days);

    final flame = AnimatedBuilder(
      animation: _wiggle,
      builder: (context, child) {
        final t = _wiggle.value;
        final moving = _wiggle.isAnimating && t > 0 && t < 1;
        final angle = moving ? _wiggleAngle.transform(t) : 0.0;
        final scale = moving ? _wiggleScale.transform(t) : 1.0;
        return Transform(
          key: const ValueKey('streak-flame'),
          alignment: Alignment.center,
          transform: Matrix4.rotationZ(angle)
            ..scaleByDouble(scale, scale, 1, 1),
          child: child,
        );
      },
      child: Text(
        '🔥',
        style: TextStyle(fontSize: widget.size, height: 1),
        textScaler: TextScaler.noScaling,
      ),
    );

    final number = AnimatedBuilder(
      animation: _flip,
      builder: (context, child) {
        final t = _flip.isAnimating ? _flip.value : 1.0;
        // rotateX(90deg) -> none, with a little perspective.
        final transform = Matrix4.identity()
          ..setEntry(3, 2, 0.004)
          ..rotateX((1 - t) * math.pi / 2);
        return Transform(
          key: const ValueKey('streak-number'),
          alignment: Alignment.center,
          transform: transform,
          child: child,
        );
      },
      child: Text('${widget.days}', style: style),
    );

    return Semantics(
      container: true,
      excludeSemantics: true,
      label: widget.semanticLabel ?? '${widget.days} day streak',
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color:
              widget.background ??
              (dark ? const Color(0xFF241D3F) : const Color(0xFFFFFFFF)),
          borderRadius: BorderRadius.circular(17),
          border: Border.all(
            width: 2,
            color: gold ? _gold : const Color(0x00FFC93C),
          ),
          boxShadow: [
            BoxShadow(
              offset: const Offset(0, 6),
              blurRadius: 16,
              color: widget.shadowColor.withValues(
                alpha: widget.shadowColor.a * 0.18,
              ),
            ),
            BoxShadow(
              offset: const Offset(0, 2),
              color: widget.shadowColor.withValues(
                alpha: widget.shadowColor.a * 0.10,
              ),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [flame, const SizedBox(width: 4), number],
        ),
      ),
    );
  }
}
