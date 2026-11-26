import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tada/fun/strike_text.dart';

const _ink = Color(0xFF202020);
const _style = TextStyle(color: _ink, fontSize: 16);

Widget _app(Widget child, {TextDirection direction = TextDirection.ltr}) =>
    MaterialApp(
      home: Scaffold(
        body: Directionality(
          textDirection: direction,
          child: Center(child: SizedBox(width: 200, child: child)),
        ),
      ),
    );

void main() {
  final strike = find.byType(StrikeText);
  Color? textColor(WidgetTester tester) => tester
      .widget<Text>(find.descendant(of: strike, matching: find.byType(Text)))
      .style
      ?.color;
  RenderObject painted(WidgetTester tester) => tester.renderObject(
    find.descendant(of: strike, matching: find.byType(CustomPaint)),
  );

  testWidgets(
    'strikes after its delay, fades the text, settles; unstrikes back',
    (tester) async {
      late StateSetter set;
      var struck = false;
      await tester.pumpWidget(
        _app(
          StatefulBuilder(
            builder: (context, setState) {
              set = setState;
              return StrikeText('Buy oat milk', struck: struck, style: _style);
            },
          ),
        ),
      );
      expect(textColor(tester), _ink);
      expect(painted(tester), isNot(paints..line()));

      set(() => struck = true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      // Still waiting out the 120 ms delay: no line yet.
      expect(painted(tester), isNot(paints..line()));
      expect(tester.binding.hasScheduledFrame, isTrue);
      await tester.pump(const Duration(milliseconds: 150));
      expect(painted(tester), paints..line());

      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(textColor(tester), _ink.withValues(alpha: 0.45));
      expect(
        painted(tester),
        paints..line(color: _ink.withValues(alpha: 0.45)),
      );

      set(() => struck = false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(tester.binding.hasScheduledFrame, isTrue);
      await tester.pumpAndSettle();
      expect(textColor(tester), _ink);
      expect(painted(tester), isNot(paints..line()));
    },
  );

  testWidgets('built struck: struck at once, no animation', (tester) async {
    await tester.pumpWidget(
      _app(const StrikeText('Water the plants', struck: true, style: _style)),
    );
    expect(tester.binding.transientCallbackCount, 0);
    expect(textColor(tester), _ink.withValues(alpha: 0.45));
    expect(painted(tester), paints..line());
  });

  testWidgets('a long title strikes every line', (tester) async {
    await tester.pumpWidget(
      _app(
        const StrikeText(
          'Renew the passport before the trip to see the family in spring',
          struck: true,
          style: _style,
          maxLines: 3,
        ),
      ),
    );
    expect(
      painted(tester),
      paints
        ..line()
        ..line(),
    );
  });

  testWidgets('right to left and calm both work', (tester) async {
    late StateSetter set;
    var struck = false;
    await tester.pumpWidget(
      _app(
        StatefulBuilder(
          builder: (context, setState) {
            set = setState;
            return StrikeText(
              'مرحبا',
              struck: struck,
              style: _style,
              calm: true,
            );
          },
        ),
        direction: TextDirection.rtl,
      ),
    );
    set(() => struck = true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 121));
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(painted(tester), paints..line());
  });
}
