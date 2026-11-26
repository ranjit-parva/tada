import 'package:flutter/widgets.dart';

import 'package:tada/data/models.dart' show ListColor;

/// How the list switcher under the header looks.
enum SwitcherStyle {
  /// Text tabs with the list's emoji; the active one in ink, underlined (neutral; look A).
  tabs,

  /// Round emoji bubbles in the list colours, like stories; the active one ringed (look B).
  bubbles,

  /// Cartridge tabs with a coloured top edge; the active one lit (look C).
  cartridges,
}

/// How the due-date, time, repeat and list chips on a task look.
enum ChipStyle {
  /// Small rounded labels on the chip fill; overdue in the danger colour (neutral; look A).
  soft,

  /// Pills with an emoji first: 📅 Today · 🌙 Tomorrow · ⏰ Overdue (look B).
  emoji,

  /// Short capitals in the label font: TODAY · TMRW · FRI 5PM (look C).
  caps,
}

/// How the header shows the current list.
enum HeaderStyle {
  /// The emoji and a big title; ring and streak at the right (neutral; look A).
  title,

  /// The emoji inside a bubble of the list colour, ringed by the daily ring (look B).
  bubble,

  /// A HUD row (level, XP, streak, coins) above the title (look C).
  hud,
}

/// How task rows sit on the page.
enum RowStyle {
  /// Flat rows on the page with hairlines between them (neutral; look A).
  flat,

  /// Each row on its own raised card (looks B and C).
  card,
}

/// The colours of one theme brightness. Every screen colour comes from here or from a
/// [ListPaint]; widgets never hard-code one.
@immutable
class TadaColors {
  const TadaColors({
    required this.brightness,
    required this.bg,
    required this.surface,
    required this.ink,
    required this.ink2,
    required this.ink3,
    required this.line,
    required this.chip,
    required this.checkIdle,
    required this.danger,
    required this.dangerFill,
    required this.accent,
    required this.onAccent,
    required this.backdrop,
    required this.shadow,
    this.snack,
    this.onSnack,
    this.snackAction,
  });

  final Brightness brightness;

  /// The page.
  final Color bg;

  /// Raised things: the quick-add bar, sheets, menus, cards.
  final Color surface;

  /// Titles and task text.
  final Color ink;

  /// Notes, chips, idle tabs, secondary labels.
  final Color ink2;

  /// Done text, placeholders, faint icons.
  final Color ink3;

  /// Hairlines and the ring's track.
  final Color line;

  /// Chip fill.
  final Color chip;

  /// The empty check box's ring.
  final Color checkIdle;

  /// Overdue chips and delete actions.
  final Color danger;

  /// Behind danger text where a fill is wanted (the overdue chip, the swipe background).
  final Color dangerFill;

  /// Buttons, selections and quick-add highlights that aren't tied to a list.
  final Color accent;
  final Color onAccent;

  /// Around the phone-width column on a wide window.
  final Color backdrop;

  /// The shadow under raised surfaces (already at its opacity).
  final Color shadow;

  /// The snackbar's fill, text and action; default: inverse ink.
  final Color? snack;
  final Color? onSnack;
  final Color? snackAction;

  Color get snackFill => snack ?? ink;
  Color get snackText => onSnack ?? bg;
  Color get snackActionColor => snackAction ?? accent;

  bool get isDark => brightness == Brightness.dark;
}

/// One list colour as the look paints it.
@immutable
class ListPaint {
  const ListPaint(this.base, {this._deep, this._light, this._onBase});

  /// The paint itself: a done check, ring segments, the title dot, the celebration.
  final Color base;
  final Color? _deep;
  final Color? _light;
  final Color? _onBase;

  /// A darker shade, for text on a pale tint of [base] (light theme).
  Color get deep => _deep ?? Color.lerp(base, const Color(0xFF000000), 0.35)!;

  /// A paler shade, for text on a dark tint of [base] (dark theme).
  Color get light => _light ?? Color.lerp(base, const Color(0xFFFFFFFF), 0.35)!;

