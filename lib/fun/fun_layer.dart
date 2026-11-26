import 'dart:math' as math;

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

/// Whether an effect paints under the particles (washes, rings) or over them (labels).
enum FunDepth {
  /// Under the particles.
  below,

  /// Over the particles.
  above,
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

/// A short line of text in a pill that pops up, rises and fades; with an optional badge
/// in front of it (a combo's "x3").
class LabelEffect extends FunEffect {
  LabelEffect({
    required String text,
    required this.anchor,
    required TextStyle style,
    required this.background,
    String? badge,
    TextStyle? badgeStyle,
    this.badgeBackground,
    this.bounds,
    this.life = 1.15,
    this.rise = 28,
    this.tilt = 0,
    this.textScaler = TextScaler.noScaling,
  }) : _text = TextPainter(
         text: TextSpan(text: text, style: style),
         textDirection: TextDirection.ltr,
         maxLines: 1,
         textScaler: textScaler,
       )..layout(),
       _badge = badge == null
           ? null
           : (TextPainter(
               text: TextSpan(text: badge, style: badgeStyle ?? style),
               textDirection: TextDirection.ltr,
               maxLines: 1,
               textScaler: textScaler,
             )..layout());

  /// Where the pill's left end starts (it grows out of there, then rises).
  final Offset anchor;
  final Color background;
  final Color? badgeBackground;

  /// Keep the pill inside this rect (the screen, minus a margin).
  final Rect? bounds;
  final double life, rise, tilt;
  final TextScaler textScaler;
  final TextPainter _text;
  final TextPainter? _badge;
  final Paint _fill = Paint();

  @override
  FunDepth get depth => FunDepth.above;

  @override
  bool isDone(double t) => t >= life;

  @override
  void paint(Canvas canvas, Size size, double t) {
    final k = (t / life).clamp(0.0, 1.0);
    final pop = Curves.easeOutBack.transform((t / 0.24).clamp(0.0, 1.0));
    final scale = 0.4 + 0.6 * pop;
    final fade = k < 0.62
        ? 1.0
        : 1 - Curves.easeIn.transform((k - 0.62) / 0.38);
    final dy = -rise * Curves.easeOutCubic.transform(k);
    if (fade <= 0) return;

    const padX = 12.0;
    const padY = 6.0;
    const gap = 6.0;
    final badge = _badge;
    final badgeW = badge == null ? 0.0 : badge.width + 12;
    final width =
        _text.width + padX * 2 + (badge == null ? 0 : badgeW + gap - 6);
    final height = math.max(_text.height, badge?.height ?? 0) + padY * 2;
    // The pill grows out of its left end, which sits at the anchor.
    var left = anchor.dx;
    var middle = anchor.dy + dy;
    final bounds = this.bounds;
    if (bounds != null) {
      left = left.clamp(
        bounds.left,
        math.max(bounds.left, bounds.right - width),
      );
      middle = middle.clamp(
        bounds.top + height / 2,
        math.max(bounds.top + height / 2, bounds.bottom - height / 2),
      );
    }
    canvas
      ..save()
      ..translate(left, middle)
      ..rotate(tilt)
      ..scale(scale);
    final rect = Rect.fromLTWH(0, -height / 2, width, height);
    final pill = RRect.fromRectAndRadius(rect, Radius.circular(height / 2));
    canvas.drawRRect(
      pill.shift(const Offset(0, 3)),
      _fill
        ..color = const Color(0xFF000000).withValues(alpha: 0.12 * fade)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    _fill.maskFilter = null;
    canvas.drawRRect(
      pill,
      _fill..color = background.withValues(alpha: background.a * fade),
    );
    var x = rect.left + padX;
    if (badge != null) {
      final badgeRect = Rect.fromLTWH(
        rect.left + 4,
        rect.top + 4,
        badgeW,
        height - 8,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          badgeRect,
          Radius.circular(badgeRect.height / 2),
        ),
        _fill
          ..color = (badgeBackground ?? const Color(0xFFFFC93C)).withValues(
            alpha: fade,
          ),
      );
      _paintFaded(
        canvas,
        badge,
        Offset(badgeRect.center.dx - badge.width / 2, -badge.height / 2),
        fade,
      );
      x = badgeRect.right + gap;
    }
    _paintFaded(canvas, _text, Offset(x, -_text.height / 2), fade);
    canvas.restore();
  }

