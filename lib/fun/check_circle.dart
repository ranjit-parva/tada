import 'dart:math' as math;

import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/widgets.dart';

import 'package:tada/fun/calm.dart';

/// Called when a [TadaCheck] is tapped, with the new [value] and the check's centre in
/// global coordinates: the `origin` for `Celebrations.taskCompleted`.
typedef CheckChanged = void Function(bool value, Offset origin);

/// The animated check box for a task: look B's glossy bubble.
///
/// A press squashes it to 1.18 x 0.84 under the finger. A tick fills it from the centre
/// with [color] (a glossy highlight on top), springs it 0.84 -> 1.3 -> 1 and pops the white
/// mark in with a little overshoot. Unticking drains the fill and shrinks the mark. In calm
/// mode it simply cross-fades in 120 ms.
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
    this.color = const Color(0xFF7C5CFF),
    this.idleColor,
    this.checkColor,
    this.size = 28,
    this.tapTargetSize = 48,
    this.strokeWidth,
    this.cornerRadius,
    this.pulse = false,
    this.calm,
    this.semanticLabel,
  });

  /// Whether the task is done.
  final bool value;

  /// Called on tap with the new value and the check's centre in global coordinates.
  /// Null disables the check, which is then drawn at 40% opacity.
  final CheckChanged? onChanged;

  /// Called with the check's centre (global) once a press turns out to be a tap: at once
  /// outside a scrolling list, after 100 ms or at release inside one, so a scroll that
  /// starts here stays silent. The hook for the squish sound and haptic.
  final void Function(Offset origin)? onPressDown;

  /// The fill when done, and the empty ring unless [idleColor] is given: the list's colour.
  final Color color;

  /// The ring when not done; defaults to [color], as look B draws it.
  final Color? idleColor;

  /// The mark; defaults to white.
  final Color? checkColor;

  /// The visual diameter in logical pixels.
  final double size;

  /// The side of the square that takes taps, centred on the check; never less than [size].
  final double tapTargetSize;

  /// The ring's stroke width; defaults to 2.5 at [size] 28, in proportion.
  final double? strokeWidth;

  /// Null draws a circle; a value draws a rounded square with this corner radius.
  final double? cornerRadius;

  /// Whether ticking also sends a ring pulse out of the check (off in look B).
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

  /// The fill's scale about the centre, 0 to 1.
  final double fill;

  /// The mark's scale about the centre; overshoots past 1 as it pops in.
  final double mark;

  /// The opacity of the fill and the mark together; calm mode cross-fades with it.
  final double opacity;

  /// The ring pulse's progress, 0 to 1, or null when there is none.
  final double? pulse;
}

class _TadaCheckState extends State<TadaCheck> with TickerProviderStateMixin {
  static const _checkTime = Duration(milliseconds: 440);
  static const _uncheckTime = Duration(milliseconds: 160);
  static const _calmTime = Duration(milliseconds: 120);
  static const _pressTime = Duration(milliseconds: 90);

  /// The press squash, look B's `scale(1.18, .84)`.
  static const _squashX = 1.18;
  static const _squashY = 0.84;

  /// The mark's pop: `cubic-bezier(.34, 1.4, .64, 1)`, per keyframe as CSS applies it.
  static const _popCurve = Cubic(0.34, 1.4, 0.64, 1);

  // The controllers keep their durations under the platform's reduce-motion setting:
  // calm mode (resolveCalm) decides that, and `calm: false` means the full motion.

  /// 0 (round) to 1 (squashed under the finger).
  late final AnimationController _press = AnimationController(
    vsync: this,
    animationBehavior: AnimationBehavior.preserve,
    duration: _pressTime,
  );