  /// The check mark on [base]: white, or near-black on light paints.
  Color get onBase =>
      _onBase ??
      (base.computeLuminance() > 0.45
          ? const Color(0xFF1C1B18)
          : const Color(0xFFFFFFFF));

  /// Readable text in this paint on the page of [colors].
  Color textOn(TadaColors colors) => colors.isDark ? light : deep;
}

/// The type: families and the size, line height and weight of every text role. Colours
/// are added where the text is drawn.
@immutable
class TadaType {
  const TadaType({
    this.displayFamily,
    this.bodyFamily,
    this.labelFamily,
    this.listTitle = const TextStyle(
      fontSize: 28,
      height: 34 / 28,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.4,
    ),
    this.taskTitle = const TextStyle(
      fontSize: 16,
      height: 22 / 16,
      fontWeight: FontWeight.w500,
    ),
    this.notes = const TextStyle(
      fontSize: 13,
      height: 18 / 13,
      fontWeight: FontWeight.w400,
    ),
    this.chip = const TextStyle(
      fontSize: 12,
      height: 16 / 12,
      fontWeight: FontWeight.w500,
    ),
    this.tab = const TextStyle(
      fontSize: 14,
      height: 20 / 14,
      fontWeight: FontWeight.w600,
    ),
    this.section = const TextStyle(
      fontSize: 14,
      height: 20 / 14,
      fontWeight: FontWeight.w600,
    ),
    this.empty = const TextStyle(
      fontSize: 16,
      height: 22 / 16,
      fontWeight: FontWeight.w500,
    ),
    this.sheetTitle = const TextStyle(
      fontSize: 20,
      height: 26 / 20,
      fontWeight: FontWeight.w600,
    ),
    this.input = const TextStyle(
      fontSize: 16,
      height: 22 / 16,
      fontWeight: FontWeight.w400,
    ),
    this.fontFamilyFallback = const [],
  });

  /// The list title and big moments; null is the platform's font.
  final String? displayFamily;

  /// Task titles, notes, inputs and most of the UI; null is the platform's font.
  final String? bodyFamily;

  /// Chips and tabs when they differ (C's pixel font); null uses [bodyFamily].
  final String? labelFamily;

  final TextStyle listTitle;
  final TextStyle taskTitle;
  final TextStyle notes;
  final TextStyle chip;
  final TextStyle tab;

  /// "Completed (n)" and sheet section labels.
  final TextStyle section;

  /// The one line of an empty list or an empty Today.
  final TextStyle empty;
  final TextStyle sheetTitle;

  /// The quick-add field and the details sheet's fields.
  final TextStyle input;

  /// Fallback families for every role (for example a serif stack).
  final List<String> fontFamilyFallback;

  TextStyle get listTitleStyle => _family(listTitle, displayFamily);
  TextStyle get taskTitleStyle => _family(taskTitle, bodyFamily);
  TextStyle get notesStyle => _family(notes, bodyFamily);
  TextStyle get chipStyle => _family(chip, labelFamily ?? bodyFamily);
  TextStyle get tabStyle => _family(tab, labelFamily ?? bodyFamily);
  TextStyle get sectionStyle => _family(section, bodyFamily);
  TextStyle get emptyStyle => _family(empty, bodyFamily);
  TextStyle get sheetTitleStyle => _family(sheetTitle, displayFamily);
  TextStyle get inputStyle => _family(input, bodyFamily);

  TextStyle _family(TextStyle style, String? family) => style.copyWith(
    fontFamily: style.fontFamily ?? family,
    fontFamilyFallback: style.fontFamilyFallback ?? fontFamilyFallback,
  );
}

/// Sizes, radii and spacing, in logical pixels on a 412 x 915 screen.
@immutable
class TadaShape {
  const TadaShape({
    this.pagePadding = 20,
    this.rowMinHeight = 60,
    this.rowRadius = 0,
    this.rowGap = 0,
    this.rowInset = 0,
    this.hairlineInset = 60,
    this.checkSize = 22,
    this.checkStroke = 1.6,
    this.checkCornerRadius,
    this.chipHeight = 22,
    this.chipRadius = 8,
    this.chipPadding = 8,
    this.barHeight = 52,
    this.barRadius = 26,
    this.barMargin = 16,
    this.sheetRadius = 28,
    this.snackRadius = 14,
    this.tabUnderline = 2,
    this.titleDot = 6,
    this.ringSize = 30,
    this.ringStroke = 3,
    this.phoneMaxWidth = 480,
  });

