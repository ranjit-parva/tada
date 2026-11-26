import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'package:tada/fun/calm.dart';

/// The header's streak: a little flame and the number of days in a row with a finished task.
///
/// [lit] is false until today's first task is done: the flame is then an outline. When
/// [days] goes up or the flame lights, it pops to 1.35 and back while the number rolls up
/// like an odometer; going down or out simply cross-fades. Calm mode only cross-fades.
///
/// ```dart
/// StreakBadge(days: stats.streakDays, lit: stats.doneToday > 0)
/// ```
class StreakBadge extends StatefulWidget {
  /// Creates a badge for a streak of [days].
  const StreakBadge({
    super.key,
    required this.days,
    this.lit = true,
    this.size = 18,
    this.textStyle,
    this.gradient = const [Color(0xFFFFB800), Color(0xFFFF5A1F)],
    this.idleColor,
    this.calm,
    this.semanticLabel,
  });

  /// Days in a row with at least one finished task.
  final int days;

  /// Whether a task is done today; false draws the flame as an outline.
  final bool lit;

  /// The flame's box, in logical pixels.
  final double size;

  /// The number's style, merged over the ambient text style at `size * 0.8`, weight 600.
  final TextStyle? textStyle;

  /// The lit flame's fill, top to bottom.
  final List<Color> gradient;

  /// The unlit outline and number; defaults to the ambient text colour at 45%.
  final Color? idleColor;

  /// Calm mode: `true` or `false` wins, `null` follows the platform's reduce-motion setting.
  final bool? calm;

  /// What screen readers say; defaults to '$days day streak'.
  final String? semanticLabel;

  @override
  State<StreakBadge> createState() => _StreakBadgeState();
}

