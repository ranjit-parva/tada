import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:tada/data/models.dart' show ListColor;
import 'package:tada/theme/tada_look.dart';

/// The neutral look: quiet greys, the system font, the list colours as the only colour.
/// Kept as a plain reference for the token layer; the app wears [popLook].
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

/// Look B, "Pop": candy colours, soft pillowy shapes and emoji. The page takes the
/// current list's colour, tasks sit on white cards, the switcher is emoji bubbles.
/// Specs: report 01-t2-design.md, section "B · Pop", and design/prototype.html?look=b.
const TadaLook popLook = TadaLook(
  name: 'Pop',
  light: TadaColors(
    brightness: Brightness.light,
    bg: Color(0xFFFFFFFF),
    surface: Color(0xFFFFFFFF),
    ink: Color(0xFF2A2140),
    ink2: Color(0xFF6F6788),
    ink3: Color(0xFFAAA3BF),
    line: Color(0xFFEDE9F6),
    chip: Color(0xFFF1EEF8),
    checkIdle: Color(0xFFCFC9DF),
    danger: Color(0xFFC81E43),
    dangerFill: Color(0xFFFFE1E6),
    accent: Color(0xFF7C5CFF),
    onAccent: Color(0xFFFFFFFF),
    backdrop: Color(0xFFEDE9F7),
    shadow: Color(0x242A2140),
    pageTint: 0.10,
    chipTint: 0.14,
    shadowTint: 0.18,
    shadowEdgeTint: 0.10,
    ringTrack: Color(0xE6FFFFFF),
  ),
  dark: TadaColors(
    brightness: Brightness.dark,
    bg: Color(0xFF1E1631),
    surface: Color(0xFF241D3F),
    ink: Color(0xFFFBF8FF),
    ink2: Color(0xFFB9B1D9),
    ink3: Color(0xFF6F6790),
    line: Color(0xFF352C57),
    chip: Color(0xFF2E2650),
    checkIdle: Color(0xFF5A5180),
    danger: Color(0xFFFF8FA6),
    dangerFill: Color(0xFF4A1D33),
    accent: Color(0xFFB7A6FF),
    onAccent: Color(0xFF1E1631),
    backdrop: Color(0xFF120D20),
    shadow: Color(0x73000000),
    pageGlow: 0.30,
    // Amber 30% into Bubblegum 14%: warm and bright on the purple page.
    todayGlow: [Color(0x4DFFB13C), Color(0x24FF5FA8)],
    chipTint: 0.24,
    ringTrack: Color(0x22FFFFFF),
  ),
  // Candy, as base / deep / light; the check mark is white on every one.
  paints: {
    ListColor.violet: ListPaint(
      Color(0xFF7C5CFF), // Grape
      deep: Color(0xFF5B3FD9),
      light: Color(0xFFB7A6FF),
      onBase: Color(0xFFFFFFFF),
    ),
    ListColor.blue: ListPaint(
      Color(0xFF3DA5FF), // Sky
      deep: Color(0xFF1668C2),
      light: Color(0xFF94CCFF),
      onBase: Color(0xFFFFFFFF),
    ),
    ListColor.teal: ListPaint(
      Color(0xFF19C9A0), // Mint
      deep: Color(0xFF0B7F64),
      light: Color(0xFF7FE6CC),
      onBase: Color(0xFFFFFFFF),
    ),
    ListColor.green: ListPaint(
      Color(0xFF8BD649), // Lime
      deep: Color(0xFF4F8A17),
      light: Color(0xFFC2EC9C),
      onBase: Color(0xFFFFFFFF),
    ),
    ListColor.yellow: ListPaint(
      Color(0xFFFFC93C), // Lemon
      deep: Color(0xFF8A6200),
      light: Color(0xFFFFE08A),
      onBase: Color(0xFFFFFFFF),
    ),
    ListColor.orange: ListPaint(
      Color(0xFFFF8A3D), // Tangerine
      deep: Color(0xFFB9490A),
      light: Color(0xFFFFB98A),
      onBase: Color(0xFFFFFFFF),
    ),
    ListColor.red: ListPaint(
      Color(0xFFFF6B6B), // Coral
      deep: Color(0xFFC93636),
      light: Color(0xFFFFA8A8),
      onBase: Color(0xFFFFFFFF),
    ),
    ListColor.pink: ListPaint(
      Color(0xFFFF5FA8), // Bubblegum
      deep: Color(0xFFC42A74),
      light: Color(0xFFFFA3CD),
      onBase: Color(0xFFFFFFFF),
    ),
  },
  todayPaint: ListPaint(
    Color(0xFFFFC93C), // Lemon
    deep: Color(0xFF8A6200),
    light: Color(0xFFFFE08A),
    onBase: Color(0xFFFFFFFF),
  ),
  weekPaint: ListPaint(
    Color(0xFF3DA5FF), // Sky
    deep: Color(0xFF1668C2),
    light: Color(0xFF94CCFF),
    onBase: Color(0xFFFFFFFF),
  ),
  type: TadaType(
    displayFamily: 'Fredoka',
    bodyFamily: 'Nunito',
    variableWeights: true,
    fontFamilyFallback: ['Avenir Next', 'system-ui'],
    displayFallback: ['Arial Rounded MT Bold', 'system-ui'],
    listTitle: TextStyle(
      fontSize: 30,
      height: 36 / 30,
      fontWeight: FontWeight.w600,
    ),
    taskTitle: TextStyle(
      fontSize: 16,
      height: 22 / 16,
      fontWeight: FontWeight.w700,
    ),
    notes: TextStyle(
      fontSize: 13,
      height: 18 / 13,
      fontWeight: FontWeight.w600,
    ),
    chip: TextStyle(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w800),
    tab: TextStyle(fontSize: 12, height: 14 / 12, fontWeight: FontWeight.w600),
    section: TextStyle(
      fontSize: 15,
      height: 20 / 15,
      fontWeight: FontWeight.w600,
    ),
    empty: TextStyle(
      fontSize: 15,
      height: 20 / 15,
      fontWeight: FontWeight.w700,
    ),
    emptyTitle: TextStyle(
      fontSize: 32,
      height: 38 / 32,
      fontWeight: FontWeight.w600,
    ),
    sheetTitle: TextStyle(
      fontSize: 22,
      height: 28 / 22,
      fontWeight: FontWeight.w600,
    ),
    input: TextStyle(
      fontSize: 15,
      height: 20 / 15,
      fontWeight: FontWeight.w700,
    ),
    snack: TextStyle(
      fontSize: 14,
      height: 20 / 14,
      fontWeight: FontWeight.w800,
    ),
    snackAction: TextStyle(
      fontSize: 14,
      height: 18 / 14,
      fontWeight: FontWeight.w600,
    ),
  ),
  shape: TadaShape(
    pagePadding: 16,
    rowMinHeight: 56,
    rowRadius: 20,
    rowGap: 8,
    rowInset: 12,
    rowPadding: 14,
    rowContentGap: 12,
    checkSize: 28,
    checkStroke: 2.5,
    chipHeight: 24,
    chipRadius: 12,
    chipPadding: 10,
    barHeight: 56,
    barRadius: 28,
    barMargin: 12,
    barButton: 44,
    snackRadius: 26,
    snackHeight: 52,
    tabBubble: 44,
    tabGap: 14,
    titleDot: 0,
    ringSize: 64,
    ringStroke: 4,
    headerBubble: 52,
    headerEmoji: 28,
    doneRowHeight: 44,
    doneRowRadius: 16,
  ),
  motion: TadaMotion(
    hold: Duration(milliseconds: 1000),
    exitAway: Duration(milliseconds: 260),
    exitAwayCurve: Curves.easeInBack,
    exitScale: 0.92,
    exitDrop: 24,
    exit: Duration(milliseconds: 300),
  ),
  switcher: SwitcherStyle.bubbles,
  chips: ChipStyle.emoji,
  header: HeaderStyle.bubble,
  rows: RowStyle.card,
  quickAdd: QuickAddStyle.trailingButton,
  todayListMarker: TodayListMarker.emoji,
  ringSegmented: false,
  checkIdleUsesList: true,
  compactDone: true,
  filledSnackAction: true,
  snackNamesTask: true,
  strikeTint: 0.7,
  strikeThickness: 3,
  hueSweepAtCombo: 5,
);

/// The look the app wears: look B, Pop (Ranjit's pick).
final lookProvider = Provider<TadaLook>((ref) => popLook);
