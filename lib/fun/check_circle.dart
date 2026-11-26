import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';

import 'package:tada/fun/calm.dart';

/// Called when a [TadaCheck] is tapped, with the new [value] and the check's centre in
/// global coordinates: the `origin` for `Celebrations.taskCompleted`.
typedef CheckChanged = void Function(bool value, Offset origin);

/// The animated check box for a task.
///
/// Ticking it squishes it under the finger, floods it with [color] from the centre, springs
/// it up to 1.18 and back, draws the mark on and sends a ring pulse out. Unticking drains
/// the fill and retracts the mark. In calm mode it simply cross-fades in 120 ms.
///
/// It animates at once on tap, before the parent rebuilds, so keep [value] in sync with the
/// task; a change of [value] from outside (an undo) animates back.
///
/// ```dart
/// TadaCheck(
///   value: task.done,
///   color: list.color,
///   calm: ref.watch(funSettingsProvider).calm,
///   onPressDown: (origin) => celebrations.checkPressed(context, origin: origin),
///   onChanged: (done, origin) { /* update the task, then celebrate from origin */ },
/// )
/// ```
class TadaCheck extends StatefulWidget {
  /// Creates a check box showing [value].
  const TadaCheck({
    super.key,
    required this.value,
    required this.onChanged,
    this.onPressDown,
    this.color = const Color(0xFF6C5CFF),
    this.idleColor,
    this.checkColor,
    this.size = 24,
    this.tapTargetSize = 48,
    this.strokeWidth,
    this.cornerRadius,
    this.pulse = true,
    this.calm,
    this.semanticLabel,
  });

  /// Whether the task is done.
  final bool value;

  /// Called on tap with the new value and the check's centre in global coordinates.
  /// Null disables the check, which is then drawn at 40% opacity.
  final CheckChanged? onChanged;

  /// Called when a finger goes down on the check, with its centre in global coordinates:
  /// the hook for a tiny tick sound or haptic.
  final void Function(Offset origin)? onPressDown;

  /// The fill when done: the list's colour.
  final Color color;

  /// The ring when not done; defaults to the ambient text colour at 38%.
  final Color? idleColor;

  /// The mark; defaults to white, or near-black when [color] is light.
  final Color? checkColor;

  /// The visual diameter in logical pixels.
  final double size;

  /// The side of the square that takes taps, centred on the check; never less than [size].
  final double tapTargetSize;

  /// The ring's stroke width; defaults to `size * 0.075`.
  final double? strokeWidth;

  /// Null draws a circle; a value draws a rounded square with this corner radius.
  final double? cornerRadius;

  /// Whether ticking sends a ring pulse out of the check.
  final bool pulse;

  /// Calm mode: `true` or `false` wins, `null` follows the platform's reduce-motion setting.
  final bool? calm;

  /// What screen readers call the check, for example the task's title.
  final String? semanticLabel;

  @override
  State<TadaCheck> createState() => _TadaCheckState();
}

/// Which way the check is animating.
enum _Run { settled, checking, unchecking }

/// What the check looks like at one moment.
class _Look {
  const _Look({
    required this.fill,
    required this.mark,
    this.opacity = 1,
    this.pulse,
  });

  static const empty = _Look(fill: 0, mark: 0);
  static const done = _Look(fill: 1, mark: 1);

  /// The fill disc's radius as a fraction of what covers the whole shape.
  final double fill;

  /// The drawn length of the mark, 0 to 1.
  final double mark;

  /// The opacity of the fill and the mark together; calm mode cross-fades with it.
  final double opacity;

  /// The ring pulse's progress, 0 to 1, or null when there is none.
  final double? pulse;
}

class _TadaCheckState extends State<TadaCheck> with TickerProviderStateMixin {
  static const _checkTime = Duration(milliseconds: 420);
  static const _uncheckTime = Duration(milliseconds: 160);
  static const _calmTime = Duration(milliseconds: 120);
  static const _pressedScale = 0.88;
  static const _spring = SpringDescription(
    mass: 1,
    stiffness: 500,
    damping: 18,
  );
  static final _tolerance = Tolerance(distance: 0.002, velocity: 0.05);

  /// The box's scale: squished by a press, sprung by a tick.
  late final AnimationController _scale = AnimationController.unbounded(
    vsync: this,
    value: 1,
  );

