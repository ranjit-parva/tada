import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:tada/data/data.dart';
import 'package:tada/fun/check_circle.dart';
import 'package:tada/fun/combo.dart';
import 'package:tada/fun/fun_settings.dart';
import 'package:tada/theme/theme_mode.dart';
import 'package:tada/ui/home_screen.dart';
import 'package:tada/ui/task_tile.dart';

import 'harness.dart';

const _first = 'Tap the circle to finish me 🎉';
const _second = 'Swipe me away to delete';
const _third = "Add one: try 'water plants tomorrow 9am'";

Finder _checkOf(String title) => find.byWidgetPredicate(
  (widget) => widget is TadaCheck && widget.semanticLabel == title,
);

Finder _tab(String id) => find.byKey(ValueKey('tab-$id'));

/// Scrolls the switcher to [tab] and taps it.
Future<void> _tapTab(WidgetTester tester, Finder tab) async {
  await tester.ensureVisible(tab);
  await tester.pumpAndSettle();
  await tester.tap(tab);
  await tester.pumpAndSettle();
}

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(HomeScreen)));

void main() {
  group('quick add', () {
    testWidgets('highlights what it understood and adds to the current list', (
      tester,
    ) async {
      final app = Harness(tester);
      await app.pump();

      await tester.enterText(
        find.byKey(const ValueKey('quick-add')),
        'Water plants tomorrow 9am weekly',
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('quick-chip-date')), findsOneWidget);
      expect(find.text('Tomorrow 9 am'), findsOneWidget);
      expect(find.byKey(const ValueKey('quick-chip-repeat')), findsOneWidget);

      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      final task = app.data.tasks.singleWhere((t) => t.title == 'Water plants');
      expect(task.listId, app.firstList.id);
      expect(task.dueDate, const LocalDate(2026, 11, 27));
      expect(task.dueTime, 9 * 60);
      expect(task.repeat, Repeat.weekly);
      expect(find.widgetWithText(TaskTile, 'Water plants'), findsOneWidget);

      // Cleared, and still focused for the next one.
      final field = tester.widget<TextField>(
        find.byKey(const ValueKey('quick-add')),
      );
      expect(field.controller!.text, isEmpty);
      expect(field.focusNode!.hasFocus, isTrue);
      await app.settle();
    });

    testWidgets('from Today: the first list, due today, or the #list named', (
      tester,
    ) async {
      final app = Harness(tester);
      await app.pump();
      await _tapTab(tester, _tab('today'));

      await tester.enterText(
        find.byKey(const ValueKey('quick-add')),
        'Call the bank',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      final bank = app.data.tasks.singleWhere(
        (t) => t.title == 'Call the bank',
      );
      expect(bank.listId, app.firstList.id);
      expect(bank.dueDate, const LocalDate(2026, 11, 26));
      expect(find.widgetWithText(TaskTile, 'Call the bank'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('quick-add')),
        'Milk #groceries',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      final milk = app.data.tasks.singleWhere((t) => t.title == 'Milk');
      expect(app.data.list(milk.listId)!.name, 'Groceries');
      expect(milk.dueDate, const LocalDate(2026, 11, 26));
      await app.settle();
    });
  });

  group('finishing a task', () {
    testWidgets(
      'celebrates, holds the row, moves it to Completed, and undoes',
      (tester) async {
        final app = Harness(tester);
        await app.pump();
        final id = app.data.tasks.singleWhere((t) => t.title == _first).id;

        await tester.tap(_checkOf(_first));
        await tester.pump();
        expect(app.data.task(id)!.done, isTrue);
        expect(app.celebrations.calls, ['completed 1 1']);
        await tester.pump(const Duration(milliseconds: 100));
        // The fun line is the engine's sticker; the snackbar names the task.
        expect(find.text('Done: $_first'), findsOneWidget);
        expect(find.text('Undo'), findsOneWidget);

        // The row stays put while the check and strike play...
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.widgetWithText(TaskTile, _first), findsOneWidget);
        expect(find.text('Completed (1)'), findsNothing);
        // ...then moves to Completed.
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();
        expect(find.widgetWithText(TaskTile, _first), findsNothing);
        expect(find.text('Completed (1)'), findsOneWidget);

        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        expect(app.data.task(id)!.done, isFalse);
        expect(app.celebrations.calls.last, 'uncompleted');
        expect(find.widgetWithText(TaskTile, _first), findsOneWidget);
        expect(find.text('Completed (1)'), findsNothing);
        await app.settle();
      },
    );

    testWidgets(
      'ticking again during the hold undoes it; the next tap is free',
      (tester) async {
        final app = Harness(tester);
        await app.pump();

        await tester.tap(_checkOf(_first));
        await tester.pump(const Duration(milliseconds: 100));
        // Another row can be ticked at once.
        await tester.tap(_checkOf(_second));
        await tester.pump(const Duration(milliseconds: 100));
        expect(app.celebrations.calls, ['completed 1 1', 'completed 2 1']);

        await tester.tap(_checkOf(_first));
        await tester.pump();
        final first = app.data.tasks.singleWhere((t) => t.title == _first);
        expect(first.done, isFalse);
        expect(app.celebrations.calls.last, 'uncompleted');

        await app.settle();
        expect(find.widgetWithText(TaskTile, _first), findsOneWidget);
        expect(find.text('Completed (1)'), findsOneWidget);
      },
    );

    testWidgets('passes the list\'s emoji for the fountain', (tester) async {
      final app = Harness(tester);
      await app.pump();
      await tester.tap(_checkOf(_first));
      await tester.pump();
      expect(app.celebrations.emojis, ['✨']);
      expect(app.celebrations.calls, ['completed 1 1']);
      await app.settle();
    });

    testWidgets('clearing a list calls listCleared', (tester) async {
      final app = Harness(tester);
      await app.pump();
      for (final title in [_first, _second, _third]) {
        await tester.tap(_checkOf(title));
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(app.celebrations.calls.last, 'cleared My Tasks');
      // While the engine's own "All done!" plays, the empty state keeps quiet...
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(milliseconds: 600));
      double opacity() => tester
          .widget<AnimatedOpacity>(
            find
                .ancestor(
                  of: find.text('All done! 🎈'),
                  matching: find.byType(AnimatedOpacity),
                )
                .first,
          )
          .opacity;
      expect(opacity(), 0);
      // ...then fades in.
      await app.settle();
      expect(opacity(), 1);
      expect(find.text('All done! 🎈'), findsOneWidget);
      expect(find.text('Completed (3)'), findsOneWidget);
    });

    testWidgets(
      'a ×5 combo sweeps the page\'s hue once; stepping back does not',
      (tester) async {
        final app = Harness(tester);
        await app.pump();
        final combo = _container(tester).read(comboStepProvider.notifier);
        Finder sweep() => find.descendant(
          of: find.byType(HomeScreen),
          matching: find.byType(ColorFiltered),
        );

        combo.set(4);
        await tester.pump();
        combo.set(5);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(sweep(), findsOneWidget);
        await tester.pumpAndSettle();
        expect(sweep(), findsNothing);

        combo.set(6);
        await tester.pump();
        combo.set(5); // an untick steps back to ×5
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(sweep(), findsNothing);
      },
    );

    testWidgets('calm mode never sweeps the hue', (tester) async {
      final app = Harness(tester);
      await app.pump();
      final container = _container(tester);
      await container.read(funSettingsProvider.notifier).setCalm(true);
      container.read(comboStepProvider.notifier).set(4);
      await tester.pump();
      container.read(comboStepProvider.notifier).set(5);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        find.descendant(
          of: find.byType(HomeScreen),
          matching: find.byType(ColorFiltered),
        ),
        findsNothing,
      );
    });

    testWidgets('unticking from Completed reopens it', (tester) async {
      final app = Harness(tester);
      await app.pump();
      await tester.tap(_checkOf(_second));
      await app.settle();

      await tester.tap(find.text('Completed (1)'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(DoneTile, _second), findsOneWidget);

      await tester.tap(_checkOf(_second));
      await tester.pumpAndSettle();
      final task = app.data.tasks.singleWhere((t) => t.title == _second);
      expect(task.done, isFalse);
      expect(app.celebrations.calls.last, 'uncompleted');
      expect(find.text('Completed (1)'), findsNothing);
      await app.settle();
    });
  });

  testWidgets('swiping a task away deletes it, with Undo', (tester) async {
    final app = Harness(tester);
    await app.pump();

    await tester.drag(find.text(_second), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(app.data.tasks.where((t) => t.title == _second), isEmpty);
    expect(find.text('Task deleted'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(app.data.tasks.where((t) => t.title == _second), hasLength(1));
    expect(find.widgetWithText(TaskTile, _second), findsOneWidget);
    await app.settle();
  });

  testWidgets('a long press drags a task to a new place', (tester) async {
    final app = Harness(tester);
    await app.pump();

    final gesture = await tester.startGesture(
      tester.getCenter(find.text(_third)),
    );
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
    await gesture.moveBy(const Offset(0, -150));
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.moveBy(const Offset(0, -20));
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.up();
    await tester.pumpAndSettle();

    final open = app.data.tasksIn(app.firstList.id).open;
    expect(open.first.title, _third);
    // Phones drag by a long press; no grips.
    expect(find.byKey(const ValueKey('drag-grip')), findsNothing);
    await app.settle();
  });

  testWidgets(
    'with a mouse, a card shows its grip on hover and drags by it at once',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      try {
        final app = Harness(tester);
        await app.pump();
        Finder card(String title) => find.widgetWithText(TaskTile, title);
        Finder gripOf(String title) => find.descendant(
          of: card(title),
          matching: find.byKey(const ValueKey('drag-grip')),
        );
        double shown(String title) => tester
            .widget<AnimatedOpacity>(
              find.descendant(
                of: gripOf(title),
                matching: find.byType(AnimatedOpacity),
              ),
            )
            .opacity;

        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: const Offset(200, 600));
        addTearDown(mouse.removePointer);
        await tester.pump();
        expect(shown(_third), 0);
        await mouse.moveTo(tester.getCenter(card(_third)));
        await tester.pumpAndSettle();
        expect(shown(_third), 1);
        expect(shown(_first), 0);

        // A click on the grip doesn't open the task.
        await tester.tap(gripOf(_third), kind: PointerDeviceKind.mouse);
        await tester.pumpAndSettle();
        expect(find.byType(BottomSheet), findsNothing);

        // Press, move, release: no long press needed.
        final drag = await tester.startGesture(
          tester.getCenter(gripOf(_third)),
          kind: PointerDeviceKind.mouse,
        );
        await tester.pump(const Duration(milliseconds: 50));
        for (var i = 0; i < 10; i++) {
          await drag.moveBy(const Offset(0, -20));
          await tester.pump(const Duration(milliseconds: 30));
        }
        await drag.up();
        await tester.pumpAndSettle();

        final open = app.data.tasksIn(app.firstList.id).open;
        expect(open.map((t) => t.title), [_third, _first, _second]);
        expect(app.data.task(open.first.id)!.done, isFalse);
        await app.settle();
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  testWidgets('switching lists shows their tasks; Today shows what is due', (
    tester,
  ) async {
    final app = Harness(tester);
    await app.pump();
    final groceries = app.data.lists.singleWhere((l) => l.name == 'Groceries');

    await _tapTab(tester, _tab(groceries.id));
    expect(find.byKey(const ValueKey('header-title')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('header-title'))).data,
      'Groceries',
    );
    expect(find.text('Avocados 🥑'), findsOneWidget);
    expect(find.text(_second), findsNothing);

    await _tapTab(tester, _tab('today'));
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('header-title'))).data,
      'Today',
    );
    expect(find.widgetWithText(TaskTile, _first), findsOneWidget);
    expect(find.text(_second), findsNothing);

    // Nothing due: a friendly line.
    await tester.tap(_checkOf(_first));
    await app.settle();
    expect(find.text('Nothing due today'), findsOneWidget);
    expect(app.celebrations.calls.last, 'cleared Today');
  });

  testWidgets('the details sheet edits the due date, time and repeat', (
    tester,
  ) async {
    final app = Harness(tester);
    await app.pump();
    final id = app.data.tasks.singleWhere((t) => t.title == _second).id;

    await tester.tap(find.text(_second));
    await tester.pumpAndSettle();
    expect(find.text('Due date'), findsOneWidget);

    await tester.tap(find.text('Tomorrow'));
    await tester.pumpAndSettle();
    expect(app.data.task(id)!.dueDate, const LocalDate(2026, 11, 27));

    await tester.tap(find.text('Weekly'));
    await tester.pumpAndSettle();
    expect(app.data.task(id)!.repeat, Repeat.weekly);

    await tester.enterText(
      find.byKey(const ValueKey('details-notes')),
      'By Friday',
    );
    await tester.tapAt(const Offset(200, 40)); // the barrier closes the sheet
    await tester.pumpAndSettle();
    expect(app.data.task(id)!.notes, 'By Friday');

    final row = find.widgetWithText(TaskTile, _second);
    expect(
      find.descendant(of: row, matching: find.text('Tomorrow')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: row, matching: find.text('Weekly')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: row, matching: find.text('By Friday')),
      findsOneWidget,
    );
    await app.settle();
  });

  testWidgets('the details sheet deletes a task, with Undo', (tester) async {
    final app = Harness(tester);
    await app.pump();

    await tester.tap(find.text(_second));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('details-delete')));
    await tester.pumpAndSettle();
    expect(app.data.tasks.where((t) => t.title == _second), isEmpty);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(app.data.tasks.where((t) => t.title == _second), hasLength(1));
    await app.settle();
  });

  group('lists', () {
    testWidgets('creates a list with a name, an emoji and a colour', (
      tester,
    ) async {
      final app = Harness(tester);
      await app.pump();

      await _tapTab(tester, find.byKey(const ValueKey('tab-new-list')));
      expect(find.text('New list'), findsWidgets);
      await tester.enterText(find.byKey(const ValueKey('list-name')), 'Work');
      await tester.tap(find.text('💼'));
      await tester.tap(find.byKey(const ValueKey('list-color-blue')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('list-save')));
      await tester.pumpAndSettle();

      final work = app.data.lists.singleWhere((l) => l.name == 'Work');
      expect(work.emoji, '💼');
      expect(work.color, ListColor.blue);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('header-title'))).data,
        'Work',
      );
      expect(find.text('Nothing here yet'), findsOneWidget);
      await app.settle();
    });

    testWidgets('deletes a list with Undo', (tester) async {
      final app = Harness(tester);
      await app.pump();
      final groceries = app.data.lists.singleWhere(
        (l) => l.name == 'Groceries',
      );

      await tester.ensureVisible(_tab(groceries.id));
      await tester.pumpAndSettle();
      await tester.longPress(_tab(groceries.id));
      await tester.pumpAndSettle();
      expect(find.text('Edit list'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('list-delete')));
      await tester.pumpAndSettle();
      expect(app.data.list(groceries.id), isNull);
      expect(find.text('Deleted 🛒 Groceries'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(app.data.list(groceries.id), isNotNull);
      expect(app.data.tasksIn(groceries.id).open, hasLength(2));
      await app.settle();
    });
  });

  testWidgets('the menu toggles sound and saves the theme mode', (
    tester,
  ) async {
    final app = Harness(tester);
    await app.pump();

    await tester.tap(find.byKey(const ValueKey('home-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sound'));
    await tester.pump();
    expect(_container(tester).read(funSettingsProvider).sound, isFalse);

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(_container(tester).read(themeModeProvider), ThemeMode.dark);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(ThemeModeNotifier.key), 'dark');
    expect(prefs.getBool('fun.sound'), isFalse);
    await app.settle();
  });

  testWidgets('calm mode shows a 🌙 chip under the title; a tap turns it off', (
    tester,
  ) async {
    final app = Harness(tester);
    await app.pump();
    final chip = find.byKey(const ValueKey('calm-chip'));
    expect(chip, findsNothing);

    await tester.tap(find.byKey(const ValueKey('home-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Calm mode'));
    await tester.pump();
    await tester.tapAt(const Offset(200, 600)); // close the menu
    await tester.pumpAndSettle();
    expect(_container(tester).read(funSettingsProvider).calm, isTrue);
    expect(chip, findsOneWidget);
    expect(find.text('🌙 Calm'), findsOneWidget);

    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(_container(tester).read(funSettingsProvider).calm, isFalse);
    expect(chip, findsNothing);
    await app.settle();
  });
}
