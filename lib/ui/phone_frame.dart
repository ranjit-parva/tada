import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'package:tada/theme/tada_theme.dart';

/// On a window wider than a phone, shows the app as a centred phone-width column (the
/// look's `phoneMaxWidth`) on the backdrop colour, so it looks like the phone app. Sheets,
/// menus and celebrations stay inside the column.
class PhoneFrame extends StatelessWidget {
  const PhoneFrame({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tada = context.tada;
    final maxWidth = tada.shape.phoneMaxWidth;
    final media = MediaQuery.of(context);
    if (media.size.width <= maxWidth + 1) return child;
    final width = math.min(media.size.width, maxWidth);
    return ColoredBox(
      color: tada.colors.backdrop,
      child: Center(
        child: Container(
          width: width,
          decoration: BoxDecoration(
            color: tada.colors.bg,
            border: Border.symmetric(
              vertical: BorderSide(color: tada.colors.line),
            ),
          ),
          clipBehavior: Clip.hardEdge,
          child: MediaQuery(
            data: media.copyWith(size: Size(width, media.size.height)),
            child: child,
          ),
        ),
      ),
    );
  }
}
