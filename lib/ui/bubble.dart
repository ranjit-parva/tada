import 'package:flutter/widgets.dart';

/// A round, candy-coloured bubble with a soft lip of shade along its bottom edge (look B's
/// header bubble, switcher bubbles and the quick-add "+"), with [child] in its middle.
class Bubble extends StatelessWidget {
  const Bubble({
    super.key,
    required this.size,
    required this.color,
    this.child,
    this.lip = 3,
    this.lipOpacity = 0.12,
  });

  final double size;
  final Color color;
  final Widget? child;

  /// How far the shade reaches up from the bottom edge, and how dark it is.
  final double lip;
  final double lipOpacity;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _BubblePainter(color, lip, lipOpacity),
        child: Center(child: child),
      ),
    );
  }
}

class _BubblePainter extends CustomPainter {
  _BubblePainter(this.color, this.lip, this.lipOpacity);

  final Color color;
  final double lip;
  final double lipOpacity;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final circle = Path()..addOval(rect);
    canvas.drawPath(circle, Paint()..color = color);
    if (lip <= 0) return;
    // The part of the circle the same circle, lifted by [lip], doesn't cover: a crescent.
    final lifted = Path()..addOval(rect.shift(Offset(0, -lip)));
    final crescent = Path.combine(PathOperation.difference, circle, lifted);
    canvas.drawPath(
      crescent,
      Paint()..color = const Color(0xFF000000).withValues(alpha: lipOpacity),
    );
  }

  @override
  bool shouldRepaint(_BubblePainter old) =>
      old.color != color || old.lip != lip || old.lipOpacity != lipOpacity;
}
