import 'package:flutter/widgets.dart';

import 'package:tada/data/models.dart' show ListColor;

/// How the list switcher under the header looks.
enum SwitcherStyle {
  /// Text tabs with the list's emoji; the active one in ink, underlined (look A).
  tabs,

  /// Round emoji bubbles in the list colours, like stories; the active one ringed, no names
  /// (look B).
  bubbles,

  /// Cartridge tabs with a coloured top edge; the active one lit (look C; falls back to
  /// tabs for now).
  cartridges,
}

/// How the due-date, time, repeat and list chips on a task look.
enum ChipStyle {
  /// Small rounded labels with an icon; overdue in the danger colour (look A).
  soft,

  /// Pills with an emoji first: 📅 Today · 🌙 Tomorrow · ⏰ Overdue · 🗓️ Fri 5 pm (look B).
  emoji,

  /// Short capitals in the label font: TODAY · TMRW · FRI 5PM (look C).
  caps,
}

/// How the header shows the current list.
enum HeaderStyle {
  /// The emoji and a big title; ring and streak at the right (look A).
  title,

  /// The emoji inside a bubble of the list colour, ringed by the daily ring, the title
  /// beside it and the streak pill at the right (look B).
  bubble,

  /// A HUD row (level, XP, streak, coins) above the title (look C; falls back to title).
  hud,
}

/// How task rows sit on the page.
enum RowStyle {
  /// Flat rows on the page with hairlines between them (look A).
  flat,

  /// Each task on its own raised card (looks B and C).
  card,
}

/// How the quick-add bar is laid out.
enum QuickAddStyle {
  /// A "+" icon on the left; a send button appears once there is text (look A).
  leadingIcon,

  /// A pill with a round "+" button in the list colour at the right (look B).
  trailingButton,
}

/// How Today marks which list each task is from.
enum TodayListMarker {
  /// A chip with the list's emoji and name, tinted with its paint.
  chip,

  /// The list's emoji at the right of the row (look B).
  emoji,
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
    this.pageTint = 0,
    this.pageGlow = 0,
    this.todayGlow,
    this.chipTint,
    this.shadowTint,
    this.shadowEdgeTint = 0,
    this.ringTrack,
  });

  final Brightness brightness;

  /// The page (before any list tint).
  final Color bg;

  /// Raised things: cards, the quick-add bar, sheets, menus.
  final Color surface;

  /// Titles and task text.
  final Color ink;

  /// Notes, idle tabs, secondary labels.
  final Color ink2;

  /// Done text, placeholders, faint icons.
  final Color ink3;

  /// Hairlines and dividers.
  final Color line;

  /// Chip fill when chips aren't tinted with the list ([chipTint] null).
  final Color chip;

  /// The empty check box's ring, unless the look draws it in the list colour.
  final Color checkIdle;

  /// Overdue chips and delete actions.
  final Color danger;

  /// Behind danger text: the overdue chip, the swipe background.
  final Color dangerFill;

  /// Buttons and selections that aren't tied to a list.
  final Color accent;
  final Color onAccent;

  /// Around the phone-width column on a wide window.
  final Color backdrop;

  /// The shadow under raised surfaces, already at its opacity, when not list-tinted.
  final Color shadow;

  /// The snackbar's fill, text and action; default: inverse ink, and the accent.
  final Color? snack;
  final Color? onSnack;
  final Color? snackAction;

  /// The page takes the current list's paint at this opacity over [bg] (look B light: 0.10).
  final double pageTint;

  /// A glow of the current list's paint at this opacity at the top of the page, fading out
  /// a third of the way down (look B dark: 0.30).
  final double pageGlow;

  /// Today's glow in place of the Today paint at [pageGlow]: colours from the top down,
  /// each with its own opacity, spread evenly over the same third of the page. Look B dark
  /// uses a sunset (amber into bubblegum): lemon over its purple page turns olive.
  final List<Color>? todayGlow;

  /// Chips are their task's list paint at this opacity over [surface]; null uses [chip].
  final double? chipTint;

  /// Card and bar shadows are the list's paint at this opacity (blur 16, 6 down), plus a
  /// 2 px edge at [shadowEdgeTint]; null uses [shadow].
  final double? shadowTint;
  final double shadowEdgeTint;

  /// The daily ring's track; null uses [line].
  final Color? ringTrack;

  Color get snackFill => snack ?? ink;
  Color get snackText => onSnack ?? bg;
  Color get snackActionColor => snackAction ?? accent;
  Color get ringTrackColor => ringTrack ?? line;

  bool get isDark => brightness == Brightness.dark;
}

