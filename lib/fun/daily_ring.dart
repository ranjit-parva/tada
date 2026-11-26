import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'package:tada/fun/calm.dart';

/// The header's daily progress ring: [done] tasks against today's [goal].
///
/// It fills clockwise from 12 o'clock and animates every change. When it becomes full it
/// spins once, closes its segment gaps and sends a soft glow out (not in calm mode). With
/// [segmented] it shows one segment per task, each done segment in its [segmentColors]
/// entry, so a good day ends as a little colour wheel.
///
/// ```dart
/// DailyRing(done: stats.doneToday, goal: stats.doneToday + stats.openToday, color: accent)
/// ```
class DailyRing extends StatefulWidget {
  /// Creates a ring showing [done] out of [goal].
  const DailyRing({
    super.key,
    required this.done,
    required this.goal,
    this.size = 32,
    this.strokeWidth = 3.5,
    this.color = const Color(0xFF6C5CFF),
    this.trackColor,
    this.segmented = false,
    this.gap = 2,
    this.segmentColors,
    this.child,
    this.calm,
    this.semanticLabel,
  });

  /// Tasks finished today.
  final int done;

  /// Today's goal; zero or less shows an empty track.
  final int goal;

  /// The ring's outer diameter.
  final double size;

  /// The ring's stroke width.
  final double strokeWidth;

  /// The progress colour (and the glow's).
  final Color color;

  /// The track under the progress; defaults to the ambient text colour at 12%.
  final Color? trackColor;

  /// Whether to draw one segment per goal unit, with gaps between them.
  final bool segmented;

  /// The gap between segments, in logical pixels along the ring.
  final double gap;

  /// The colour of each done segment, in order; missing entries use [color].
  final List<Color>? segmentColors;

  /// Shown in the middle of the ring, for example the list's emoji or "4/6". Decorative:
  /// screen readers hear the ring's label instead.
  final Widget? child;

  /// Calm mode: `true` or `false` wins, `null` follows the platform's reduce-motion setting.
  final bool? calm;

  /// What screen readers say; defaults to '$done of $goal done today'.
  final String? semanticLabel;

  @override
  State<DailyRing> createState() => _DailyRingState();
}

class _DailyRingState extends State<DailyRing> with TickerProviderStateMixin {
  /// Eases the shown fraction from [_from] to [_to].
  late final AnimationController _progress = AnimationController(
    vsync: this,
    value: 1,
  );

  /// The once-per-fill celebration: spin, gaps closing, glow.
  late final AnimationController _party = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
  );

  late double _from = _fractionOf(widget);
  late double _to = _from;

  static double _fractionOf(DailyRing ring) =>
      ring.goal <= 0 ? 0 : (ring.done / ring.goal).clamp(0.0, 1.0);

  static bool _isFull(DailyRing ring) =>
      ring.goal > 0 && ring.done >= ring.goal;

  double get _fraction => ui.lerpDouble(
    _from,
    _to,
    Curves.easeOutCubic.transform(_progress.value),
  )!;

  @override
  void didUpdateWidget(DailyRing oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = _fractionOf(widget);
    if (next != _to) {
      final calm = resolveCalm(context, widget.calm);
      _from = _fraction;
      _to = next;
      _progress.duration = Duration(milliseconds: calm ? 120 : 300);
      _progress.forward(from: 0);
    }
    if (_isFull(widget) &&
        !_isFull(oldWidget) &&
        !resolveCalm(context, widget.calm)) {
      _party.forward(from: 0);
    } else if (!_isFull(widget)) {
      _party.value = 0;
    }
  }

  @override
  void dispose() {
    _progress.dispose();
    _party.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ink =
        DefaultTextStyle.of(context).style.color ?? const Color(0xFF000000);
    final ring = SizedBox.square(
      dimension: widget.size,
      child: CustomPaint(
        painter: _RingPainter(
          this,
          goal: widget.goal,
          full: _isFull(widget),
          strokeWidth: widget.strokeWidth,
          color: widget.color,
          trackColor: widget.trackColor ?? ink.withValues(alpha: ink.a * 0.12),
          segmented: widget.segmented,
          gap: widget.gap,
          segmentColors: widget.segmentColors,
        ),
        child: widget.child == null ? null : Center(child: widget.child),
      ),
    );
    return Semantics(
      container: true,
      excludeSemantics: true,
      label:
          widget.semanticLabel ?? '${widget.done} of ${widget.goal} done today',
      child: ring,
    );
  }
}

