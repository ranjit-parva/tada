import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Theme;

import 'package:tada/fun/calm.dart';

/// The header's daily progress ring: [done] tasks against today's [goal]. In look B it
/// wraps the 52 px emoji bubble: a 64 px ring, 4 px round strokes, the list's deep shade
/// on a white track.
///
/// It fills clockwise from 12 o'clock and animates every change (300 ms). When it becomes
/// full it spins once, 360 degrees in 600 ms (not in calm mode). With [segmented] it shows
/// one segment per task, each done segment in its [segmentColors] entry; the gaps close
/// when it fills.
///
/// ```dart
/// DailyRing(
///   done: stats.doneToday,
///   goal: goal,
///   color: paint.deep, // paint.light on a dark theme
///   child: EmojiBubble(list),
/// )
/// ```
class DailyRing extends StatefulWidget {
  /// Creates a ring showing [done] out of [goal].
  const DailyRing({
    super.key,
    required this.done,
    required this.goal,
    this.size = 64,
    this.strokeWidth = 4,
    this.color = const Color(0xFF5B3FD9),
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

  /// The ring's box; the ring sits 1/64 of it in from the edge, like look B's r=29 in 64.
  final double size;

  /// The ring's stroke width.
  final double strokeWidth;

  /// The progress colour: the list's deep shade (its light shade on a dark theme).
  final Color color;

  /// The track under the progress; defaults to white at 90% on a light theme and at 13% on
  /// a dark one.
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
  /// Look B's track: white at 90% (light), `#ffffff22` (dark).
  static const _lightTrack = Color(0xE6FFFFFF);
  static const _darkTrack = Color(0x22FFFFFF);

  /// Eases the shown fraction from [_from] to [_to].
  late final AnimationController _progress = AnimationController(
    vsync: this,
    animationBehavior: AnimationBehavior.preserve,
    value: 1,
  );

  /// The once-per-fill celebration: one spin, gaps closing.
  late final AnimationController _party = AnimationController(
    vsync: this,
    animationBehavior: AnimationBehavior.preserve,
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
    final dark = Theme.of(context).brightness == Brightness.dark;
    final track = widget.trackColor ?? (dark ? _darkTrack : _lightTrack);
    final ring = SizedBox.square(
      dimension: widget.size,
      child: CustomPaint(
        painter: _RingPainter(
          this,
          goal: widget.goal,
          full: _isFull(widget),
          strokeWidth: widget.strokeWidth,
          color: widget.color,
          trackColor: track,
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

/// Paints the track, the progress (whole or in segments) and the spin.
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
    final radius = math.min(
      size.shortestSide * 29 / 64,
      (size.shortestSide - strokeWidth) / 2,
    );
    if (radius <= 0) return;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final fraction = _state._fraction;
    final party = _state._party;
    final partying = party.isAnimating;
    final t = party.value;

    canvas.save();
    if (partying) {
      // One even turn, as the prototype's 600 ms rotate.
      canvas.translate(center.dx, center.dy);
      canvas.rotate(2 * math.pi * t);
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
