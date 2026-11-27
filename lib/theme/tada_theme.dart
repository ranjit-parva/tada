import 'package:material_ui/material_ui.dart';

import 'package:tada/data/models.dart' show ListColor;
import 'package:tada/theme/tada_look.dart';

/// The look's tokens for one brightness, carried in [ThemeData.extensions]. Widgets read
/// them with `context.tada`.
@immutable
class TadaTheme extends ThemeExtension<TadaTheme> {
  const TadaTheme({
    required this.look,
    required this.colors,
    required this.paints,
  });

  factory TadaTheme.of(TadaLook look, Brightness brightness) => TadaTheme(
    look: look,
    colors: look.colorsFor(brightness),
    paints: look.paintsFor(brightness),
  );

  final TadaLook look;
  final TadaColors colors;
  final Map<ListColor, ListPaint> paints;

  TadaType get text => look.type;
  TadaShape get shape => look.shape;
  TadaMotion get motion => look.motion;

  /// How the look paints [color].
  ListPaint paint(ListColor color) => paints[color] ?? paints.values.first;

  /// Today's colour: the look's, or the accent.
  ListPaint get todayPaint => look.todayPaint ?? ListPaint(colors.accent);

  /// This week's colour: the look's, or the blue list paint.
  ListPaint get weekPaint => look.weekPaint ?? paint(ListColor.blue);

  /// The page under [paint] (the current list's, Today's or This week's): tinted when the
  /// look says so.
  Color page(ListPaint paint) => colors.pageTint <= 0
      ? colors.bg
      : Color.alphaBlend(
          paint.base.withValues(alpha: colors.pageTint),
          colors.bg,
        );

  /// A chip's fill for a task of [paint].
  Color chipFill(ListPaint paint) => colors.chipTint == null
      ? colors.chip
      : Color.alphaBlend(
          paint.base.withValues(alpha: colors.chipTint!),
          colors.surface,
        );

  /// The shadow under a card or the quick-add bar of [paint].
  List<BoxShadow> cardShadows(ListPaint paint) {
    final tint = colors.shadowTint;
    if (tint == null) {
      return [
        BoxShadow(
          color: colors.shadow,
          blurRadius: 16,
          offset: const Offset(0, 6),
        ),
      ];
    }
    return [
      BoxShadow(
        color: paint.base.withValues(alpha: tint),
        blurRadius: 16,
        offset: const Offset(0, 6),
      ),
      if (colors.shadowEdgeTint > 0)
        BoxShadow(
          color: paint.base.withValues(alpha: colors.shadowEdgeTint),
          offset: const Offset(0, 2),
        ),
    ];
  }

  @override
  TadaTheme copyWith({
    TadaLook? look,
    TadaColors? colors,
    Map<ListColor, ListPaint>? paints,
  }) => TadaTheme(
    look: look ?? this.look,
    colors: colors ?? this.colors,
    paints: paints ?? this.paints,
  );

  /// Tokens don't interpolate; they switch halfway through a theme change.
  @override
  TadaTheme lerp(covariant TadaTheme? other, double t) =>
      other == null || t < 0.5 ? this : other;
}

extension TadaThemeContext on BuildContext {
  /// The current look's tokens.
  TadaTheme get tada => Theme.of(this).extension<TadaTheme>()!;
}

