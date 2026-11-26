import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'particles.dart';

/// Where every celebration draws: one layer per [Overlay], above the app, ignoring
/// pointers, so rows can change or vanish underneath and taps go straight through.
///
/// Effects run on the layer's own clock, driven by one ticker that only runs while
/// something is on screen; the overlay entry is removed again when the layer goes idle.
/// No timers, so widget tests settle with `pumpAndSettle`.
class FunLayer extends ChangeNotifier {
  FunLayer._(this._overlay);

  static final Expando<FunLayer> _layers = Expando('FunLayer');

  /// The layer on [context]'s root overlay, made on first use; null without an overlay.
  static FunLayer? of(BuildContext context) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null || !overlay.mounted) return null;
    return _layers[overlay] ??= FunLayer._(overlay);
  }

  final OverlayState _overlay;

  /// The particles of every burst on this layer.
  final ParticleSystem particles = ParticleSystem();

  /// Emoji pictures for emoji particles.
  final EmojiCache emoji = EmojiCache();

  final List<FunEffect> _pending = [];
  final List<FunEffect> _active = [];
  OverlayEntry? _entry;
  bool _inserted = false;
  _FunLayerViewState? _view;
  double _now = 0;
  bool _disposed = false;

  static const double _maxStep = 1 / 30;

  /// Seconds on the layer's clock.
  double get now => _now;

  /// Whether nothing is running or waiting.
  bool get isIdle => _pending.isEmpty && _active.isEmpty && particles.isEmpty;

  /// The effects waiting for their start or running, for tests.
  int get effectCount => _pending.length + _active.length;

  /// The overlay's size and position, to turn global positions into layer positions.
  RenderBox? get _box {
    final box = _overlay.context.findRenderObject();
    return box is RenderBox && box.hasSize ? box : null;
  }

  /// The layer's size (the screen, usually), or [Size.zero] before layout.
  Size get size => _box?.size ?? Size.zero;

  /// [global] (for example a check box's centre) in the layer's coordinates.
  Offset toLocal(Offset global) => _box?.globalToLocal(global) ?? global;

  /// Adds [effect], starting [delay] from now.
  void add(FunEffect effect, {Duration delay = Duration.zero}) {
    if (_disposed) return;
    effect._startAt =
        _now + delay.inMicroseconds / Duration.microsecondsPerSecond;
    _pending.add(effect);
    _wake();
  }

  /// Runs [action] after [delay] on the layer's clock.
  void after(Duration delay, VoidCallback action) =>
      add(CallbackEffect(action), delay: delay);

  void _wake() {
    if (_entry == null) {
      final entry = _entry = OverlayEntry(
        builder: (_) => _FunLayerView(layer: this),
      );
      void insert() {
        if (_entry == entry && _overlay.mounted && !_disposed) {
          _overlay.insert(entry);
          _inserted = true;
        }
      }

      // Inserting rebuilds the overlay, which isn't allowed in the middle of a build.
      if (SchedulerBinding.instance.schedulerPhase ==
          SchedulerPhase.persistentCallbacks) {
        SchedulerBinding.instance.addPostFrameCallback((_) => insert());
      } else {
        insert();
      }
    }
    _view?._ensureTicking();
  }

  /// Moves everything on by [dt] seconds. Returns false once idle.
  bool _advance(double dt) {
    _now += dt;
    for (var i = 0; i < _pending.length;) {
      final effect = _pending[i];
      if (effect._startAt <= _now) {
        _pending.removeAt(i);
        _active.add(effect);
        effect.start(this);
      } else {
        i++;
      }
    }
    // Physics in small steps, so a long frame doesn't fling particles off course.
    for (var left = dt; left > 0; left -= _maxStep) {
      particles.update(math.min(left, _maxStep));
    }
    _active.removeWhere((effect) {
      final done = effect.isDone(_now - effect._startAt);
      if (done) effect.dispose();
      return done;
    });
    notifyListeners();
    if (!isIdle) return true;
    _now = 0;
    _removeEntry();
    return false;
  }

  void _removeEntry() {
    final entry = _entry;
    _entry = null;
    _view = null; // it goes with the entry; a new effect makes a new one
    if (entry == null) return;
    if (_inserted) entry.remove();
    _inserted = false;
    entry.dispose();
  }

  void _paint(Canvas canvas, Size size) {
    void paintAt(FunDepth depth) {
      for (final effect in _active) {
        if (effect.depth == depth) {
          effect.paint(canvas, size, _now - effect._startAt);
        }
      }
    }

    paintAt(FunDepth.below);
    particles.paint(canvas);
    paintAt(FunDepth.above);
    paintAt(FunDepth.top);
  }

  @override
  void dispose() {
    _disposed = true;
    for (final effect in [..._pending, ..._active]) {
      effect.dispose();
    }
    _pending.clear();
    _active.clear();
    particles.particles.clear();
    _removeEntry();
    emoji.dispose();
    super.dispose();
  }
}