  static void _paintFaded(
    Canvas canvas,
    TextPainter painter,
    Offset at,
    double fade,
  ) {
    if (fade >= 0.999) {
      painter.paint(canvas, at);
      return;
    }
    final bounds = at & painter.size;
    canvas.saveLayer(
      bounds.inflate(2),
      Paint()..color = Color.fromRGBO(0, 0, 0, fade),
    );
    painter.paint(canvas, at);
    canvas.restore();
  }

  @override
  void dispose() {
    _text.dispose();
    _badge?.dispose();
  }
}

/// The big message of a cleared list: a card springs in with a check badge on its top
/// edge, then a title and a line.
class CardEffect extends FunEffect {
  CardEffect({
    required String title,
    required String subtitle,
    required this.color,
    required this.checkColor,
    required this.surface,
    required TextStyle titleStyle,
    required TextStyle subtitleStyle,
    required this.center,
    this.hold = 1.9,
    this.calm = false,
    this.textScaler = TextScaler.noScaling,
    double maxWidth = 320,
  }) : _title = TextPainter(
         text: TextSpan(text: title, style: titleStyle),
         textDirection: TextDirection.ltr,
         textAlign: TextAlign.center,
         maxLines: 2,
         textScaler: textScaler,
       )..layout(maxWidth: maxWidth),
       _subtitle = TextPainter(
         text: TextSpan(text: subtitle, style: subtitleStyle),
         textDirection: TextDirection.ltr,
         textAlign: TextAlign.center,
         maxLines: 2,
         textScaler: textScaler,
       )..layout(maxWidth: maxWidth);

  /// The badge's colour (the list's) and its check mark's.
  final Color color, checkColor;

  /// The card's colour.
  final Color surface;

  /// The middle of the card and badge together.
  final Offset center;

  /// Seconds fully shown.
  final double hold;

  /// Fade only: no spring, no badge pop.
  final bool calm;
  final TextScaler textScaler;
  final TextPainter _title, _subtitle;
  final Paint _paint = Paint()..isAntiAlias = true;
  final Paint _mark = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  static const double _badge = 72;
  static const double _in = 0.5;
  static const double _out = 0.45;

  @override
  FunDepth get depth => FunDepth.above;

  @override
  bool isDone(double t) => t >= _in + hold + _out;

  @override
  void paint(Canvas canvas, Size size, double t) {
    double phase(double start, double length) =>
        ((t - start) / length).clamp(0.0, 1.0);
    final out = phase(_in + hold, _out);
    final fade = 1 - Curves.easeIn.transform(out);
    if (fade <= 0) return;

    final cardIn = calm
        ? Curves.easeOut.transform(phase(0, 0.25))
        : Curves.easeOutBack.transform(phase(0, 0.36));
    final cardAlpha = Curves.easeOut.transform(phase(0, calm ? 0.25 : 0.18));
    final badgeIn = calm ? 1.0 : Curves.elasticOut.transform(phase(0.08, 0.7));
    final textIn = Curves.easeOutCubic.transform(phase(calm ? 0 : 0.16, 0.35));
    final subIn = Curves.easeOutCubic.transform(phase(calm ? 0 : 0.26, 0.35));

    const padX = 28.0;
    final double width = (math.max(_title.width, _subtitle.width) + padX * 2)
        .clamp(240.0, math.max(240.0, size.width - 32));
    final height = _badge / 2 + 18 + _title.height + 6 + _subtitle.height + 26;
    final top = center.dy - (height + _badge / 2) / 2 + _badge / 2;
    final card = Rect.fromLTWH(center.dx - width / 2, top, width, height);

    canvas.save();
    final scale = calm ? 1.0 : 0.9 + 0.1 * cardIn;
    final lift = calm ? 0.0 : 12 * Curves.easeIn.transform(out);
    canvas
      ..translate(center.dx, center.dy - lift)
      ..scale(scale)
      ..translate(-center.dx, -center.dy);

    final alpha = cardAlpha * fade;
    final rrect = RRect.fromRectAndRadius(card, const Radius.circular(28));
    canvas.drawRRect(
      rrect.shift(const Offset(0, 10)),
      _paint
        ..color = const Color(0xFF000000).withValues(alpha: 0.14 * alpha)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22),
    );
    _paint.maskFilter = null;
    canvas.drawRRect(
      rrect,
      _paint..color = surface.withValues(alpha: surface.a * alpha),
    );

