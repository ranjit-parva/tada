import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'package:tada/fun/calm.dart';

/// A task title whose strike line draws across it when the task is done: look B's marker
/// strike, a 3 px round line placed like CSS `border-top: 3px; top: 54%` on every line.
///
/// When [struck] turns true the line waits [delay] (so it follows the check), then draws
/// from the start edge over [duration], line after line, while the text fades to
/// [struckColor]. Turning false retracts it in 160 ms. Calm mode fades the line in and out
/// in 120 ms instead. Building with `struck: true` shows it struck at once.
///
/// ```dart
/// StrikeText(
///   task.title,
///   struck: task.done,
///   style: titleStyle,
///   struckColor: ink3,
///   lineColor: list.color.withValues(alpha: 0.7),
/// )
/// ```
class StrikeText extends StatefulWidget {
  /// Creates a title showing [text], struck through when [struck] is true.
  const StrikeText(
    this.text, {
    super.key,
    required this.struck,
    this.style,
    this.struckColor,
    this.lineColor,
    this.thickness,
    this.duration = const Duration(milliseconds: 260),
    this.delay = const Duration(milliseconds: 140),
    this.curve = Curves.easeOutCubic,
    this.maxLines,
    this.overflow = TextOverflow.ellipsis,
    this.textAlign = TextAlign.start,
    this.calm,
  });

  /// The title.
  final String text;

  /// Whether the title is struck through (the task is done).
  final bool struck;

  /// The text style, merged with the ambient [DefaultTextStyle].
  final TextStyle? style;

  /// The text colour once struck; defaults to the text colour at 45%.
  final Color? struckColor;

  /// The strike line's colour; defaults to [struckColor]. Look B uses the list's colour
  /// at 70%.
  final Color? lineColor;

  /// The strike line's thickness; defaults to 3.
  final double? thickness;

  /// How long the line takes to draw across the whole title.
  final Duration duration;

  /// How long the line waits before it starts drawing.
  final Duration delay;

  /// The drawing curve.
  final Curve curve;

  /// The most lines to show; defaults to the ambient [DefaultTextStyle]'s.
  final int? maxLines;

  /// How overflowing text ends.
  final TextOverflow overflow;

  /// How the text is aligned.
  final TextAlign textAlign;

  /// Calm mode: `true` or `false` wins, `null` follows the platform's reduce-motion setting.
  final bool? calm;

  @override
  State<StrikeText> createState() => _StrikeTextState();
}

/// What the strike line is doing.
enum _Run { settled, drawing, retracting }

class _StrikeTextState extends State<StrikeText>
    with SingleTickerProviderStateMixin {
  static const _retractTime = Duration(milliseconds: 160);
  static const _calmTime = Duration(milliseconds: 120);

  late final AnimationController _controller =
      AnimationController(
        vsync: this,
        animationBehavior: AnimationBehavior.preserve,
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed) _run = _Run.settled;
      });

  final _LineLayout _layout = _LineLayout();
  late bool _target = widget.struck;
  _Run _run = _Run.settled;
  bool _fade = false;
  double _from = 0;

  /// How far the strike has come, 0 to 1 (the line's length, or its opacity when fading).
  double get _progress {
    final t = _controller.value;
    switch (_run) {
      case _Run.settled:
        return _target ? 1 : 0;
      case _Run.drawing:
        if (_fade) return _from + (1 - _from) * t;
        final total = widget.delay + widget.duration;
        final start = total == Duration.zero
            ? 0.0
            : widget.delay.inMicroseconds / total.inMicroseconds;
        final drawn = widget.curve.transform(Interval(start, 1).transform(t));
        return _from + (1 - _from) * drawn;
      case _Run.retracting:
        return _from * (1 - (_fade ? t : Curves.easeInCubic.transform(t)));
    }
  }

  @override
  void didUpdateWidget(StrikeText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.struck != oldWidget.struck && widget.struck != _target) {
      final calm = resolveCalm(context, widget.calm);
      _from = _progress;
      _target = widget.struck;
      _fade = calm;
      _run = widget.struck ? _Run.drawing : _Run.retracting;
      _controller.duration = calm
          ? _calmTime
          : (widget.struck ? widget.delay + widget.duration : _retractTime);
      if (_controller.duration == Duration.zero) {
        _run = _Run.settled;
        _controller.value = 1;
      } else {
        _controller.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _layout.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final defaults = DefaultTextStyle.of(context);
    final style = defaults.style.merge(widget.style);
    final base = style.color ?? const Color(0xFF000000);
    final struck = widget.struckColor ?? base.withValues(alpha: base.a * 0.45);
    final maxLines = widget.maxLines ?? defaults.maxLines;
    final textScaler = MediaQuery.textScalerOf(context);
    final textDirection = Directionality.of(context);
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final progress = _progress;
        return CustomPaint(
          foregroundPainter: _StrikePainter(
            layout: _layout,
            spec: _LineSpec(
              text: widget.text,
              style: style,
              maxLines: maxLines,
              ellipsis: widget.overflow == TextOverflow.ellipsis ? '…' : null,
              textAlign: widget.textAlign,
              textDirection: textDirection,
              textScaler: textScaler,
              textWidthBasis: defaults.textWidthBasis,
              textHeightBehavior: defaults.textHeightBehavior,
            ),
            progress: progress,
            fade: _fade,
            color: widget.lineColor ?? struck,
            thickness: widget.thickness ?? 3,
          ),
          child: Text(
            widget.text,
            style: style.copyWith(color: Color.lerp(base, struck, progress)),
            maxLines: maxLines,
            overflow: widget.overflow,
            textAlign: widget.textAlign,
          ),
        );
      },
    );
  }
}