  /// The tick or untick timeline; see [_look].
  late final AnimationController _run = AnimationController(vsync: this)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed) _mode = _Run.settled;
    });

  late final Listenable _repaint = Listenable.merge([_scale, _run]);

  late final Map<Type, Action<Intent>> _actions = {
    ActivateIntent: CallbackAction<ActivateIntent>(
      onInvoke: (_) {
        _handleTap();
        return null;
      },
    ),
  };

  /// Where the check is heading: the value it shows once settled.
  late bool _target = widget.value;
  _Run _mode = _Run.settled;
  bool _calmRun = false;
  bool _pulseRun = false;
  _Look _from = _Look.empty;
  bool _focused = false;

  bool get _enabled => widget.onChanged != null;

  @override
  void didUpdateWidget(TadaCheck oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Follow the parent: an undo animates back. If the parent ignored a tap, the settled
    // check returns to the parent's value on its next rebuild.
    if (widget.value != oldWidget.value ||
        (_mode == _Run.settled && widget.value != _target)) {
      _runTo(widget.value);
    }
  }

  @override
  void dispose() {
    _scale.dispose();
    _run.dispose();
    super.dispose();
  }

  /// The check's look right now.
  _Look get _look {
    final t = _run.value;
    switch (_mode) {
      case _Run.settled:
        return _target ? _Look.done : _Look.empty;
      case _Run.checking:
        if (_calmRun) return _Look(fill: 1, mark: 1, opacity: t);
        final ms = t * _checkTime.inMilliseconds;
        return _Look(
          fill: _lerp(
            _from.fill,
            1,
            Curves.easeOutCubic.transform(_unit(ms / 140)),
          ),
          mark: _lerp(
            _from.mark,
            1,
            Curves.easeOutQuart.transform(_unit((ms - 40) / 180)),
          ),
          opacity: _lerp(_from.opacity, 1, t),
          pulse: _pulseRun ? Curves.easeOutCubic.transform(t) : null,
        );
      case _Run.unchecking:
        if (_calmRun) {
          return _Look(
            fill: _from.fill,
            mark: _from.mark,
            opacity: _from.opacity * (1 - t),
          );
        }
        return _Look(
          fill: _from.fill * (1 - Curves.easeInOutCubic.transform(t)),
          mark: _from.mark * (1 - Curves.easeInCubic.transform(t)),
          opacity: _from.opacity,
        );
    }
  }

  /// Starts the animation towards [value]; a no-op when already heading there.
  void _runTo(bool value) {
    if (value == _target) return;
    final calm = resolveCalm(context, widget.calm);
    _from = _look;
    _target = value;
    _calmRun = calm;
    _pulseRun = value && widget.pulse && !calm && _from.fill < 0.5;
    _mode = value ? _Run.checking : _Run.unchecking;
    _run.duration = calm ? _calmTime : (value ? _checkTime : _uncheckTime);
    _run.forward(from: 0);
    if (value && !calm) {
      // Spring from wherever the press left the box: a launch that peaks near 1.18.
      final start = _scale.value;
      final velocity = 6.7 - 14.2 * (start - 1);
      _scale.animateWith(
        SpringSimulation(_spring, start, 1, velocity, tolerance: _tolerance),
      );
    } else if (_scale.value != 1) {
      _scale.animateTo(1, duration: _uncheckTime, curve: Curves.easeOut);
    }
  }

  void _handleTap() {
    final onChanged = widget.onChanged;
    if (onChanged == null) return;
    final next = !_target;
    final origin = _origin();
    setState(() => _runTo(next));
    onChanged(next, origin);
  }

  void _handleTapDown(TapDownDetails details) {
    if (!resolveCalm(context, widget.calm)) {
      _scale.animateTo(
        _pressedScale,
        duration: const Duration(milliseconds: 80),
        curve: Curves.easeOut,
      );
    }
    widget.onPressDown?.call(_origin());
  }

  /// The finger left without a tick (a tap's spring takes over the scale otherwise).
  void _handleTapCancel() {
    if (_scale.value != 1) {
      _scale.animateTo(
        1,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
      );
    }
  }

  Offset _origin() {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return Offset.zero;
    return box.localToGlobal(box.size.center(Offset.zero));
  }

  @override
  Widget build(BuildContext context) {
    final enabled = _enabled;
    final ink =
        DefaultTextStyle.of(context).style.color ?? const Color(0xFF000000);
    final side = math.max(widget.tapTargetSize, widget.size);
    final markColor =
        widget.checkColor ??
        (widget.color.computeLuminance() > 0.6
            ? const Color(0xFF1C1B18)
            : const Color(0xFFFFFFFF));
    Widget check = CustomPaint(
      size: Size.square(side),
      painter: _CheckPainter(
        this,
        color: widget.color,
        idleColor: widget.idleColor ?? ink.withValues(alpha: ink.a * 0.38),
        markColor: markColor,
        size: widget.size,
        strokeWidth: widget.strokeWidth ?? widget.size * 0.075,
        cornerRadius: widget.cornerRadius,
        focused: _focused && enabled,
      ),
    );
    check = GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTapDown: enabled ? _handleTapDown : null,
      onTapCancel: enabled ? _handleTapCancel : null,
      onTap: enabled ? _handleTap : null,
      child: check,
    );
    check = FocusableActionDetector(
      enabled: enabled,
      mouseCursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
      actions: _actions,
      onShowFocusHighlight: (value) => setState(() => _focused = value),
      child: check,
    );
    return Semantics(
      container: true,
      checked: _target,
      enabled: enabled,
      label: widget.semanticLabel,
      onTap: enabled ? _handleTap : null,
      child: Opacity(opacity: enabled ? 1 : 0.4, child: check),
    );
  }
}

