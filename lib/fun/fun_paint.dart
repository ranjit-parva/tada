import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Theme;

import 'package:tada/theme/tada_look.dart' show ListPaint;
import 'package:tada/theme/tada_theme.dart' show TadaTheme;

/// A list colour's shades for the celebrations, read from the look's palette (T4's
/// `lib/theme/`) when the theme carries it, otherwise derived from the base colour the way
/// [ListPaint] derives them. The engine never keeps a palette of its own.
class FunPaint {
  const FunPaint._(this.paint, this.others);

  /// The list colour as the look paints it.
  final ListPaint paint;

  /// The look's other list colours (the candy complements), or hue turns of the base when
  /// the theme has no palette.
  final List<Color> others;

  /// The list colour itself.
  Color get base => paint.base;

  /// Its darker shade.
  Color get deep => paint.deep;

  /// Its paler shade.
  Color get light => paint.light;

  /// The shades of [base] in [context]'s look.
  factory FunPaint.of(BuildContext context, Color base) {
    final tada = Theme.of(context).extension<TadaTheme>();
    ListPaint? found;
    final others = <Color>[];
    for (final paint in tada?.paints.values ?? const <ListPaint>[]) {
      if (paint.base == base) {
        found ??= paint;
      } else if (!others.contains(paint.base)) {
        others.add(paint.base);
      }
    }
    if (others.isEmpty) {
      final hsl = HSLColor.fromColor(base);
      for (final turn in const [60.0, 140.0, 220.0, 300.0]) {
        others.add(hsl.withHue((hsl.hue + turn) % 360).toColor());
      }
    }
    return FunPaint._(found ?? ListPaint(base), others);
  }
}