class _FunLayerView extends StatefulWidget {
  const _FunLayerView({required this.layer});

  final FunLayer layer;

  @override
  State<_FunLayerView> createState() => _FunLayerViewState();
}

class _FunLayerViewState extends State<_FunLayerView>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    widget.layer._view = this;
    _ensureTicking();
  }

  void _ensureTicking() {
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    if (widget.layer._view != this) {
      _ticker.stop();
      return;
    }
    // Effects keep real time (a sound due at 650 ms plays then); a stall of over a
    // second (a hidden tab) resumes where it left off instead of skipping to the end.
    final dt =
        ((elapsed - _last).inMicroseconds / Duration.microsecondsPerSecond)
            .clamp(0.0, 1.0);
    _last = elapsed;
    if (!widget.layer._advance(dt)) _ticker.stop();
  }

  @override
  void dispose() {
    if (widget.layer._view == this) widget.layer._view = null;
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _FunPainter(widget.layer),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _FunPainter extends CustomPainter {
  _FunPainter(this.layer) : super(repaint: layer);

  final FunLayer layer;

  @override
  void paint(Canvas canvas, Size size) => layer._paint(canvas, size);

  @override
  bool shouldRepaint(_FunPainter oldDelegate) => oldDelegate.layer != layer;
}

/// Where an effect paints: under the particles (washes, rings), over them (the piñata,
/// balloons), or on top of everything (words: stickers and the cleared-list line).
enum FunDepth {
  /// Under the particles.
  below,

  /// Over the particles.
  above,

  /// Over everything else.
  top,
}

/// Something that happens on a [FunLayer]: a burst, a ring, a wash, a label, a sound cue.
abstract class FunEffect {
  double _startAt = 0;

  /// Where it paints relative to the particles.
  FunDepth get depth => FunDepth.below;

  /// Called once when its start time comes.
  void start(FunLayer layer) {}

  /// Whether it has finished, [t] seconds after its start.
  bool isDone(double t);

  /// Paints it [t] seconds after its start.
  void paint(Canvas canvas, Size size, double t) {}

  /// Frees what it holds, such as text layouts.
  void dispose() {}
}

/// Runs a callback when its time comes (delayed sounds and haptics).
class CallbackEffect extends FunEffect {
  CallbackEffect(this.action);

  final VoidCallback action;

  @override
  void start(FunLayer layer) {
    try {
      action();
    } catch (_) {
      // Fire and forget: a failed sound or haptic must not stop the show.
    }
  }

  @override
  bool isDone(double t) => true;
}

/// Launches a particle burst when its time comes.
class BurstEffect extends FunEffect {
  BurstEffect(
    this.spec, {
    required this.origin,
    this.area,
    required this.palette,
    this.count,
    this.devicePixelRatio = 1,
  });

  final BurstSpec spec;
  final Offset origin;
  final Rect? area;
  final List<Color> palette;
  final int? count;
  final double devicePixelRatio;

  @override
  void start(FunLayer layer) {
    layer.particles.emit(
      spec,
      origin: origin,
      area: area,
      palette: palette,
      count: count,
      emoji: layer.emoji,
      devicePixelRatio: devicePixelRatio,
    );
  }

  @override
  bool isDone(double t) => true;
}

/// A ring that expands from a point and fades: a shockwave.
class RingEffect extends FunEffect {
  RingEffect({
    required this.center,
    required this.color,
    this.from = 12,
    this.to = 56,
    this.width = 3,
    this.opacity = 0.55,
    this.duration = 0.45,
  });

  final Offset center;
  final Color color;
  final double from, to, width, opacity, duration;
  final Paint _paint = Paint()..style = PaintingStyle.stroke;

  @override
  bool isDone(double t) => t >= duration;

  @override
  void paint(Canvas canvas, Size size, double t) {
    final k = Curves.easeOutCubic.transform((t / duration).clamp(0.0, 1.0));
    _paint
      ..color = color.withValues(alpha: color.a * opacity * (1 - k))
      ..strokeWidth = width * (1 - 0.7 * k);
    canvas.drawCircle(center, from + (to - from) * k, _paint);
  }
}

/// A full-screen wash of colour: radial from [center], or a top-to-bottom gradient.
class WashEffect extends FunEffect {
  WashEffect({
    required this.color,
    this.center,
    this.opacity = 0.2,
    this.fadeIn = 0.12,
    this.hold = 0.1,
    this.fadeOut = 0.5,
  });

  final Color color;

  /// Radial from here; null for a gradient that deepens towards the bottom.
  final Offset? center;
  final double opacity, fadeIn, hold, fadeOut;

  @override
  bool isDone(double t) => t >= fadeIn + hold + fadeOut;

  @override
  void paint(Canvas canvas, Size size, double t) {
    final double k;
    if (t < fadeIn) {
      k = Curves.easeOut.transform(t / fadeIn);
    } else if (t < fadeIn + hold) {
      k = 1;
    } else {
      k =
          1 -
          Curves.easeIn.transform(
            ((t - fadeIn - hold) / fadeOut).clamp(0.0, 1.0),
          );
    }
    if (k <= 0) return;
    final rect = Offset.zero & size;
    final strong = color.withValues(alpha: opacity * k);
    final clear = color.withValues(alpha: 0);
    final center = this.center;
    final Shader shader;
    if (center != null) {
      final radius = size.longestSide * 1.1;
      shader = RadialGradient(
        center: Alignment(
          size.width == 0 ? 0 : center.dx / size.width * 2 - 1,
          size.height == 0 ? 0 : center.dy / size.height * 2 - 1,
        ),
        radius: radius / size.shortestSide.clamp(1, double.infinity),
        colors: [
          strong,
          strong.withValues(alpha: opacity * k * 0.45),
          clear,
        ],
        stops: const [0, 0.35, 1],
      ).createShader(rect);
    } else {
      shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [clear, strong],
      ).createShader(rect);
    }
    canvas.drawRect(rect, Paint()..shader = shader);
  }
}

