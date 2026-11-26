import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

/// The shapes a particle can take.
enum ParticleShape {
  /// A paper strip that tumbles as it falls; [BurstSpec.size] long.
  confetti,

  /// A round dot, about half [BurstSpec.size] across.
  dot,

  /// A five-pointed star, about [BurstSpec.size] across.
  star,

  /// A short streak of light that points along its motion; longer when faster.
  spark,

  /// A small square that never spins, like a pixel.
  square,

  /// One of [BurstSpec.emoji], [BurstSpec.size] being its font size.
  emoji,

  /// A round candy blob, [BurstSpec.size] across.
  blob,

  /// A rounded candy square, [BurstSpec.size] across, corners about 3 px.
  roundedSquare,
}

/// A range to draw from uniformly: `(min, max)`.
typedef Span = (double, double);

/// One burst's recipe: how many particles, what they look like and how they move.
///
/// Units are logical pixels and seconds; angles are radians, 0 pointing right and `-pi / 2`
/// up. The defaults are a neutral confetti pop that leans up and to the right, away from
/// a check box at the left edge of a row.
@immutable
class BurstSpec {
  const BurstSpec({
    this.count = 38,
    this.shapes = const {
      ParticleShape.confetti: 4,
      ParticleShape.dot: 3,
      ParticleShape.spark: 2,
      ParticleShape.star: 1,
    },
    this.emoji = const [],
    this.colors,
    this.direction = -math.pi / 2 + 0.45,
    this.spread = 1.7 * math.pi,
    this.speed = (200.0, 560.0),
    this.gravity = 780,
    this.drag = 2.6,
    this.spin = 10,
    this.life = (0.8, 1.3),
    this.size = (9.0, 14.0),
    this.fadeOut = 0.35,
    this.endScale = 0.5,
    this.popIn = 0.05,
    this.emitRadius = 6,
    this.flutter = 1,
    this.twinkle = false,
    this.blendMode = BlendMode.srcOver,
    this.delay = (0.0, 0.0),
  });

  /// How many particles.
  final int count;

  /// Relative weights of the shapes, for example `{confetti: 3, dot: 1}`.
  final Map<ParticleShape, double> shapes;

  /// The emoji for [ParticleShape.emoji]; without any, those particles become dots.
  final List<String> emoji;

  /// Colours to pick from (repeat one to weight it); null uses the palette given at emit time.
  final List<Color>? colors;

  /// The centre of the launch cone.
  final double direction;

  /// The full width of the launch cone; `2 * pi` throws in every direction.
  final double spread;

  /// Launch speed in px/s.
  final Span speed;

  /// Downward acceleration in px/s².
  final double gravity;

  /// Air resistance: the share of speed lost per second, as a rate (confetti gets 1.5 times).
  final double drag;

  /// The fastest spin, in rad/s, either way.
  final double spin;

  /// Lifetime in seconds.
  final Span life;

  /// Nominal size in px (see [ParticleShape] for what it means per shape).
  final Span size;

  /// The last share of the life spent fading out (and shrinking to [endScale]).
  final double fadeOut;

  /// The scale at the very end of the life.
  final double endScale;

  /// Seconds to grow from nothing at launch.
  final double popIn;

  /// Particles start up to this far from the origin.
  final double emitRadius;

  /// How much confetti tumbles and drifts sideways (0 = flat).
  final double flutter;

  /// Twinkle in place: grow and shrink over the life instead of fading (for stars).
  final bool twinkle;

  /// How particles blend with what is under them; [BlendMode.plus] glows on dark pages.
  final BlendMode blendMode;

  /// Seconds each particle waits before it appears (a staggered rain).
  final Span delay;