/// One list colour as the look paints it.
@immutable
class ListPaint {
  const ListPaint(this.base, {this._deep, this._light, this._onBase});

  /// The paint itself: a done check, bubbles, ring segments, the celebration.
  final Color base;
  final Color? _deep;
  final Color? _light;
  final Color? _onBase;

  /// A darker shade, for text on a pale tint of [base] (light theme).
  Color get deep => _deep ?? Color.lerp(base, const Color(0xFF000000), 0.35)!;

  /// A paler shade, for text on a dark tint of [base] (dark theme).
  Color get light => _light ?? Color.lerp(base, const Color(0xFFFFFFFF), 0.35)!;

  /// The check mark and text on [base]: white, or near-black on light paints.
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
    this.variableWeights = false,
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
    this.emptyTitle,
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
    this.snack = const TextStyle(
      fontSize: 14,
      height: 20 / 14,
      fontWeight: FontWeight.w400,
    ),
    this.snackAction = const TextStyle(
      fontSize: 14,
      height: 20 / 14,
      fontWeight: FontWeight.w700,
    ),
    this.fontFamilyFallback = const [],
    this.displayFallback,
  });

  /// The list title, counts and big moments; null is the platform's font.
  final String? displayFamily;

  /// Task titles, notes, inputs and most of the UI; null is the platform's font.
  final String? bodyFamily;

  /// Chips and tabs when they differ (C's pixel font); null uses [bodyFamily].
  final String? labelFamily;

  /// The families are variable fonts: every role also sets the `wght` axis to its
  /// `fontWeight`, which a variable font needs to show the weight.
  final bool variableWeights;

  final TextStyle listTitle;
  final TextStyle taskTitle;
  final TextStyle notes;
  final TextStyle chip;
  final TextStyle tab;

  /// "Completed (n)", counts and sheet section labels.
  final TextStyle section;

  /// The line of an empty list or an empty Today.
  final TextStyle empty;

  /// A big line above [empty] ("All done! 🎈"), in the display family; null: none.
  final TextStyle? emptyTitle;
  final TextStyle sheetTitle;

  /// The quick-add field and the details sheet's fields.
  final TextStyle input;

  /// The snackbar's text and its action.
  final TextStyle snack;
  final TextStyle snackAction;

  /// Fallback families for body text (for example "Avenir Next").
  final List<String> fontFamilyFallback;

  /// Fallback families for display text; null uses [fontFamilyFallback].
  final List<String>? displayFallback;

  TextStyle get listTitleStyle => _display(listTitle);
  TextStyle get taskTitleStyle => _body(taskTitle);
  TextStyle get notesStyle => _body(notes);
  TextStyle get chipStyle =>
      _family(chip, labelFamily ?? bodyFamily, fontFamilyFallback);
  TextStyle get tabStyle =>
      _family(tab, labelFamily ?? bodyFamily, fontFamilyFallback);
  TextStyle get sectionStyle => _display(section);
  TextStyle get emptyStyle => _body(empty);
  TextStyle? get emptyTitleStyle =>
      emptyTitle == null ? null : _display(emptyTitle!);
  TextStyle get sheetTitleStyle => _display(sheetTitle);
  TextStyle get inputStyle => _body(input);
  TextStyle get snackStyle => _body(snack);
  TextStyle get snackActionStyle => _display(snackAction);

  /// [style] in the body family.
  TextStyle body(TextStyle style) => _body(style);

  /// [style] in the display family.
  TextStyle display(TextStyle style) => _display(style);

  /// [style] with the `wght` axis set to its weight, when the fonts are variable.
  TextStyle weighted(TextStyle style) {
    if (!variableWeights) return style;
    final weight = (style.fontWeight ?? FontWeight.w400).value.toDouble();
    return style.copyWith(fontVariations: [FontVariation('wght', weight)]);
  }

  TextStyle _body(TextStyle style) =>
      _family(style, bodyFamily, fontFamilyFallback);

  TextStyle _display(TextStyle style) => _family(
    style,
    displayFamily ?? bodyFamily,
    displayFallback ?? fontFamilyFallback,
  );

  TextStyle _family(TextStyle style, String? family, List<String> fallback) =>
      weighted(
        style.copyWith(
          fontFamily: style.fontFamily ?? family,
          fontFamilyFallback: style.fontFamilyFallback ?? fallback,
        ),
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
    this.rowPadding = 14,
    this.rowContentGap = 12,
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
    this.barButton = 44,
    this.sheetRadius = 28,
    this.snackRadius = 14,
    this.snackHeight = 48,
    this.tabUnderline = 2,
    this.tabBubble = 44,
    this.tabGap = 14,
    this.titleDot = 6,
    this.ringSize = 30,
    this.ringStroke = 3,
    this.headerBubble = 52,
    this.headerEmoji = 28,
    this.doneRowHeight = 44,
    this.doneRowRadius = 16,
    this.phoneMaxWidth = 480,
  });

  /// Left and right padding of the header and switcher.
  final double pagePadding;

  /// The smallest flat row.
  final double rowMinHeight;

  /// Card corners, the space between cards and their side margin ([RowStyle.card]).
  final double rowRadius;
  final double rowGap;
  final double rowInset;

  /// Inside a card: its padding, and the gap between the check and the text.
  final double rowPadding;
  final double rowContentGap;

  /// Where the hairline between flat rows starts, from the left.
  final double hairlineInset;

  /// The check box: diameter, stroke, and corners (null: a circle).
  final double checkSize;
  final double checkStroke;
  final double? checkCornerRadius;

  final double chipHeight;
  final double chipRadius;
  final double chipPadding;

  /// The quick-add bar, and its round button ([QuickAddStyle.trailingButton]).
  final double barHeight;
  final double barRadius;
  final double barMargin;
  final double barButton;

  /// Bottom sheets (top corners), and the snackbar.
  final double sheetRadius;
  final double snackRadius;
  final double snackHeight;

  /// The active tab's underline ([SwitcherStyle.tabs]).
  final double tabUnderline;

  /// The switcher's bubbles and the gap between them ([SwitcherStyle.bubbles]).
  final double tabBubble;
  final double tabGap;

  /// The list-colour dot after the title ([HeaderStyle.title]); 0 hides it.
  final double titleDot;

  /// The daily ring in the header: outer size and stroke.
  final double ringSize;
  final double ringStroke;

  /// The header's emoji bubble and its emoji ([HeaderStyle.bubble]).
  final double headerBubble;
  final double headerEmoji;

  /// Finished tasks in Completed when the look shows them compact.
  final double doneRowHeight;
  final double doneRowRadius;

  /// On a wide window, the app is a centred column this wide.
  final double phoneMaxWidth;
}