/// Look B's sticker: a white pill with a coloured border and a short line, tilted, that
/// pops in, floats up and fades.
class StickerEffect extends FunEffect {
  StickerEffect({
    required String text,
    required this.anchor,
    required this.border,
    required TextStyle style,
    this.background = const Color(0xFFFFFFFF),
    this.tilt = -8 * math.pi / 180,
    this.overshoot = 1.1,
    this.life = 0.9,
    this.rise = 24,
    this.bounds,
    TextScaler textScaler = TextScaler.noScaling,
  }) : _text = TextPainter(
         text: TextSpan(text: text, style: style),
         textDirection: TextDirection.ltr,
         maxLines: 1,
         textScaler: textScaler,
       )..layout();

  /// The sticker's left end, vertically centred (it may shift to stay in [bounds]).
  final Offset anchor;

  /// The border colour (the list's).
  final Color border;
  final Color background;

  /// The tilt in radians (-8 degrees).
  final double tilt;

  /// The scale it pops to before settling at 1.
  final double overshoot;

  /// Seconds on screen, and how far it floats up while fading.
  final double life, rise;

  /// Keep it inside this rect (the screen, minus a margin).
  final Rect? bounds;
  final TextPainter _text;
  final Paint _paint = Paint()..isAntiAlias = true;

  static const double _padX = 14, _padY = 6;

  @override
  FunDepth get depth => FunDepth.top;

  @override
  bool isDone(double t) => t >= life;

