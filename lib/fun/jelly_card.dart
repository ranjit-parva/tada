import 'package:flutter/widgets.dart';

import 'calm.dart';

/// Look B's task card: it wobbles like jelly and flashes its list's tint when its task is
/// ticked off.
///
/// When [done] turns true the card squashes and stretches (1.04 x 0.97, then 0.99 x 1.02,
/// then rest, over 420 ms) and flashes [tint] at 35% (300 ms), both [delay] after the tick.
/// The first build, an untick and calm mode do nothing. Wrap each task card in one:
///
/// ```dart
/// JellyCard(done: task.done, tint: paint.base, calm: calm, child: card)
/// ```
class JellyCard extends StatefulWidget {
  const JellyCard({
    super.key,
    required this.done,
    required this.tint,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(20)),
    this.delay = const Duration(milliseconds: 60),
    this.calm,
  });

  /// Whether the card's task is done; turning true plays the wobble.
  final bool done;

  /// The flash colour, usually the list's colour (shown at 35%).
  final Color tint;

  /// The card.
  final Widget child;

  /// The card's corners, so the flash matches its shape.
  final BorderRadius borderRadius;

  /// How long after the tick the wobble starts.
  final Duration delay;

  /// Calm mode: null follows the platform's reduce-motion setting.
  final bool? calm;

  @override
  State<JellyCard> createState() => _JellyCardState();
}

class _JellyCardState extends State<JellyCard>
    with SingleTickerProviderStateMixin {
  static const double _jelly = 0.42;
  static const double _flash = 0.3;

  // Calm is decided above; the platform's reduce-motion must not speed it up again.
  late final AnimationController _controller = AnimationController(
    vsync: this,
    animationBehavior: AnimationBehavior.preserve,
  );

  double get _delay =>
      widget.delay.inMicroseconds / Duration.microsecondsPerSecond;

  @override
  void didUpdateWidget(JellyCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.done && !oldWidget.done && !resolveCalm(context, widget.calm)) {
      _controller.duration = widget.delay + const Duration(milliseconds: 420);
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// The card's scale [t] seconds into the wobble.
  static (double, double) _scale(double t) {
    if (t <= 0 || t >= _jelly) return (1, 1);
    final half = _jelly / 2;
    if (t < half) {
      final k = Curves.easeInOut.transform(t / half);
      return (1.04 + (0.99 - 1.04) * k, 0.97 + (1.02 - 0.97) * k);
    }
    final k = Curves.easeInOut.transform((t - half) / half);
    return (0.99 + (1 - 0.99) * k, 1.02 + (1 - 1.02) * k);
  }

  /// The flash's strength, 0..1, [t] seconds into the wobble.
  static double _flashAt(double t) {
    if (t <= 0 || t >= _flash) return 0;
    const peak = _flash * 0.2;
    return t < peak
        ? Curves.easeOut.transform(t / peak)
        : 1 - Curves.easeIn.transform((t - peak) / (_flash - peak));
  }

  @override
  Widget build(BuildContext context) {
    // Always the same wrappers, so the card's own state survives the wobble.
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final total = _controller.duration == null
            ? 0.0
            : _controller.duration!.inMicroseconds /
                  Duration.microsecondsPerSecond;
        final running = _controller.isAnimating;
        final t = running ? _controller.value * total - _delay : -1.0;
        final (sx, sy) = _scale(t);
        final flash = _flashAt(t);
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.diagonal3Values(sx, sy, 1),
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              color: widget.tint.withValues(alpha: 0.35 * flash),
              borderRadius: widget.borderRadius,
            ),
            child: child,
          ),
        );
      },
    );
  }
}