/// Paints the check from its state's current look, repainting on every animation tick
/// without rebuilding.
class _CheckPainter extends CustomPainter {
  _CheckPainter(
    this._state, {
    required this.color,
    required this.idleColor,
    required this.markColor,
    required this.size,
    required this.strokeWidth,
    required this.cornerRadius,
    required this.focused,
  }) : super(repaint: _state._repaint);

  final _TadaCheckState _state;
  final Color color;
  final Color idleColor;
  final Color markColor;
  final double size;
  final double strokeWidth;
  final double? cornerRadius;
  final bool focused;

  RRect _shape(Rect rect) => RRect.fromRectAndRadius(
    rect,
    Radius.circular(cornerRadius ?? rect.shortestSide / 2),
  );

  @override
  void paint(Canvas canvas, Size canvasSize) {
    final look = _state._look;
    final center = canvasSize.center(Offset.zero);
    final radius = size / 2;
    final box = Rect.fromCircle(center: center, radius: radius);
    final shape = _shape(box);

    if (focused) {
      canvas.drawRRect(
        shape.inflate(strokeWidth + 3),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = idleColor,
      );
    }

    // The pulse grows from the box's edge to 2.1 x its radius, unscaled by the spring.
    final pulse = look.pulse;
    if (pulse != null && pulse < 1) {
      canvas.drawRRect(
        shape.inflate(radius * 1.1 * pulse),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth * 1.6 * (1 - pulse) + 0.5
          ..color = color.withValues(alpha: color.a * 0.5 * (1 - pulse)),
      );
    }

    final scale = _state._scale.value;
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(scale);
    canvas.translate(-center.dx, -center.dy);

    // The idle ring fades as the fill reaches it.
    final covered = look.opacity * _smoothstep(0.6, 1, look.fill);
    if (covered < 1) {
      canvas.drawRRect(
        _shape(box.deflate(strokeWidth / 2)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..color = idleColor.withValues(alpha: idleColor.a * (1 - covered)),
      );
    }

    if (look.fill > 0 && look.opacity > 0) {
      canvas.save();
      canvas.clipRRect(shape);
      final reach = cornerRadius == null ? radius : radius * math.sqrt2;
      canvas.drawCircle(
        center,
        reach * look.fill,
        Paint()..color = color.withValues(alpha: color.a * look.opacity),
      );
      canvas.restore();
    }

    if (look.mark > 0 && look.opacity > 0) {
      final path = Path()
        ..moveTo(box.left + size * 0.28, box.top + size * 0.53)
        ..lineTo(box.left + size * 0.44, box.top + size * 0.68)
        ..lineTo(box.left + size * 0.74, box.top + size * 0.36);
      final metric = path.computeMetrics().first;
      canvas.drawPath(
        metric.extractPath(0, metric.length * look.mark),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = size * 0.1
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = markColor.withValues(alpha: markColor.a * look.opacity),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CheckPainter oldDelegate) =>
      oldDelegate._state != _state ||
      oldDelegate.color != color ||
      oldDelegate.idleColor != idleColor ||
      oldDelegate.markColor != markColor ||
      oldDelegate.size != size ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.cornerRadius != cornerRadius ||
      oldDelegate.focused != focused;
}

double _unit(double t) => t.clamp(0.0, 1.0);

double _lerp(double a, double b, double t) => a + (b - a) * t;

double _smoothstep(double edge0, double edge1, double x) {
  final t = _unit((x - edge0) / (edge1 - edge0));
  return t * t * (3 - 2 * t);
}