/// Timing of the screens (the celebration's own timing lives in `lib/fun/`).
@immutable
class TadaMotion {
  const TadaMotion({
    this.hold = const Duration(milliseconds: 900),
    this.calmHold = const Duration(milliseconds: 600),
    this.exitAway = Duration.zero,
    this.exitAwayCurve = Curves.easeInBack,
    this.exitScale = 1,
    this.exitDrop = 0,
    this.exit = const Duration(milliseconds: 300),
    this.snack = const Duration(seconds: 4),
  });

  /// How long a finished row stays put before it leaves for Completed.
  final Duration hold;

  /// The same in calm mode.
  final Duration calmHold;

  /// First the row goes away: it scales to [exitScale], drops [exitDrop] px and fades,
  /// over [exitAway] (zero: no such step) on [exitAwayCurve]...
  final Duration exitAway;
  final Curve exitAwayCurve;
  final double exitScale;
  final double exitDrop;

  /// ...then its gap closes (and, without an away step, it fades) over [exit].
  final Duration exit;

  /// How long the snackbar (and its Undo) stays.
  final Duration snack;
}

/// A complete look: every visual choice the screens make. The designs differ only here
/// (plus a few look-specific widgets chosen by the enums), so switching the look is a
/// matter of passing a different [TadaLook].
@immutable
class TadaLook {
  const TadaLook({
    required this.name,
    required this.light,
    required this.dark,
    required this.paints,
    this.darkPaints,
    this.todayPaint,
    this.weekPaint,
    this.type = const TadaType(),
    this.shape = const TadaShape(),
    this.motion = const TadaMotion(),
    this.switcher = SwitcherStyle.tabs,
    this.chips = ChipStyle.soft,
    this.header = HeaderStyle.title,
    this.rows = RowStyle.flat,
    this.quickAdd = QuickAddStyle.leadingIcon,
    this.todayListMarker = TodayListMarker.chip,
    this.ringSegmented = true,
    this.ringShowsCount = false,
    this.raisedBar = true,
    this.checkIdleUsesList = false,
    this.compactDone = false,
    this.filledSnackAction = false,
    this.snackNamesTask = false,
    this.strikeTint,
    this.strikeThickness,
    this.hueSweepAtCombo,
  });

