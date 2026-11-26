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
    Matrix4 flameTransform(WidgetTester tester) => tester
        .widget<Transform>(
          find
              .descendant(
                of: find.byType(StreakBadge),
                matching: find.byType(Transform),
              )
              .first,
        )
        .transform;

    testWidgets('labels itself; going up pops the flame and rolls the number', (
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
      expect(find.bySemanticsLabel('4 day streak'), findsOneWidget);
      expect(find.text('4'), findsOneWidget);
      expect(tester.binding.transientCallbackCount, 0);

      set(() {
        days = 5;
        lit = true;
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 140));
      expect(flameTransform(tester).getMaxScaleOnAxis(), greaterThan(1.2));
      expect(find.text('4'), findsOneWidget); // rolling out
      expect(find.text('5'), findsOneWidget); // rolling in

      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(find.text('4'), findsNothing);
      expect(find.bySemanticsLabel('5 day streak'), findsOneWidget);
      expect(flameTransform(tester).getMaxScaleOnAxis(), 1);
    });

    testWidgets('calm: a cross-fade, no pop', (tester) async {
      late StateSetter set;
      var days = 1;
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
      set(() => days = 2);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(flameTransform(tester).getMaxScaleOnAxis(), 1);
      await tester.pump(const Duration(milliseconds: 61));
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(find.text('2'), findsOneWidget);
    });
  });
}