  /// A copy with some fields replaced.
  BurstSpec copyWith({
    int? count,
    Map<ParticleShape, double>? shapes,
    List<String>? emoji,
    List<Color>? colors,
    double? direction,
    double? spread,
    Span? speed,
    double? gravity,
    double? drag,
    double? spin,
    Span? life,
    Span? size,
    double? fadeOut,
    double? endScale,
    double? popIn,
    double? emitRadius,
    double? flutter,
    bool? twinkle,
    BlendMode? blendMode,
    Span? delay,
  }) => BurstSpec(
    count: count ?? this.count,
    shapes: shapes ?? this.shapes,
    emoji: emoji ?? this.emoji,
    colors: colors ?? this.colors,
    direction: direction ?? this.direction,
    spread: spread ?? this.spread,
    speed: speed ?? this.speed,
    gravity: gravity ?? this.gravity,
    drag: drag ?? this.drag,
    spin: spin ?? this.spin,
    life: life ?? this.life,
    size: size ?? this.size,
    fadeOut: fadeOut ?? this.fadeOut,
    endScale: endScale ?? this.endScale,
    popIn: popIn ?? this.popIn,
    emitRadius: emitRadius ?? this.emitRadius,
    flutter: flutter ?? this.flutter,
    twinkle: twinkle ?? this.twinkle,
    blendMode: blendMode ?? this.blendMode,
    delay: delay ?? this.delay,
  );
}

/// One live particle. Mutable: [ParticleSystem.update] moves it in place.
class Particle {
  Particle({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.angle,
    required this.spin,
    required this.life,
    required this.size,
    required this.color,
    required this.shape,
    required this.gravity,
    required this.drag,
    required this.fadeOut,
    required this.endScale,
    required this.popIn,
    required this.flutter,
    required this.twinkle,
    required this.blendMode,
    required this.flip,
    required this.flipSpeed,
    required this.phase,
    this.image,
  });

  /// Position and velocity, px and px/s.
  double x, y, vx, vy;

  /// Rotation and its speed, rad and rad/s.
  double angle, spin;

  /// Seconds lived so far, and the lifetime.
  double age = 0;
  final double life;

  /// Nominal size in px.
  final double size;
  final Color color;
  final ParticleShape shape;
  final double gravity, drag, fadeOut, endScale, popIn, flutter;
  final bool twinkle;
  final BlendMode blendMode;

  /// Confetti tumble angle and speed, and a random phase for its sideways drift.
  double flip;
  final double flipSpeed;
  final double phase;

  /// The emoji's picture, for [ParticleShape.emoji].
  final ui.Image? image;

  /// Whether its life is over.
  bool get isDead => age >= life;

  double get _t => (age / life).clamp(0.0, 1.0);

  /// Whether it is still waiting to appear.
  bool get isWaiting => age < 0;

  /// The current scale: pops in, holds, then shrinks while fading (or twinkles).
  double get scale {
    final t = _t;
    if (twinkle) return math.sin(math.pi * t);
    final grow = popIn <= 0
        ? 1.0
        : Curves.easeOutBack.transform((age / popIn).clamp(0.0, 1.0));
    final fadeStart = 1 - fadeOut;
    if (t <= fadeStart || fadeOut <= 0) return grow;
    final k = (t - fadeStart) / fadeOut;
    return grow * (1 + (endScale - 1) * k);
  }

  /// The current opacity, 0..1.
  double get opacity {
    if (twinkle) return 1;
    final fadeStart = 1 - fadeOut;
    final t = _t;
    if (t <= fadeStart || fadeOut <= 0) return 1;
    return 1 - Curves.easeIn.transform((t - fadeStart) / fadeOut);
  }
}

/// A capped set of particles: emits bursts, moves them and paints them on a canvas.
///
/// Keep one per layer and drive [update] from a ticker. At most [maxParticles] live at once;
/// a burst that would go over retires the oldest first, so frame cost stays flat.
class ParticleSystem {
  ParticleSystem({this.maxParticles = 140, math.Random? random})
    : _random = random ?? math.Random();

  /// The most particles alive at once.
  int maxParticles;

  final math.Random _random;

  /// The live particles, oldest first.
  final List<Particle> particles = [];

