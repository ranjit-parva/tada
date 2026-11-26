import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tada/fun/jelly_card.dart';

class _Counter extends StatefulWidget {
  const _Counter();

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  @override
  Widget build(BuildContext context) => const SizedBox(width: 300, height: 64);
}

void main() {
  Widget card({required bool done, bool? calm, bool reduceMotion = false}) =>
      MediaQuery(
        data: MediaQueryData(disableAnimations: reduceMotion),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: JellyCard(
              done: done,
              tint: const Color(0xFF7C5CFF),
              calm: calm,
              child: const _Counter(),
            ),
          ),
        ),
      );

  Matrix4 matrix(WidgetTester tester) => tester
      .widget<Transform>(
        find.descendant(
          of: find.byType(JellyCard),
          matching: find.byType(Transform),
        ),
      )
      .transform;

  Color flash(WidgetTester tester) {
    final box = tester.widget<DecoratedBox>(
      find.descendant(
        of: find.byType(JellyCard),
        matching: find.byType(DecoratedBox),
      ),
    );
    return (box.decoration as BoxDecoration).color!;
  }

  testWidgets('ticking wobbles and flashes, then rests', (tester) async {
    await tester.pumpWidget(card(done: false));
    final state = tester.state(find.byType(_Counter));
    await tester.pumpWidget(card(done: true));
    expect(tester.binding.transientCallbackCount, greaterThan(0));

    await tester.pump(const Duration(milliseconds: 80));
    expect(matrix(tester).entry(0, 0), greaterThan(1.02)); // wider
    expect(matrix(tester).entry(1, 1), lessThan(0.99)); // shorter
    await tester.pump(const Duration(milliseconds: 40));
    expect(flash(tester).a, greaterThan(0.25));

    await tester.pump(const Duration(milliseconds: 160));
    expect(matrix(tester).entry(1, 1), greaterThan(1.0)); // taller now

    await tester.pumpAndSettle();
    expect(matrix(tester).isIdentity(), isTrue);
    expect(flash(tester).a, 0);
    // The card's own state survives the wobble.
    expect(tester.state(find.byType(_Counter)), same(state));
  });

  testWidgets('first build, untick and calm stay still', (tester) async {
    await tester.pumpWidget(card(done: true));
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pumpWidget(card(done: false));
    expect(tester.binding.transientCallbackCount, 0);

    await tester.pumpWidget(card(done: true, calm: true));
    expect(tester.binding.transientCallbackCount, 0);

    await tester.pumpWidget(card(done: false, reduceMotion: true));
    await tester.pumpWidget(card(done: true, reduceMotion: true));
    expect(tester.binding.transientCallbackCount, 0);
    expect(matrix(tester).isIdentity(), isTrue);
  });
}