/// Everything that decides where a title's lines fall.
class _LineSpec {
  const _LineSpec({
    required this.text,
    required this.style,
    required this.maxLines,
    required this.ellipsis,
    required this.textAlign,
    required this.textDirection,
    required this.textScaler,
    required this.textWidthBasis,
    required this.textHeightBehavior,
  });

  final String text;
  final TextStyle style;
  final int? maxLines;
  final String? ellipsis;
  final TextAlign textAlign;
  final TextDirection textDirection;
  final TextScaler textScaler;
  final TextWidthBasis textWidthBasis;
  final ui.TextHeightBehavior? textHeightBehavior;

  @override
  bool operator ==(Object other) =>
      other is _LineSpec &&
      other.text == text &&
      other.style == style &&
      other.maxLines == maxLines &&
      other.ellipsis == ellipsis &&
      other.textAlign == textAlign &&
      other.textDirection == textDirection &&
      other.textScaler == textScaler &&
      other.textWidthBasis == textWidthBasis &&
      other.textHeightBehavior == textHeightBehavior;

  @override
  int get hashCode => Object.hash(
    text,
    style,
    maxLines,
    ellipsis,
    textAlign,
    textDirection,
    textScaler,
    textWidthBasis,
    textHeightBehavior,
  );
}

/// Measures a title's lines the way its [Text] lays them out, cached until the text, the
/// style or the width changes (the painter asks on every animation frame).
class _LineLayout {
  TextPainter? _painter;
  _LineSpec? _spec;
  double? _width;
  List<ui.LineMetrics> _lines = const [];

  List<ui.LineMetrics> linesFor(_LineSpec spec, double width) {
    if (spec == _spec && width == _width) return _lines;
    _painter?.dispose();
    final painter = _painter = TextPainter(
      text: TextSpan(text: spec.text, style: spec.style),
      maxLines: spec.maxLines,
      ellipsis: spec.ellipsis,
      textAlign: spec.textAlign,
      textDirection: spec.textDirection,
      textScaler: spec.textScaler,
      textWidthBasis: spec.textWidthBasis,
      textHeightBehavior: spec.textHeightBehavior,
    )..layout(minWidth: width, maxWidth: width);
    _spec = spec;
    _width = width;
    return _lines = painter.computeLineMetrics();
  }

  void dispose() => _painter?.dispose();
}

/// Draws the strike line over the text, from each line's start edge, line after line.
class _StrikePainter extends CustomPainter {
  _StrikePainter({
    required this.layout,
    required this.spec,
    required this.progress,
    required this.fade,
    required this.color,
    required this.thickness,
  });

  final _LineLayout layout;
  final _LineSpec spec;
  final double progress;
  final bool fade;
  final Color color;
  final double thickness;

  /// Where a line's strike sits, like CSS `top: 54%` with a `border-top`: its top edge at
  /// 54% of the line's box, so its centre half a [thickness] lower.
  double _strikeY(ui.LineMetrics line) {
    final top = line.baseline - line.ascent;
    return top + 0.54 * (line.ascent + line.descent) + thickness / 2;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final lines = layout.linesFor(spec, size.width);
    final total = lines.fold<double>(0, (sum, line) => sum + line.width);
    if (total <= 0) return;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = thickness
      ..strokeCap = StrokeCap.round
      ..color = fade ? color.withValues(alpha: color.a * progress) : color;
    final rtl = spec.textDirection == TextDirection.rtl;
    var left = fade ? total : total * progress;
    for (final line in lines) {
      if (left <= 0) break;
      final length = left < line.width ? left : line.width;
      final y = _strikeY(line);
      final start = rtl ? line.left + line.width : line.left;
      final end = rtl ? start - length : start + length;
      canvas.drawLine(Offset(start, y), Offset(end, y), paint);
      left -= line.width;
    }
  }

  @override
  bool shouldRepaint(_StrikePainter oldDelegate) =>
      oldDelegate.spec != spec ||
      oldDelegate.progress != progress ||
      oldDelegate.fade != fade ||
      oldDelegate.color != color ||
      oldDelegate.thickness != thickness;
}
