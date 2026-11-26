import 'package:material_ui/material_ui.dart';

/// Seed colour for the placeholder themes. T4 replaces both themes from `lib/theme/`.
const Color _seed = Color(0xFF6B4EFF);

/// The root widget: a Material 3 app whose light and dark themes follow the system.
class TadaApp extends StatelessWidget {
  const TadaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Tada',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorScheme: _scheme(Brightness.light)),
      darkTheme: ThemeData(colorScheme: _scheme(Brightness.dark)),
      home: const _PlaceholderHome(),
    );
  }

  /// Fidelity keeps the seed's vivid violet; the default tonal spot would dull it.
  static ColorScheme _scheme(Brightness brightness) => ColorScheme.fromSeed(
    seedColor: _seed,
    brightness: brightness,
    dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
  );
}

/// Shown until T4's screens land: the name and one line on what's coming.
class _PlaceholderHome extends StatelessWidget {
  const _PlaceholderHome();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            // Opaque stops: a translucent one would darken the middle of the fade.
            colors: [
              Color.alphaBlend(
                colors.primary.withValues(alpha: 0.14),
                colors.surface,
              ),
              colors.surface,
            ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 40),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _CheckBadge(colors: colors),
                  const SizedBox(height: 24),
                  Text(
                    'Tada',
                    style: text.displayMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1.5,
                      color: colors.onSurface,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 300),
                    child: Text(
                      'Lists, due dates and a little party for every task you '
                      'finish. Coming soon.',
                      textAlign: TextAlign.center,
                      style: text.bodyLarge?.copyWith(
                        color: colors.onSurfaceVariant,
                        height: 1.45,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A big check mark with a few pieces of confetti around it.
class _CheckBadge extends StatelessWidget {
  const _CheckBadge({required this.colors});

  final ColorScheme colors;

  /// Where each piece sits in the badge's box, its size, its angle and its colour.
  static const List<(Alignment, Size, double, Color)> _confetti = [
    (Alignment(-0.92, -0.55), Size(10, 10), 0.0, Color(0xFFFF6B6B)),
    (Alignment(0.78, -0.9), Size(6, 15), 0.5, Color(0xFFFFC145)),
    (Alignment(0.98, 0.22), Size(8, 8), 0.0, Color(0xFF2EC4B6)),
    (Alignment(-0.7, 0.9), Size(6, 15), -0.6, Color(0xFF4D96FF)),
    (Alignment(0.15, -1.0), Size(7, 7), 0.0, Color(0xFF2EC4B6)),
    (Alignment(0.55, 0.98), Size(9, 9), 0.0, Color(0xFFFF6B6B)),
    (Alignment(-1.0, 0.15), Size(5, 13), 1.1, Color(0xFFFFC145)),
  ];

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 168,
      child: Stack(
        alignment: Alignment.center,
        children: [
          for (final (alignment, size, angle, color) in _confetti)
            Align(
              alignment: alignment,
              child: Transform.rotate(
                angle: angle,
                child: Container(
                  width: size.width,
                  height: size.height,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(size.shortestSide / 2),
                  ),
                ),
              ),
            ),
          Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: colors.primary,
              boxShadow: [
                BoxShadow(
                  color: colors.primary.withValues(alpha: 0.35),
                  blurRadius: 28,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Icon(Icons.check_rounded, size: 56, color: colors.onPrimary),
          ),
        ],
      ),
    );
  }
}