/// Paints the track, the progress (whole or in segments), the spin and the glow.
class _RingPainter extends CustomPainter {
  _RingPainter(
    this._state, {
    required this.goal,
    required this.full,
    required this.strokeWidth,
    required this.color,
    required this.trackColor,
    required this.segmented,
    required this.gap,
    required this.segmentColors,
  }) : super(repaint: Listenable.merge([_state._progress, _state._party]));

  final _DailyRingState _state;
  final int goal;
  final bool full;
  final double strokeWidth;
  final Color color;
  final Color trackColor;
  final bool segmented;
  final double gap;
  final List<Color>? segmentColors;

  static const _top = -math.pi / 2;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = (size.shortestSide - strokeWidth) / 2;
    if (radius <= 0) return;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final fraction = _state._fraction;
    final party = _state._party;
    final partying = party.isAnimating;
    final t = party.value;

    if (partying && t > 0 && t < 1) {
      final glow = Curves.easeOutCubic.transform(t);
      canvas.drawCircle(
        center,
        radius + strokeWidth / 2 + 6 * glow,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth * (1 - glow) + 0.5
          ..color = color.withValues(alpha: color.a * 0.45 * (1 - glow)),
      );
    }

    canvas.save();
    if (partying) {
      canvas.translate(center.dx, center.dy);
      canvas.rotate(2 * math.pi * Curves.easeInOutCubic.transform(t));
      canvas.translate(-center.dx, -center.dy);
    }

    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    final segments = segmented ? goal : 0;
    if (segments < 2) {
      canvas.drawCircle(center, radius, stroke..color = trackColor);
      if (fraction > 0) {
        canvas.drawArc(
          rect,
          _top,
          2 * math.pi * fraction,
          false,
          stroke
            ..color = color
            ..strokeCap = StrokeCap.round,
        );
      }
    } else {
      // Gaps close when full: at once when settled, over the first half of the party.
      final closed = !full
          ? 0.0
          : (partying
                ? Curves.easeOutCubic.transform((t * 2).clamp(0.0, 1.0))
                : 1.0);
      final circumference = 2 * math.pi * radius;
      final gapLength =
          math.min(gap, circumference * 0.3 / segments) * (1 - closed);
      final gapAngle = gapLength / radius;
      final sweep = (2 * math.pi - segments * gapAngle) / segments;
      // A hair of overlap hides seams between touching segments.
      final seam = closed > 0.99 ? 0.01 : 0.0;
      stroke.strokeCap = StrokeCap.butt;
      for (var i = 0; i < segments; i++) {
        final start = _top + i * (sweep + gapAngle) + gapAngle / 2;
        canvas.drawArc(
          rect,
          start,
          sweep + seam,
          false,
          stroke..color = trackColor,
        );
        final amount = (fraction * segments - i).clamp(0.0, 1.0);
        if (amount > 0) {
          final colors = segmentColors;
          final paint = colors != null && i < colors.length ? colors[i] : color;
          canvas.drawArc(
            rect,
            start,
            sweep * amount + seam,
            false,
            stroke..color = paint,
          );
        }
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) =>
      oldDelegate._state != _state ||
      oldDelegate.goal != goal ||
      oldDelegate.full != full ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.color != color ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.segmented != segmented ||
      oldDelegate.gap != gap ||
      !_sameColors(oldDelegate.segmentColors, segmentColors);

  static bool _sameColors(List<Color>? a, List<Color>? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null || a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