    final badgeCenter = Offset(center.dx, top);
    final r = _badge / 2 * badgeIn;
    if (r > 0.5) {
      canvas.drawCircle(
        badgeCenter.translate(0, 6),
        r,
        _paint
          ..color = color.withValues(alpha: 0.4 * alpha)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
      );
      _paint.maskFilter = null;
      canvas.drawCircle(
        badgeCenter,
        r + 5,
        _paint..color = surface.withValues(alpha: alpha),
      );
      canvas.drawCircle(
        badgeCenter,
        r,
        _paint..color = color.withValues(alpha: alpha),
      );
      final mark = Path()
        ..moveTo(badgeCenter.dx - r * 0.42, badgeCenter.dy + r * 0.02)
        ..lineTo(badgeCenter.dx - r * 0.12, badgeCenter.dy + r * 0.32)
        ..lineTo(badgeCenter.dx + r * 0.46, badgeCenter.dy - r * 0.3);
      final draw = calm ? 1.0 : Curves.easeOutQuart.transform(phase(0.2, 0.3));
      _mark
        ..strokeWidth = r * 0.17
        ..color = checkColor.withValues(alpha: alpha);
      for (final metric in mark.computeMetrics()) {
        canvas.drawPath(metric.extractPath(0, metric.length * draw), _mark);
      }
    }

    void text(TextPainter painter, double y, double appear) {
      final a = appear * alpha;
      if (a <= 0) return;
      final at = Offset(
        center.dx - painter.width / 2,
        y + (calm ? 0 : 10 * (1 - appear)),
      );
      canvas.saveLayer(
        (at & painter.size).inflate(4),
        Paint()..color = Color.fromRGBO(0, 0, 0, a),
      );
      painter.paint(canvas, at);
      canvas.restore();
    }

    final titleY = top + _badge / 2 + 18;
    text(_title, titleY, textIn);
    text(_subtitle, titleY + _title.height + 6, subIn);
    canvas.restore();
  }

  @override
  void dispose() {
    _title.dispose();
    _subtitle.dispose();
  }
}

/// A soft flash of colour at a point, the first beat of a burst.
class GlowEffect extends FunEffect {
  GlowEffect({
    required this.center,
    required this.color,
    this.radius = 44,
    this.opacity = 0.3,
    this.duration = 0.28,
  });

  final Offset center;
  final Color color;
  final double radius, opacity, duration;

  @override
  bool isDone(double t) => t >= duration;

  @override
  void paint(Canvas canvas, Size size, double t) {
    final k = (t / duration).clamp(0.0, 1.0);
    final r = radius * (0.35 + 0.65 * Curves.easeOutCubic.transform(k));
    final a = opacity * (1 - Curves.easeIn.transform(k));
    if (a <= 0 || r <= 0) return;
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..shader = RadialGradient(
          colors: [
            color.withValues(alpha: a),
            color.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: r)),
    );
  }
}