  @override
  void paint(Canvas canvas, Size size, double t) {
    final width = _text.width + _padX * 2 + 4;
    final height = _text.height + _padY * 2 + 4;
    // Pops in over the first third (easeOutBack-like), rests, then floats up and fades.
    final popEnd = life / 3;
    final double scale;
    if (t < popEnd * 0.9) {
      scale = overshoot * Curves.easeOutCubic.transform(t / (popEnd * 0.9));
    } else if (t < popEnd * 1.5) {
      scale =
          overshoot +
          (1 - overshoot) *
              Curves.easeInOut.transform(
                ((t - popEnd * 0.9) / (popEnd * 0.6)).clamp(0.0, 1.0),
              );
    } else {
      scale = 1;
    }
    final out = ((t - popEnd * 1.5) / (life - popEnd * 1.5)).clamp(0.0, 1.0);
    final alpha =
        (t / (popEnd * 0.6)).clamp(0.0, 1.0) *
        (1 - Curves.easeIn.transform(out));
    if (alpha <= 0 || scale <= 0) return;

    var center = Offset(
      anchor.dx + width / 2,
      anchor.dy - rise * Curves.easeOut.transform(out),
    );
    final bounds = this.bounds;
    if (bounds != null) {
      center = Offset(
        center.dx.clamp(
          bounds.left + width / 2,
          math.max(bounds.left + width / 2, bounds.right - width / 2),
        ),
        center.dy,
      );
    }
    final pill = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: width, height: height),
      Radius.circular(height / 2),
    );
    canvas
      ..save()
      ..translate(center.dx, center.dy)
      ..rotate(tilt)
      ..scale(scale);
    canvas.saveLayer(
      pill.outerRect.inflate(24),
      Paint()..color = Color.fromRGBO(0, 0, 0, alpha),
    );
    canvas.drawRRect(
      pill.shift(const Offset(0, 4)),
      _paint
        ..color = const Color(0x2E000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );
    _paint.maskFilter = null;
    canvas
      ..drawRRect(pill, _paint..color = border)
      ..drawRRect(pill.deflate(2), _paint..color = background);
    _text.paint(canvas, Offset(-_text.width / 2, -_text.height / 2));
    canvas
      ..restore()
      ..restore();
  }

  @override
  void dispose() => _text.dispose();
}

/// The jackpot's piñata: a big creature emoji bounces up from the bottom edge to the
/// middle, wiggles, swells and bursts (the burst itself is separate effects at 1.45 s).
class PinataEffect extends FunEffect {
  PinataEffect({required this.image, required this.screen});

  /// The creature, drawn 96 px square.
  final ui.Image? image;

  /// The layer's size.
  final Size screen;
  final Paint _paint = Paint()..filterQuality = FilterQuality.medium;

  static const double duration = 1.5;
  static const double side = 96;

  // The prototype's keyframes: progress, rise (px on a 915 px screen), scale, turn (deg),
  // opacity.
  static const List<(double, double, double, double, double)> _keys = [
    (0, 1000, 0.7, 0, 1),
    (0.5, 440, 1.15, 0, 1),
    (0.68, 400, 1, -14, 1),
    (0.82, 400, 1, 14, 1),
    (0.95, 400, 1.3, 0, 1),
    (1, 400, 1.6, 0, 0),
  ];

  @override
  FunDepth get depth => FunDepth.above;

  @override
  bool isDone(double t) => t >= duration;

  @override
  void paint(Canvas canvas, Size size, double t) {
    final image = this.image;
    if (image == null) return;
    final k = (t / duration).clamp(0.0, 1.0);
    var i = 0;
    while (i < _keys.length - 2 && k > _keys[i + 1].$1) {
      i++;
    }
    final a = _keys[i];
    final b = _keys[i + 1];
    var u = ((k - a.$1) / (b.$1 - a.$1)).clamp(0.0, 1.0);
    if (i == 0) u = Curves.easeOutCubic.transform(u); // the springy rise
    double lerp(double x, double y) => x + (y - x) * u;
    final rise = lerp(a.$2, b.$2);
    final scale = lerp(a.$3, b.$3);
    final turn = lerp(a.$4, b.$4) * math.pi / 180;
    final opacity = lerp(a.$5, b.$5);
    if (opacity <= 0) return;
    final y = (rise + side / 2) * screen.height / 915;
    _paint.color = Color.fromRGBO(255, 255, 255, opacity);
    canvas
      ..save()
      ..translate(screen.width / 2, y)
      ..rotate(turn)
      ..scale(scale)
      ..drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        Rect.fromCenter(center: Offset.zero, width: side, height: side),
        _paint,
      )
      ..restore();
  }

  /// Where it bursts, in layer coordinates.
  static Offset burstPoint(Size screen) =>
      Offset(screen.width / 2, (400 + side / 2) * screen.height / 915);
}

/// One balloon of a cleared list: it rises from below the screen with a sway and pops
/// near the top (the pop itself is separate effects at its end).
class BalloonEffect extends FunEffect {
  BalloonEffect({
    required this.left,
    required this.top,
    required this.color,
    required this.duration,
    required this.sway,
    required this.screen,
  });

  /// Where its 44 x 100 box ends up: left edge (before the sway) and top.
  final double left, top;
  final Color color;

