import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:tada/data/models.dart' show ListColor;
import 'package:tada/theme/tada_look.dart';

/// The neutral look: quiet greys, the system font, the list colours as the only colour.
/// It stands in until a look is picked; phase 2 adds the picked one next to it and
/// points [lookProvider] at it.
const TadaLook neutralLook = TadaLook(
  name: 'Neutral',
  light: TadaColors(
    brightness: Brightness.light,
    bg: Color(0xFFFAFAF9),
    surface: Color(0xFFFFFFFF),
    ink: Color(0xFF1C1C1E),
    ink2: Color(0xFF66666D),
    ink3: Color(0xFF9C9CA3),
    line: Color(0xFFE9E9EC),
    chip: Color(0xFFF0F0F2),
    checkIdle: Color(0xFFB9B9C0),
    danger: Color(0xFFC9372C),
    dangerFill: Color(0xFFFCE9E7),
    accent: Color(0xFF5B57E0),
    onAccent: Color(0xFFFFFFFF),
    backdrop: Color(0xFFEDEDEF),
    shadow: Color(0x1A1C1C1E),
    snackAction: Color(0xFFB0ADFF),
  ),
  dark: TadaColors(
    brightness: Brightness.dark,
    bg: Color(0xFF141416),
    surface: Color(0xFF1E1E21),
    ink: Color(0xFFF2F2F4),
    ink2: Color(0xFFA6A6AE),
    ink3: Color(0xFF6C6C74),
    line: Color(0xFF2A2A2F),
    chip: Color(0xFF26262B),
    checkIdle: Color(0xFF5A5A62),
    danger: Color(0xFFFF8A7A),
    dangerFill: Color(0xFF3A1E1B),
    accent: Color(0xFF9D9BFF),
    onAccent: Color(0xFF14142B),
    backdrop: Color(0xFF0B0B0C),
    shadow: Color(0x66000000),
    snackAction: Color(0xFF4A46D4),
  ),
  paints: {
    ListColor.violet: ListPaint(Color(0xFF7B61FF)),
    ListColor.blue: ListPaint(Color(0xFF2F86EB)),
    ListColor.teal: ListPaint(Color(0xFF12B5A8)),
    ListColor.green: ListPaint(Color(0xFF2DB85C)),
    ListColor.yellow: ListPaint(Color(0xFFF2B705)),
    ListColor.orange: ListPaint(Color(0xFFFF8A1F)),
    ListColor.red: ListPaint(Color(0xFFF0544F)),
    ListColor.pink: ListPaint(Color(0xFFE5489A)),
  },
);

/// The look the app wears. Phase 2 returns the picked look here.
final lookProvider = Provider<TadaLook>((ref) => neutralLook);