  final String name;
  final TadaColors light;
  final TadaColors dark;

  /// The list colours (light theme), and in the dark theme when they differ.
  final Map<ListColor, ListPaint> paints;
  final Map<ListColor, ListPaint>? darkPaints;

  /// Today's colour (its bubble, page tint and ring); null uses the accent.
  final ListPaint? todayPaint;

  /// This week's colour, likewise; null uses the blue list paint.
  final ListPaint? weekPaint;

  final TadaType type;
  final TadaShape shape;
  final TadaMotion motion;

  final SwitcherStyle switcher;
  final ChipStyle chips;
  final HeaderStyle header;
  final RowStyle rows;
  final QuickAddStyle quickAdd;
  final TodayListMarker todayListMarker;

  /// The daily ring shows one segment per task, each in its list's paint.
  final bool ringSegmented;

  /// The ring shows "done/total" in its middle (look C).
  final bool ringShowsCount;

  /// The quick-add bar casts a shadow in light mode (a hairline in dark mode).
  final bool raisedBar;

  /// The empty check's ring is drawn in the list colour (look B).
  final bool checkIdleUsesList;

  /// Completed shows finished tasks as small cards with a check (look B).
  final bool compactDone;

  /// The snackbar's action is a filled pill in the list colour (look B).
  final bool filledSnackAction;

  /// After a tick the snackbar says "Done: " and the task (the fun line is a sticker by the row),
  /// instead of repeating the engine's line.
  final bool snackNamesTask;

  /// The strike line is the list's paint at this opacity (look B: a marker, 0.7); null
  /// draws it in the done text's colour. [strikeThickness] null keeps the widget's own.
  final double? strikeTint;
  final double? strikeThickness;

  /// At this combo step the page's hue sweeps once around the wheel (look B: 5); null:
  /// never.
  final int? hueSweepAtCombo;

  TadaColors colorsFor(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;

  Map<ListColor, ListPaint> paintsFor(Brightness brightness) =>
      brightness == Brightness.dark ? (darkPaints ?? paints) : paints;
}