class _StreakBadgeState extends State<StreakBadge>
    with TickerProviderStateMixin {
  static final Animatable<double> _popCurve = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(
        begin: 1.0,
        end: 1.35,
      ).chain(CurveTween(curve: Curves.easeOutCubic)),
      weight: 35,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: 1.35,
        end: 1.0,
      ).chain(CurveTween(curve: Curves.easeOutBack)),
      weight: 65,
    ),
  ]);

  late final AnimationController _pop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 400),
  );

  /// The number's change: rolling up, or a cross-fade.
  late final AnimationController _roll = AnimationController(
    vsync: this,
    value: 1,
  );

  /// Outline (0) to lit (1).
  late final AnimationController _lit = AnimationController(
    vsync: this,
    value: widget.lit ? 1 : 0,
  );

  late int _oldDays = widget.days;
  bool _rollUp = false;

  @override
  void didUpdateWidget(StreakBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    final calm = resolveCalm(context, widget.calm);
    final up = widget.days > oldWidget.days;
    final lighting = widget.lit && !oldWidget.lit;
    if (widget.days != oldWidget.days) {
      _oldDays = oldWidget.days;
      _rollUp = up && !calm;
      _roll.duration = Duration(milliseconds: calm ? 120 : 300);
      _roll.forward(from: 0);
    }
    if (widget.lit != oldWidget.lit) {
      _lit.duration = Duration(milliseconds: calm ? 120 : 200);
      widget.lit ? _lit.forward() : _lit.reverse();
    }
    if ((up || lighting) && !calm) _pop.forward(from: 0);
  }

  @override
  void dispose() {
    _pop.dispose();
    _roll.dispose();
    _lit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ambient = DefaultTextStyle.of(context).style;
    final ink = ambient.color ?? const Color(0xFF000000);
    final idle = widget.idleColor ?? ink.withValues(alpha: ink.a * 0.45);
    final style = ambient
        .merge(
          TextStyle(fontSize: widget.size * 0.8, fontWeight: FontWeight.w600),
        )
        .merge(widget.textStyle)
        .copyWith(fontFeatures: const [ui.FontFeature.tabularFigures()]);
    final litColor = style.color ?? ink;

    final flame = AnimatedBuilder(
      animation: _pop,
      builder: (context, child) => Transform.scale(
        scale: _pop.isAnimating ? _popCurve.transform(_pop.value) : 1,
        alignment: const Alignment(0, 0.6),
        child: child,
      ),
      child: CustomPaint(
        size: Size.square(widget.size),
        painter: _FlamePainter(
          lit: _lit,
          gradient: widget.gradient,
          idleColor: idle,
        ),
      ),
    );

    final number = AnimatedBuilder(
      animation: Listenable.merge([_roll, _lit]),
      builder: (context, _) {
        final color = Color.lerp(idle, litColor, _lit.value)!;
        final current = Text(
          '${widget.days}',
          style: style.copyWith(color: color),
        );
        if (!_roll.isAnimating) return current;
        final t = Curves.easeOutCubic.transform(_roll.value);
        final rise = (style.fontSize ?? 14) * 0.9;
        return ClipRect(
          child: Stack(
            alignment: AlignmentDirectional.centerStart,
            children: [
              Transform.translate(
                offset: Offset(0, _rollUp ? -rise * t : 0),
                child: Text(
                  '$_oldDays',
                  style: style.copyWith(
                    color: color.withValues(alpha: color.a * (1 - t)),
                  ),
                ),
              ),
              Transform.translate(
                offset: Offset(0, _rollUp ? rise * (1 - t) : 0),
                child: Text(
                  '${widget.days}',
                  style: style.copyWith(
                    color: color.withValues(alpha: color.a * t),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );

    return Semantics(
      container: true,
      excludeSemantics: true,
      label: widget.semanticLabel ?? '${widget.days} day streak',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [flame, const SizedBox(width: 4), number],
      ),
    );
  }
}

/// Paints the flame: an outline when unlit, a gradient with a pale core when lit, and a
/// cross-fade between the two driven by [lit].
class _FlamePainter extends CustomPainter {
  _FlamePainter({
    required this.lit,
    required this.gradient,
    required this.idleColor,
  }) : super(repaint: lit);

  final Animation<double> lit;
  final List<Color> gradient;
  final Color idleColor;

  /// The outer flame in a 24 x 24 box: the main tongue leaning right, a small lick on the left.
  static Path _outer(double s) {
    double u(double v) => v * s / 24;
    return Path()
      ..moveTo(u(13), u(1.5))
      ..cubicTo(u(14.2), u(5.0), u(19.5), u(8.6), u(19.5), u(14.6))
      ..cubicTo(u(19.5), u(19.4), u(16.2), u(22.8), u(12), u(22.8))
      ..cubicTo(u(7.8), u(22.8), u(4.5), u(19.6), u(4.5), u(15.2))
      ..cubicTo(u(4.5), u(11.8), u(6.0), u(9.4), u(7.6), u(7.6))
      ..cubicTo(u(7.7), u(9.6), u(8.6), u(11.2), u(10.0), u(11.6))
      ..cubicTo(u(10.0), u(7.6), u(11.4), u(4.2), u(13), u(1.5))
      ..close();
  }

  /// The pale inner core, low in the flame.
  static Path _core(double s) {
    double u(double v) => v * s / 24;
    return Path()
      ..moveTo(u(12.2), u(11.8))
      ..cubicTo(u(12.8), u(14.0), u(16.0), u(15.2), u(16.0), u(18.1))
      ..cubicTo(u(16.0), u(20.4), u(14.2), u(21.9), u(12.0), u(21.9))
      ..cubicTo(u(9.8), u(21.9), u(8.0), u(20.4), u(8.0), u(18.3))
      ..cubicTo(u(8.0), u(16.6), u(9.0), u(15.4), u(10.2), u(14.6))
      ..cubicTo(u(10.4), u(15.6), u(10.9), u(16.2), u(11.6), u(16.4))
      ..cubicTo(u(11.4), u(14.8), u(11.6), u(13.2), u(12.2), u(11.8))
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final outer = _outer(s);
    final on = lit.value;
    if (on < 1) {
      canvas.drawPath(
        outer,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..strokeJoin = StrokeJoin.round
          ..color = idleColor.withValues(alpha: idleColor.a * (1 - on)),
      );
    }
    if (on > 0) {
      final source = gradient.isEmpty ? const [Color(0xFFFF8A00)] : gradient;
      final colors = [for (final c in source) c.withValues(alpha: c.a * on)];
      canvas.drawPath(
        outer,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset.zero,
            Offset(0, s),
            colors.length >= 2 ? colors : [colors.first, colors.first],
          ),
      );
      canvas.drawPath(
        _core(s),
        Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.55 * on),
      );
    }
  }

  @override
  bool shouldRepaint(_FlamePainter oldDelegate) =>
      oldDelegate.lit != lit ||
      oldDelegate.idleColor != idleColor ||
      !_sameColors(oldDelegate.gradient, gradient);

  static bool _sameColors(List<Color> a, List<Color> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