  final Paint _fill = Paint()..isAntiAlias = true;
  final Paint _stroke = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  final Paint _image = Paint()..filterQuality = FilterQuality.medium;

  static const Map<ParticleShape, double> _sizeFactor = {
    ParticleShape.confetti: 1,
    ParticleShape.dot: 0.55,
    ParticleShape.star: 1,
    ParticleShape.spark: 0.3,
    ParticleShape.square: 0.6,
    ParticleShape.emoji: 1,
    ParticleShape.blob: 1,
    ParticleShape.roundedSquare: 1,
  };

  static final Path _unitStar = () {
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final r = i.isEven ? 1.0 : 0.47;
      final a = -math.pi / 2 + i * math.pi / 5;
      final x = math.cos(a) * r;
      final y = math.sin(a) * r;
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    return path..close();
  }();

  /// Whether nothing is alive.
  bool get isEmpty => particles.isEmpty;

  double _pick(Span span) =>
      span.$1 + (span.$2 - span.$1) * _random.nextDouble();

  /// Launches a burst from [origin], or from random points in [area] when given.
  ///
  /// [palette] colours the particles unless [spec] has its own; [count] overrides the
  /// spec's. Emoji pictures come from [emoji] at [devicePixelRatio]. Returns how many
  /// particles were launched.
  int emit(
    BurstSpec spec, {
    required Offset origin,
    Rect? area,
    List<Color> palette = const [Color(0xFF6C5CFF)],
    int? count,
    EmojiCache? emoji,
    double devicePixelRatio = 1,
  }) {
    final n = math.min(count ?? spec.count, maxParticles);
    final colors = spec.colors ?? palette;
    if (n <= 0 || colors.isEmpty || spec.shapes.isEmpty) return 0;
    final overflow = particles.length + n - maxParticles;
    if (overflow > 0) particles.removeRange(0, overflow);

    final shapes = spec.shapes.entries.where((e) => e.value > 0).toList();
    final total = shapes.fold<double>(0, (sum, e) => sum + e.value);
    if (total <= 0) return 0;
    ParticleShape pickShape() {
      var r = _random.nextDouble() * total;
      for (final e in shapes) {
        r -= e.value;
        if (r <= 0) return e.key;
      }
      return shapes.last.key;
    }

    for (var i = 0; i < n; i++) {
      var shape = pickShape();
      ui.Image? image;
      final size = _pick(spec.size);
      if (shape == ParticleShape.emoji) {
        image = spec.emoji.isEmpty || emoji == null
            ? null
            : emoji.imageFor(
                spec.emoji[_random.nextInt(spec.emoji.length)],
                devicePixelRatio,
              );
        if (image == null) shape = ParticleShape.dot;
      }
      final angle = spec.direction + (_random.nextDouble() - 0.5) * spec.spread;
      final speed = _pick(spec.speed);
      final Offset start;
      if (area != null) {
        start = Offset(
          area.left + area.width * _random.nextDouble(),
          area.top + area.height * _random.nextDouble(),
        );
      } else {
        final a = _random.nextDouble() * 2 * math.pi;
        final r = spec.emitRadius * math.sqrt(_random.nextDouble());
        start = origin + Offset(math.cos(a) * r, math.sin(a) * r);
      }
      final spins =
          shape != ParticleShape.square && shape != ParticleShape.spark;
      particles.add(
        Particle(
          x: start.dx,
          y: start.dy,
          vx: math.cos(angle) * speed,
          vy: math.sin(angle) * speed,
          // Emoji start upright; everything else at a random angle.
          angle: spins && shape != ParticleShape.emoji
              ? _random.nextDouble() * 2 * math.pi
              : 0,
          spin: spins ? (_random.nextDouble() * 2 - 1) * spec.spin : 0,
          life: _pick(spec.life),
          size: size * _sizeFactor[shape]!,
          color: colors[_random.nextInt(colors.length)],
          shape: shape,
          gravity: spec.gravity,
          drag: spec.drag * (shape == ParticleShape.confetti ? 1.5 : 1),
          fadeOut: spec.fadeOut,
          endScale: spec.endScale,
          popIn: spec.popIn,
          flutter: shape == ParticleShape.confetti ? spec.flutter : 0,
          twinkle: spec.twinkle,
          blendMode: spec.blendMode,
          flip: _random.nextDouble() * 2 * math.pi,
          flipSpeed:
              (6 + _random.nextDouble() * 8) * (_random.nextBool() ? 1 : -1),
          phase: _random.nextDouble() * 2 * math.pi,
          image: image,
        )..age = -_pick(spec.delay),
      );
    }
    return n;
  }