  /// Left and right padding of the header and switcher.
  final double pagePadding;

  /// The smallest task row.
  final double rowMinHeight;

  /// Row corners ([RowStyle.card]); 0 for flat rows.
  final double rowRadius;

  /// Space between cards ([RowStyle.card]).
  final double rowGap;

  /// Side margin of cards ([RowStyle.card]).
  final double rowInset;

  /// Where the hairline between flat rows starts, from the left.
  final double hairlineInset;

  /// The check box: diameter, stroke, and corners (null: a circle).
  final double checkSize;
  final double checkStroke;
  final double? checkCornerRadius;

  final double chipHeight;
  final double chipRadius;
  final double chipPadding;

  /// The quick-add bar.
  final double barHeight;
  final double barRadius;
  final double barMargin;

  /// Bottom sheets (top corners) and the snackbar.
  final double sheetRadius;
  final double snackRadius;

  /// The active tab's underline ([SwitcherStyle.tabs]).
  final double tabUnderline;

  /// The list-colour dot after the title; 0 hides it.
  final double titleDot;

  /// The daily ring in the header.
  final double ringSize;
  final double ringStroke;

  /// On a wide window, the app is a centred column this wide.
  final double phoneMaxWidth;
}

/// Timing of the screens (the celebration's own timing lives in `lib/fun/`).
@immutable
class TadaMotion {
  const TadaMotion({
    this.hold = const Duration(milliseconds: 900),
    this.calmHold = const Duration(milliseconds: 600),
    this.exit = const Duration(milliseconds: 300),
    this.snack = const Duration(seconds: 4),
  });

  /// How long a finished row stays put before it moves to Completed.
  final Duration hold;

  /// The same in calm mode.
  final Duration calmHold;

  /// The row's collapse and fade when it leaves.
  final Duration exit;

  /// How long the snackbar (and its Undo) stays.
  final Duration snack;
}

/// A complete look: every visual choice the screens make. The three designs differ only
/// here (plus a few look-specific widgets chosen by the enums), so switching the look is a
/// matter of passing a different [TadaLook].
@immutable
class TadaLook {
  const TadaLook({
    required this.name,
    required this.light,
    required this.dark,
    required this.paints,
    this.darkPaints,
    this.type = const TadaType(),
    this.shape = const TadaShape(),
    this.motion = const TadaMotion(),
    this.switcher = SwitcherStyle.tabs,
    this.chips = ChipStyle.soft,
    this.header = HeaderStyle.title,
    this.rows = RowStyle.flat,
    this.pageFollowsList = false,
    this.ringSegmented = true,
    this.ringShowsCount = false,
    this.raisedBar = true,
  });

  final String name;
  final TadaColors light;
  final TadaColors dark;

  /// The list colours (light theme), and in the dark theme when they differ.
  final Map<ListColor, ListPaint> paints;
  final Map<ListColor, ListPaint>? darkPaints;

  final TadaType type;
  final TadaShape shape;
  final TadaMotion motion;

  final SwitcherStyle switcher;
  final ChipStyle chips;
  final HeaderStyle header;
  final RowStyle rows;

  /// The page takes a tint of the current list's colour (look B).
  final bool pageFollowsList;

  /// The daily ring shows one segment per task, each in its list's paint.
  final bool ringSegmented;

  /// The ring shows "done/total" in its middle (look C).
  final bool ringShowsCount;

  /// The quick-add bar casts a shadow in light mode (a hairline in dark mode).
  final bool raisedBar;

  TadaColors colorsFor(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;

  Map<ListColor, ListPaint> paintsFor(Brightness brightness) =>
      brightness == Brightness.dark ? (darkPaints ?? paints) : paints;
}
