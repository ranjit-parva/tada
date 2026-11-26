import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tada/fun/daily_ring.dart';
import 'package:tada/fun/streak_badge.dart';

Widget _app(Widget child) => MaterialApp(
  home: Scaffold(body: Center(child: child)),
);

void main() {
  group('DailyRing', () {
    testWidgets('labels itself; filling up animates, spins once and settles', (
      tester,
    ) async {
      late StateSetter set;
      var done = 2;
      await tester.pumpWidget(
        _app(
          StatefulBuilder(
            builder: (context, setState) {
              set = setState;
              return DailyRing(done: done, goal: 3);
            },
          ),
        ),
      );
      expect(find.bySemanticsLabel('2 of 3 done today'), findsOneWidget);
      expect(tester.binding.transientCallbackCount, 0);

      set(() => done = 3);
      await tester.pump();
      // Past the 300 ms fill, still inside the 600 ms spin.
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.binding.hasScheduledFrame, isTrue);
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(find.bySemanticsLabel('3 of 3 done today'), findsOneWidget);
    });

    testWidgets('B defaults: 64 px, 4 px strokes, white track on light', (
      tester,
    ) async {
      await tester.pumpWidget(_app(const DailyRing(done: 1, goal: 4)));
      expect(tester.getSize(find.byType(DailyRing)), const Size(64, 64));
      final ring = tester.renderObject(
        find.descendant(
          of: find.byType(DailyRing),
          matching: find.byType(CustomPaint),
        ),
      );
      expect(
        ring,
        paints
          ..circle(
            color: const Color(0xE6FFFFFF),
            radius: 29,
            strokeWidth: 4,
            style: PaintingStyle.stroke,
          )
          ..arc(color: const Color(0xFF5B3FD9), strokeWidth: 4),
      );
    });

    testWidgets('dark theme: a faint white track', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: Brightness.dark),
          home: const Scaffold(
            body: Center(child: DailyRing(done: 0, goal: 3)),
          ),
        ),
      );
      final ring = tester.renderObject(
        find.descendant(
          of: find.byType(DailyRing),
          matching: find.byType(CustomPaint),
        ),
      );
      expect(ring, paints..circle(color: const Color(0x22FFFFFF)));
    });

    testWidgets('already full on first build: no celebration', (tester) async {
      await tester.pumpWidget(
        _app(const DailyRing(done: 5, goal: 5, segmented: true)),
      );
      expect(tester.binding.transientCallbackCount, 0);
    });

    testWidgets('calm: a 120 ms change, no spin', (tester) async {
      late StateSetter set;
      var done = 1;
      await tester.pumpWidget(
        _app(
          StatefulBuilder(
            builder: (context, setState) {
              set = setState;
              return DailyRing(done: done, goal: 2, calm: true);
            },
          ),
        ),
      );
      set(() => done = 2);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 121));
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets(
      'segmented: one arc per task, done ones in their colours, a child inside',
      (tester) async {
        await tester.pumpWidget(
          _app(
            const DailyRing(
              done: 2,
              goal: 4,
              segmented: true,
              segmentColors: [Color(0xFFFF5A47), Color(0xFF2E9BFF)],
              child: Text('2/4'),
            ),
          ),
        );
        expect(find.text('2/4'), findsOneWidget);
        final ring = tester.renderObject(
          find.descendant(
            of: find.byType(DailyRing),
            matching: find.byType(CustomPaint),
          ),
        );
        // Track and fill for the two done segments, then the two open tracks.
        expect(
          ring,
          paints
            ..arc()
            ..arc(color: const Color(0xFFFF5A47))
            ..arc()
            ..arc(color: const Color(0xFF2E9BFF))
            ..arc()
            ..arc(),
        );
        expect(find.bySemanticsLabel('2 of 4 done today'), findsOneWidget);
      },
    );
  });

  group('StreakBadge', () {
    Matrix4 transformOf(WidgetTester tester, String key) =>
        tester.widget<Transform>(find.byKey(ValueKey(key))).transform;
    BoxDecoration pill(WidgetTester tester) =>
        tester
                .widget<Container>(
                  find.descendant(
                    of: find.byType(StreakBadge),
                    matching: find.byType(Container),
                  ),
                )
                .decoration!
            as BoxDecoration;

    testWidgets('a white pill with the flame and the number; labels itself', (
      tester,
    ) async {
      await tester.pumpWidget(_app(const StreakBadge(days: 6)));
      expect(find.text('🔥'), findsOneWidget);
      expect(find.text('6'), findsOneWidget);
      expect(find.bySemanticsLabel('6 day streak'), findsOneWidget);
      final decoration = pill(tester);
      expect(decoration.color, const Color(0xFFFFFFFF));
      expect(decoration.borderRadius, BorderRadius.circular(17));
      expect(decoration.boxShadow, hasLength(2));
      expect((decoration.border! as Border).top.color.a, 0);
      expect(tester.getSize(find.byType(Container)).height, 34);
    });

    testWidgets('the first tick wiggles the flame and flips the number in', (
      tester,
    ) async {
      late StateSetter set;
      var days = 4;
      var lit = false;
      await tester.pumpWidget(
        _app(
          StatefulBuilder(
            builder: (context, setState) {
              set = setState;
              return StreakBadge(days: days, lit: lit);
            },
          ),
        ),
      );
      expect(tester.binding.transientCallbackCount, 0);

      set(() {
        days = 5;
        lit = true;
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      // A third of the way into the wiggle: turned and grown.
      final flame = transformOf(tester, 'streak-flame');
      expect(flame.getMaxScaleOnAxis(), greaterThan(1.1));
      expect(flame.entry(0, 1), isNot(0));
      // The new number is part way through its flip; the old one is gone.
      expect(find.text('4'), findsNothing);
      expect(find.text('5'), findsOneWidget);
      expect(transformOf(tester, 'streak-number').entry(1, 1), lessThan(1));

      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(find.bySemanticsLabel('5 day streak'), findsOneWidget);
      expect(transformOf(tester, 'streak-flame').getMaxScaleOnAxis(), 1);
      expect(transformOf(tester, 'streak-number').entry(1, 1), 1);
    });

    testWidgets('gold border on milestone days only', (tester) async {
      late StateSetter set;
      var days = 6;
      await tester.pumpWidget(
        _app(
          StatefulBuilder(
            builder: (context, setState) {
              set = setState;
              return StreakBadge(days: days, calm: true);
            },
          ),
        ),
      );
      Color border() => (pill(tester).border! as Border).top.color;
      expect(border().a, 0);
      set(() => days = 7);
      await tester.pump();
      expect(border(), const Color(0xFFFFC93C));
      set(() => days = 8);
      await tester.pump();
      expect(border().a, 0);
      set(() => days = 30);
      await tester.pump();
      expect(border(), const Color(0xFFFFC93C));
    });

    testWidgets('dark theme: the dark pill', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: Brightness.dark),
          home: const Scaffold(body: Center(child: StreakBadge(days: 3))),
        ),
      );
      expect(pill(tester).color, const Color(0xFF241D3F));
    });

    testWidgets('calm and going down: plain swaps, no motion', (tester) async {
      late StateSetter set;
      var days = 1;
      bool? calm = true;
      await tester.pumpWidget(
        _app(
          StatefulBuilder(
            builder: (context, setState) {
              set = setState;
              return StreakBadge(days: days, calm: calm);
            },
          ),
        ),
      );
      set(() => days = 2);
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(find.text('2'), findsOneWidget);
      expect(transformOf(tester, 'streak-flame').getMaxScaleOnAxis(), 1);

      set(() {
        calm = false;
        days = 1;
      });
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(find.text('1'), findsOneWidget);
    });
  });
}