  /// Moves every particle on by [dt] seconds and drops the dead ones.
  void update(double dt) {
    if (dt <= 0) return;
    for (final p in particles) {
      if (p.age < 0) {
        p.age += dt; // still waiting for its turn
        continue;
      }
      final damp = math.exp(-p.drag * dt);
      p.vx *= damp;
      p.vy = p.vy * damp + p.gravity * dt;
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      if (p.flutter > 0) {
        // Paper drifts side to side as it falls.
        p.x += math.sin(p.age * 6 + p.phase) * 30 * p.flutter * dt;
        p.flip += p.flipSpeed * dt;
      }
      p.angle += p.spin * dt;
      p.age += dt;
    }
    particles.removeWhere((p) => p.isDead);
  }

  /// Paints every live particle.
  void paint(Canvas canvas) {
    for (final p in particles) {
      if (p.age < 0) continue;
      final s = p.scale;
      final a = p.opacity;
      if (s <= 0.02 || a <= 0.02) continue;
      final color = p.color.withValues(alpha: p.color.a * a);
      _fill.blendMode = p.blendMode;
      switch (p.shape) {
        case ParticleShape.dot:
          _fill.color = color;
          canvas.drawCircle(Offset(p.x, p.y), p.size * 0.5 * s, _fill);
        case ParticleShape.confetti:
          final c = math.cos(p.flip);
          // The back of the paper is a little darker.
          _fill.color = c >= 0
              ? color
              : Color.lerp(color, const Color(0xFF000000), 0.22)!;
          final w = p.size * 0.42 * s;
          final h = p.size * s;
          canvas
            ..save()
            ..translate(p.x, p.y)
            ..rotate(p.angle)
            ..scale(1, math.max(c.abs(), 0.12))
            ..drawRRect(
              RRect.fromRectAndRadius(
                Rect.fromCenter(center: Offset.zero, width: w, height: h),
                Radius.circular(w * 0.3),
              ),
              _fill,
            )
            ..restore();
        case ParticleShape.star:
          _fill.color = color;
          final r = p.size * 0.5 * s;
          canvas
            ..save()
            ..translate(p.x, p.y)
            ..rotate(p.angle)
            ..scale(r)
            ..drawPath(_unitStar, _fill)
            ..restore();
        case ParticleShape.spark:
          final speed = math.sqrt(p.vx * p.vx + p.vy * p.vy);
          final width = math.max(p.size * s, 1.0);
          _stroke
            ..color = color
            ..strokeWidth = width
            ..blendMode = p.blendMode;
          if (speed < 20) {
            canvas.drawCircle(
              Offset(p.x, p.y),
              width * 0.5,
              _fill..color = color,
            );
          } else {
            final length = (speed * 0.03).clamp(3.0, 18.0) * s;
            canvas.drawLine(
              Offset(p.x, p.y),
              Offset(p.x - p.vx / speed * length, p.y - p.vy / speed * length),
              _stroke,
            );
          }
        case ParticleShape.square:
          _fill.color = color;
          final side = p.size * s;
          // Snap to a 2 px grid for a crisp pixel look.
          final x = (p.x / 2).roundToDouble() * 2;
          final y = (p.y / 2).roundToDouble() * 2;
          canvas.drawRect(
            Rect.fromCenter(center: Offset(x, y), width: side, height: side),
            _fill,
          );
        case ParticleShape.blob:
          _fill.color = color;
          canvas.drawCircle(Offset(p.x, p.y), p.size * 0.5 * s, _fill);
        case ParticleShape.roundedSquare:
          _fill.color = color;
          final side = p.size * s;
          canvas
            ..save()
            ..translate(p.x, p.y)
            ..rotate(p.angle)
            ..drawRRect(
              RRect.fromRectAndRadius(
                Rect.fromCenter(center: Offset.zero, width: side, height: side),
                Radius.circular(side * 0.375),
              ),
              _fill,
            )
            ..restore();
        case ParticleShape.emoji:
          final image = p.image;
          if (image == null) continue;
          final d = p.size * s;
          _image
            ..color = Color.fromRGBO(255, 255, 255, a)
            ..blendMode = p.blendMode;
          canvas
            ..save()
            ..translate(p.x, p.y)
            ..rotate(p.angle)
            ..drawImageRect(
              image,
              Rect.fromLTWH(
                0,
                0,
                image.width.toDouble(),
                image.height.toDouble(),
              ),
              Rect.fromCenter(center: Offset.zero, width: d, height: d),
              _image,
            )
            ..restore();
      }
    }
  }
}