  /// The tick or untick timeline; see [_look] and [_boxScale].
  late final AnimationController _run =
      AnimationController(
        vsync: this,
        animationBehavior: AnimationBehavior.preserve,
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed) _mode = _Run.settled;
      });

  late final Listenable _repaint = Listenable.merge([_press, _run]);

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

  /// The box's scale when the tick started (the squash, if a finger was down).
  Size _fromScale = const Size(1, 1);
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
    _press.dispose();
    _run.dispose();
    super.dispose();
  }

  /// The box's scale right now, as (x, y).
  Size get _boxScale {
    if (_mode == _Run.checking && !_calmRun) {
      return _springKeyframes(_run.value * _checkTime.inMilliseconds);
    }
    final p = _press.value;
    return Size(1 + (_squashX - 1) * p, 1 + (_squashY - 1) * p);
  }

  /// Look B's tick keyframes over 440 ms: from the squash to 0.84 at 10%, 1.3 at 50%,
  /// 0.95 at 78% and 1. Each leg eases in and out, so the box turns round smoothly at every
  /// extreme, like the spring (k380 d12) it stands for.
  Size _springKeyframes(double ms) {
    final t = _unit(ms / _checkTime.inMilliseconds);
    const stops = [0.0, 0.1, 0.5, 0.78, 1.0];
    const values = [0.84, 0.84, 1.3, 0.95, 1.0];
    for (var i = 0; i < stops.length - 1; i++) {
      if (t <= stops[i + 1]) {
        final k = Curves.easeInOutSine.transform(
          (t - stops[i]) / (stops[i + 1] - stops[i]),
        );
        if (i == 0) {
          // The first leg starts from wherever the press left the box.
          return Size(
            _lerp(_fromScale.width, values[1], k),
            _lerp(_fromScale.height, values[1], k),
          );
        }
        final v = _lerp(values[i], values[i + 1], k);
        return Size(v, v);
      }
    }
    return const Size(1, 1);
  }

  /// The mark's pop from [from]: to 1.25 at 60% of 260 ms, then to 1, each leg on
  /// [_popCurve] (it overshoots a little both ways).
  static double _markPop(double ms, double from) {
    if (ms <= 0) return from;
    const total = 260.0;
    final t = _unit(ms / total);
    if (t < 0.6) return _lerp(from, 1.25, _popCurve.transform(t / 0.6));
    if (t < 1) return _lerp(1.25, 1, _popCurve.transform((t - 0.6) / 0.4));
    return 1;
  }

  /// The check's look right now.
  _Look get _look {
    final t = _run.value;
    switch (_mode) {
      case _Run.settled:
        return _target ? _Look.done : _Look.empty;
      case _Run.checking:
        if (_calmRun) {
          return _Look(
            fill: 1,
            mark: 1,
            opacity: _from.fill > 0 ? _lerp(_from.opacity, 1, t) : t,
          );
        }
        final ms = t * _checkTime.inMilliseconds;
        return _Look(
          fill: _lerp(_from.fill, 1, Curves.easeOut.transform(_unit(ms / 120))),
          mark: _markPop(ms - 30, _from.mark),
          opacity: _lerp(_from.opacity, 1, _unit(ms / 120)),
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
        final drain = 1 - Curves.easeIn.transform(t);
        return _Look(
          fill: _from.fill * drain,
          mark: _from.mark * drain,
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
    if (value && !calm) {
      // The keyframes take over the box's scale from the squash.
      final p = _press.value;
      _fromScale = Size(1 + (_squashX - 1) * p, 1 + (_squashY - 1) * p);
      _press.value = 0;
    } else if (_press.value != 0) {
      _press.animateBack(0, duration: _pressTime, curve: Curves.easeOut);
    }
    _run.forward(from: 0);
  }

  void _handleTap() {
    final onChanged = widget.onChanged;
    if (onChanged == null) return;
    final next = !_target;
    final origin = _origin();
    setState(() => _runTo(next));
    onChanged(next, origin);
  }

  /// The finger (or the mouse's main button) went down: squash at once, before the gesture
  /// arena decides between a tap and the list's scroll, as the prototype does on
  /// `pointerdown`. The squish sound and buzz ([TadaCheck.onPressDown]) wait for the arena
  /// to call it a tap, so a scroll that starts on a check box stays silent.
  void _handlePointerDown(PointerDownEvent event) {
    if (event.buttons & kPrimaryButton == 0) return;
    if (!resolveCalm(context, widget.calm)) {
      _press.animateTo(1, duration: _pressTime, curve: Curves.easeOut);
    }
  }

  /// The finger lifted or the gesture ended. A tap that follows in the same event still
  /// reads the squash ([_runTo] takes over the scale); otherwise the box springs back.
  void _release() {
    if (_press.value != 0 && _mode != _Run.checking) {
      _press.animateBack(0, duration: _pressTime, curve: Curves.easeOut);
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
    final side = math.max(widget.tapTargetSize, widget.size);
    Widget check = CustomPaint(
      size: Size.square(side),
      painter: _CheckPainter(
        this,
        color: widget.color,
        idleColor: widget.idleColor ?? widget.color,
        markColor: widget.checkColor ?? const Color(0xFFFFFFFF),
        size: widget.size,
        strokeWidth: widget.strokeWidth ?? widget.size * 2.5 / 28,
        cornerRadius: widget.cornerRadius,
        focused: _focused && enabled,
      ),
    );
    check = GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTapDown: enabled && widget.onPressDown != null
          ? (_) => widget.onPressDown!(_origin())
          : null,
      onTapCancel: enabled ? _release : null,
      onTap: enabled ? _handleTap : null,
      child: check,
    );
    check = Listener(
      onPointerDown: enabled ? _handlePointerDown : null,
      onPointerUp: enabled ? (_) => _release() : null,
      onPointerCancel: enabled ? (_) => _release() : null,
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

  /// Scales the canvas by ([sx], [sy]) about [center].
  static void _scaleAbout(Canvas canvas, Offset center, double sx, double sy) {
    canvas
      ..translate(center.dx, center.dy)
      ..scale(sx, sy)
      ..translate(-center.dx, -center.dy);
  }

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

    // The optional pulse grows from the box's edge to 2.1 x its radius, unscaled.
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

    final scale = _state._boxScale;
    canvas.save();
    _scaleAbout(canvas, center, scale.width, scale.height);

    // The empty ring; it fades as the fill grows over it.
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

    // The fill: the whole shape scaled about the centre, with its gloss.
    if (look.fill > 0 && look.opacity > 0) {
      final o = look.opacity;
      canvas.save();
      _scaleAbout(canvas, center, look.fill, look.fill);
      canvas.drawRRect(
        shape,
        Paint()..color = color.withValues(alpha: color.a * o),
      );
      // A soft shade low on the right...
      final shadeCenter = box.topLeft + Offset(size * 0.6, size * 0.7);
      canvas.drawRRect(
        shape,
        Paint()
          ..shader =
              RadialGradient(
                colors: [
                  const Color(0xFF000000).withValues(alpha: 0.12 * o),
                  const Color(0x00000000),
                ],
              ).createShader(
                Rect.fromCircle(center: shadeCenter, radius: size * 0.6),
              ),
      );
      // ...and a hard white highlight high on the left.
      canvas.drawCircle(
        box.topLeft + Offset(size * 0.32, size * 0.26),
        size * 0.12,
        Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.75 * o),
      );
      canvas.restore();
    }

    // The mark: drawn whole, popped in by scale.
    if (look.mark > 0 && look.opacity > 0) {
      final unit = size / 24;
      final path = Path()
        ..moveTo(box.left + 6.5 * unit, box.top + 12.6 * unit)
        ..lineTo(box.left + 10.3 * unit, box.top + 16.4 * unit)
        ..lineTo(box.left + 17.7 * unit, box.top + 8.0 * unit);
      canvas.save();
      _scaleAbout(canvas, center, look.mark, look.mark);
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.4 * unit
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = markColor.withValues(alpha: markColor.a * look.opacity),
      );
      canvas.restore();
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
