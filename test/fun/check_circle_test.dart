import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tada/fun/check_circle.dart';

Widget _app(Widget child) => MaterialApp(
  home: Scaffold(body: Center(child: child)),
);

/// A check whose value the test flips from outside, like an undo would.
Widget _hosted({
  required bool value,
  required void Function(StateSetter) onSetter,
  bool? calm,
}) {
  var current = value;
  return _app(
    StatefulBuilder(
      builder: (context, setState) {
        onSetter(
          (fn) => setState(() {
            fn();
          }),
        );
        return TadaCheck(
          value: current,
          calm: calm,
          onChanged: (v, _) => setState(() => current = v),
        );
      },
    ),
  );
}

void main() {
  final check = find.byType(TadaCheck);

  testWidgets(
    'a tap ticks it: onChanged(true, centre), checked, then settles',
    (tester) async {
      bool? value;
      Offset? origin;
      await tester.pumpWidget(
        _app(
          TadaCheck(
            value: false,
            semanticLabel: 'Buy milk',
            onChanged: (v, o) {
              value = v;
              origin = o;
            },
          ),
        ),
      );
      expect(
        tester.getSemantics(check),
        isSemantics(
          label: 'Buy milk',
          hasCheckedState: true,
          isChecked: false,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );

      await tester.tap(check);
      await tester.pump();
      expect(value, isTrue);
      expect(origin, tester.getCenter(check));
      // Optimistic: checked at once, though the parent never rebuilt it.
      expect(tester.getSemantics(check), isSemantics(isChecked: true));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.binding.hasScheduledFrame, isTrue);

      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.getSemantics(check), isSemantics(isChecked: true));
    },
  );

  testWidgets(
    'starts checked without animating; an outside change animates back',
    (tester) async {
      late StateSetter set;
      var value = true;
      await tester.pumpWidget(
        _app(
          StatefulBuilder(
            builder: (context, setState) {
              set = setState;
              return TadaCheck(
                value: value,
                onChanged: (v, _) => setState(() => value = v),
              );
            },
          ),
        ),
      );
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.getSemantics(check), isSemantics(isChecked: true));

      set(() => value = false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(tester.binding.hasScheduledFrame, isTrue);
      await tester.pumpAndSettle();
      expect(tester.getSemantics(check), isSemantics(isChecked: false));
      expect(tester.binding.hasScheduledFrame, isFalse);
    },
  );

  testWidgets('a tap and an untick through the parent round-trip', (
    tester,
  ) async {
    late StateSetter set;
    await tester.pumpWidget(_hosted(value: false, onSetter: (s) => set = s));
    await tester.tap(check);
    await tester.pumpAndSettle();
    expect(tester.getSemantics(check), isSemantics(isChecked: true));
    await tester.tap(check);
    await tester.pumpAndSettle();
    expect(tester.getSemantics(check), isSemantics(isChecked: false));
    set(() {});
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('disabled: dimmed and ignores taps', (tester) async {
    await tester.pumpWidget(
      _app(const TadaCheck(value: false, onChanged: null)),
    );
    await tester.tap(check, warnIfMissed: false);
    await tester.pump();
    expect(
      tester.getSemantics(check),
      isSemantics(isChecked: false, hasEnabledState: true, isEnabled: false),
    );
    final opacity = tester.widget<Opacity>(
      find.descendant(of: check, matching: find.byType(Opacity)),
    );
    expect(opacity.opacity, 0.4);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('onPressDown fires with the centre', (tester) async {
    Offset? pressed;
    await tester.pumpWidget(
      _app(
        TadaCheck(
          value: false,
          onPressDown: (o) => pressed = o,
          onChanged: (_, _) {},
        ),
      ),
    );
    final gesture = await tester.startGesture(tester.getCenter(check));
    await tester.pump(const Duration(milliseconds: 200));
    expect(pressed, tester.getCenter(check));
    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets('Space ticks it when focused', (tester) async {
    bool? value;
    await tester.pumpWidget(
      _app(TadaCheck(value: false, onChanged: (v, _) => value = v)),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(value, isTrue);
  });

  testWidgets('calm: a 120 ms cross-fade, no spring', (tester) async {
    await tester.pumpWidget(
      _hosted(value: false, calm: true, onSetter: (_) {}),
    );
    await tester.tap(check);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 121));
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.getSemantics(check), isSemantics(isChecked: true));
  });

  testWidgets('a press squashes it (animating), calm does not', (tester) async {
    await tester.pumpWidget(_hosted(value: false, onSetter: (_) {}));
    final gesture = await tester.startGesture(tester.getCenter(check));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.pump(const Duration(milliseconds: 100));
    // Fully squashed and holding: nothing moves until the finger lifts.
    expect(tester.binding.hasScheduledFrame, isFalse);
    await gesture.up();
    await tester.pump();
    // The tick's 440 ms spring is running.
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.pumpAndSettle();
    expect(tester.getSemantics(check), isSemantics(isChecked: true));

    await tester.pumpWidget(
      _hosted(value: false, calm: true, onSetter: (_) {}),
    );
    await tester.pumpAndSettle();
    final calmGesture = await tester.startGesture(tester.getCenter(check));
    await tester.pump(const Duration(milliseconds: 40));
    expect(tester.binding.hasScheduledFrame, isFalse);
    await calmGesture.cancel();
  });

  Widget scrolling(void Function(Offset) onPress, CheckChanged onChanged) =>
      _app(
        SizedBox(
          height: 300,
          child: ListView(
            children: [
              const SizedBox(height: 100),
              Center(
                child: TadaCheck(
                  value: false,
                  onPressDown: onPress,
                  onChanged: onChanged,
                ),
              ),
              const SizedBox(height: 600),
            ],
          ),
        ),
      );

  testWidgets(
    'in a scrolling list the squash lands at once, the squish on tap',
    (tester) async {
      Offset? pressed;
      bool? value;
      await tester.pumpWidget(
        scrolling((o) => pressed = o, (v, _) => value = v),
      );
      final gesture = await tester.startGesture(tester.getCenter(check));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 30));
      expect(tester.binding.hasScheduledFrame, isTrue); // squashing already
      expect(pressed, isNull); // the arena hasn't called it a tap yet
      await tester.pump(const Duration(milliseconds: 100));
      expect(pressed, isNotNull); // the press timeout did
      await gesture.up();
      await tester.pumpAndSettle();
      expect(value, isTrue);
    },
  );

  testWidgets('a scroll that starts on a check box stays silent', (
    tester,
  ) async {
    Offset? pressed;
    bool? value;
    await tester.pumpWidget(scrolling((o) => pressed = o, (v, _) => value = v));
    final gesture = await tester.startGesture(tester.getCenter(check));
    for (var i = 0; i < 6; i++) {
      await gesture.moveBy(const Offset(0, -12));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await tester.pumpAndSettle();
    expect(pressed, isNull);
    expect(value, isNull);
  });

  testWidgets('B look: list-colour ring when empty; fill, gloss, white mark', (
    tester,
  ) async {
    const grape = Color(0xFF7C5CFF);
    late StateSetter set;
    var value = false;
    await tester.pumpWidget(
      _app(
        StatefulBuilder(
          builder: (context, setState) {
            set = setState;
            return TadaCheck(
              value: value,
              color: grape,
              onChanged: (v, _) => setState(() => value = v),
            );
          },
        ),
      ),
    );
    RenderObject painted() => tester.renderObject(
      find.descendant(of: check, matching: find.byType(CustomPaint)).first,
    );
    // Empty: only the 2.5 px ring, in the list colour.
    expect(
      painted(),
      paints
        ..rrect(color: grape, strokeWidth: 2.5, style: PaintingStyle.stroke),
    );
    expect(painted(), isNot(paints..circle()));
    expect(painted(), isNot(paints..path()));

    set(() => value = true);
    await tester.pumpAndSettle();
    // Done: the filled bubble, its shade, the white highlight and the white mark.
    expect(
      painted(),
      paints
        ..rrect(color: grape, style: PaintingStyle.fill)
        ..rrect()
        ..circle()
        ..path(color: const Color(0xFFFFFFFF), style: PaintingStyle.stroke),
    );
  });

  testWidgets('calm follows the platform unless set', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    await tester.pumpWidget(_hosted(value: false, onSetter: (_) {}));
    await tester.tap(check);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 121));
    expect(tester.binding.hasScheduledFrame, isFalse);

    await tester.pumpWidget(
      _hosted(value: false, calm: false, onSetter: (_) {}),
    );
    await tester.pumpAndSettle();
    await tester.tap(check);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 121));
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.pumpAndSettle();
  });
}