/// Emoji drawn once into pictures, so emoji particles cost an image draw, not text layout.
///
/// Cleared when the platform's fonts change: on the web the emoji font arrives a moment
/// after first use, and pictures drawn before that would stay blank.
class EmojiCache {
  EmojiCache() {
    PaintingBinding.instance.systemFonts.addListener(_forget);
  }

  /// Logical size each emoji is drawn at; particles scale it down.
  static const double drawSize = 32;

  static final Set<String> _primed = {};

  /// Lays out [emoji] once so the web fetches its emoji font before the first burst
  /// needs it (otherwise that burst would draw empty boxes).
  static void prime(Iterable<String> emoji) {
    final fresh = emoji.where(_primed.add).join();
    if (fresh.isEmpty) return;
    try {
      TextPainter(
          text: TextSpan(text: fresh),
          textDirection: TextDirection.ltr,
        )
        ..layout()
        ..dispose();
    } catch (_) {
      // Only a warm-up.
    }
  }

  final Map<String, ui.Image> _images = {};

  /// The picture of [emoji] at [devicePixelRatio], drawn on first use, [size] logical
  /// pixels square (particles use the default; the jackpot's creature a bigger one).
  ui.Image? imageFor(
    String emoji,
    double devicePixelRatio, {
    double size = drawSize,
  }) {
    final dpr = devicePixelRatio.clamp(1.0, 4.0);
    final key = '$emoji@${dpr.toStringAsFixed(1)}x${size.round()}';
    final cached = _images[key];
    if (cached != null) return cached;
    try {
      final px = (size * dpr).ceil();
      final painter = TextPainter(
        text: TextSpan(
          text: emoji,
          style: TextStyle(fontSize: size * dpr * 0.8, height: 1),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final recorder = ui.PictureRecorder();
      painter.paint(
        Canvas(recorder),
        Offset((px - painter.width) / 2, (px - painter.height) / 2),
      );
      painter.dispose();
      final picture = recorder.endRecording();
      final image = picture.toImageSync(px, px);
      picture.dispose();
      return _images[key] = image;
    } catch (_) {
      return null;
    }
  }

  // New fonts: draw the emoji again from now on. Live particles may still be drawing the
  // old pictures, so those are left to the garbage collector rather than disposed.
  void _forget() => _images.clear();

  /// Frees every picture; only when no particle can still draw one.
  void clear() {
    for (final image in _images.values) {
      image.dispose();
    }
    _images.clear();
  }

  /// Frees every picture and stops listening for font changes.
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_forget);
    clear();
  }
}