  /// Seconds of flight, and the sway's reach in px.
  final double duration, sway;
  final Size screen;
  final Paint _fill = Paint()..isAntiAlias = true;

  static final Paint _string = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.4
    ..color = const Color(0xFF9A94B0);
  static final Path _knot = Path()
    ..moveTo(22, 54)
    ..lineTo(18, 61)
    ..lineTo(26, 61)
    ..close();
  static final Path _stringPath = Path()
    ..moveTo(22, 61)
    ..cubicTo(14, 69, 30, 75, 22, 83)
    ..cubicTo(14, 91, 30, 93, 22, 99);

  /// The horizontal offset of the sway at progress [p].
  static double swayAt(double sway, double p) =>
      p < 0.5 ? sway * p / 0.5 : sway - 2 * sway * (p - 0.5) / 0.5;

  /// The centre of the balloon's body when it pops.
  Offset get popPoint => Offset(left + swayAt(sway, 1) + 22, top + 26);

  @override
  FunDepth get depth => FunDepth.above;

  @override
  bool isDone(double t) => t >= duration;

  @override
  void paint(Canvas canvas, Size size, double t) {
    final p = Curves.easeOut.transform((t / duration).clamp(0.0, 1.0));
    final start = screen.height + 65;
    final y = start + (top - start) * p;
    final x = left + swayAt(sway, p);
    canvas
      ..save()
      ..translate(x, y)
      ..drawPath(_knot, _fill..color = color)
      ..drawPath(_stringPath, _string)
      ..drawOval(const Rect.fromLTWH(0, -1, 44, 54), _fill..color = color)
      ..save()
      ..translate(13, 15)
      ..rotate(25 * math.pi / 180)
      ..drawOval(
        const Rect.fromLTWH(-5, -8, 10, 16),
        _fill..color = const Color(0x8CFFFFFF),
      )
      ..restore()
      ..restore();
  }
}

/// A cleared list's big line and a smaller one, centred: they pop in, hold and fade.
class ClearedTextEffect extends FunEffect {
  ClearedTextEffect({
    required String title,
    required String line,
    required TextStyle titleStyle,
    required TextStyle lineStyle,
    required this.center,
    this.duration = 3.4,
    TextScaler textScaler = TextScaler.noScaling,
    double maxWidth = 340,
  }) : _title = TextPainter(
         text: TextSpan(text: title, style: titleStyle),
         textDirection: TextDirection.ltr,
         textAlign: TextAlign.center,
         maxLines: 2,
         textScaler: textScaler,
       )..layout(maxWidth: maxWidth),
       _line = TextPainter(
         text: TextSpan(text: line, style: lineStyle),
         textDirection: TextDirection.ltr,
         textAlign: TextAlign.center,
         maxLines: 2,
         textScaler: textScaler,
       )..layout(maxWidth: maxWidth);

  final Offset center;
  final double duration;
  final TextPainter _title, _line;

  static const Curve _pop = Cubic(0.34, 1.56, 0.64, 1);

  @override
  FunDepth get depth => FunDepth.top;

  @override
  bool isDone(double t) => t >= duration;

  @override
  void paint(Canvas canvas, Size size, double t) {
    final k = (t / duration).clamp(0.0, 1.0);
    final double alpha;
    final double scale;
    if (k < 0.15) {
      alpha = Curves.easeOut.transform(k / 0.15);
      scale = 0.6 + 0.4 * _pop.transform(k / 0.15);
    } else if (k < 0.85) {
      alpha = 1;
      scale = 1;
    } else {
      alpha = 1 - Curves.easeIn.transform((k - 0.85) / 0.15);
      scale = 1;
    }
    if (alpha <= 0) return;
    const gap = 6.0;
    final height = _title.height + gap + _line.height;
    final width = math.max(_title.width, _line.width);
    final box = Rect.fromCenter(
      center: Offset.zero,
      width: width,
      height: height,
    );
    canvas
      ..save()
      ..translate(center.dx, center.dy)
      ..scale(scale)
      ..saveLayer(
        box.inflate(40),
        Paint()..color = Color.fromRGBO(0, 0, 0, alpha),
      );
    _title.paint(canvas, Offset(-_title.width / 2, box.top));
    _line.paint(
      canvas,
      Offset(-_line.width / 2, box.top + _title.height + gap),
    );
    canvas
      ..restore()
      ..restore();
  }

  @override
  void dispose() {
    _title.dispose();
    _line.dispose();
  }
}