/// A Material theme built from [look] for [brightness], so stock widgets (sheets, menus,
/// pickers, fields, switches) match the look too.
ThemeData buildTadaTheme(TadaLook look, Brightness brightness) {
  final tada = TadaTheme.of(look, brightness);
  final c = tada.colors;
  final shape = look.shape;
  final accentWash = Color.alphaBlend(
    c.accent.withValues(alpha: 0.14),
    c.surface,
  );
  final scheme = ColorScheme(
    brightness: brightness,
    primary: c.accent,
    onPrimary: c.onAccent,
    primaryContainer: accentWash,
    onPrimaryContainer: c.ink,
    secondary: c.accent,
    onSecondary: c.onAccent,
    secondaryContainer: c.chip,
    onSecondaryContainer: c.ink,
    tertiary: c.accent,
    onTertiary: c.onAccent,
    error: c.danger,
    onError: c.bg,
    errorContainer: c.dangerFill,
    onErrorContainer: c.danger,
    surface: c.bg,
    onSurface: c.ink,
    onSurfaceVariant: c.ink2,
    surfaceContainerLowest: c.surface,
    surfaceContainerLow: c.surface,
    surfaceContainer: c.surface,
    surfaceContainerHigh: c.surface,
    surfaceContainerHighest: c.chip,
    surfaceTint: Colors.transparent,
    outline: c.ink3,
    outlineVariant: c.line,
    inverseSurface: c.snackFill,
    onInverseSurface: c.snackText,
    inversePrimary: c.snackActionColor,
    shadow: Colors.black,
    scrim: Colors.black,
  );
  final type = look.type;
  final roundedSheet = RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(
      top: Radius.circular(shape.sheetRadius),
    ),
  );
  final menuShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(16),
  );

  final theme = ThemeData(
    brightness: brightness,
    colorScheme: scheme,
    extensions: [tada],
    fontFamily: type.bodyFamily,
    fontFamilyFallback: type.fontFamilyFallback,
    scaffoldBackgroundColor: c.bg,
    canvasColor: c.bg,
    cardColor: c.surface,
    dividerColor: c.line,
    disabledColor: c.ink3,
    hintColor: c.ink3,
    splashFactory: InkRipple.splashFactory,
    splashColor: c.ink.withValues(alpha: 0.06),
    highlightColor: c.ink.withValues(alpha: 0.04),
    hoverColor: c.ink.withValues(alpha: 0.03),
    focusColor: c.ink.withValues(alpha: 0.08),
    iconTheme: IconThemeData(color: c.ink2, size: 22),
    dividerTheme: DividerThemeData(color: c.line, thickness: 1, space: 1),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: c.accent,
      selectionColor: c.accent.withValues(alpha: 0.28),
      selectionHandleColor: c.accent,
    ),
    inputDecorationTheme: InputDecorationThemeData(
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      hintStyle: type.inputStyle.copyWith(color: c.ink3),
      isDense: true,
      contentPadding: EdgeInsets.zero,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surface,
      modalBackgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      shape: roundedSheet,
      showDragHandle: true,
      dragHandleColor: c.isDark ? c.ink3 : c.checkIdle,
      dragHandleSize: const Size(36, 4),
      modalBarrierColor: Colors.black.withValues(alpha: c.isDark ? 0.5 : 0.28),
      clipBehavior: Clip.antiAlias,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: c.surface,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.black.withValues(alpha: c.isDark ? 0.6 : 0.22),
      elevation: 8,
      shape: c.isDark
          ? menuShape.copyWith(side: BorderSide(color: c.line))
          : menuShape,
      textStyle: type.inputStyle.copyWith(color: c.ink, fontSize: 15),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(c.surface),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        shape: WidgetStatePropertyAll(menuShape),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(shape.sheetRadius),
      ),
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      headerBackgroundColor: c.surface,
      headerForegroundColor: c.ink,
      dividerColor: c.line,
      todayBorder: BorderSide(color: c.accent),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(shape.sheetRadius),
      ),
    ),
    timePickerTheme: TimePickerThemeData(
      backgroundColor: c.surface,
      dialBackgroundColor: c.chip,
      hourMinuteColor: c.chip,
      dayPeriodColor: accentWash,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(shape.sheetRadius),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? c.onAccent : c.ink3,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? c.accent : c.chip,
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? c.accent : c.line,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: c.accent,
        foregroundColor: c.onAccent,
        disabledBackgroundColor: c.chip,
        disabledForegroundColor: c.ink3,
        minimumSize: const Size(64, 48),
        textStyle: type.display(
          const TextStyle(
            fontSize: 15,
            height: 20 / 15,
            fontWeight: FontWeight.w600,
          ),
        ),
        shape: const StadiumBorder(),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: c.accent,
        textStyle: type.display(
          const TextStyle(
            fontSize: 15,
            height: 20 / 15,
            fontWeight: FontWeight.w600,
          ),
        ),
        shape: const StadiumBorder(),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(foregroundColor: c.ink2),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: c.snackFill,
        borderRadius: BorderRadius.circular(8),
      ),
      textStyle: type.chipStyle.copyWith(color: c.snackText),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: c.snackFill,
      contentTextStyle: type.inputStyle.copyWith(
        color: c.snackText,
        fontSize: 14,
      ),
      actionTextColor: c.snackActionColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(shape.snackRadius),
      ),
    ),
    scrollbarTheme: const ScrollbarThemeData(
      thickness: WidgetStatePropertyAll(0),
    ),
  );
  final text = theme.textTheme.apply(bodyColor: c.ink, displayColor: c.ink);
  TextStyle? weighted(TextStyle? style) =>
      style == null ? null : type.weighted(style);
  return theme.copyWith(
    // Variable fonts show a weight only through their `wght` axis.
    textTheme: text.copyWith(
      displayLarge: weighted(text.displayLarge),
      displayMedium: weighted(text.displayMedium),
      displaySmall: weighted(text.displaySmall),
      headlineLarge: weighted(text.headlineLarge),
      headlineMedium: weighted(text.headlineMedium),
      headlineSmall: weighted(text.headlineSmall),
      titleLarge: weighted(text.titleLarge),
      titleMedium: weighted(text.titleMedium),
      titleSmall: weighted(text.titleSmall),
      bodyLarge: weighted(text.bodyLarge),
      bodyMedium: weighted(text.bodyMedium),
      bodySmall: weighted(text.bodySmall),
      labelLarge: weighted(text.labelLarge),
      labelMedium: weighted(text.labelMedium),
      labelSmall: weighted(text.labelSmall),
    ),
  );
}
