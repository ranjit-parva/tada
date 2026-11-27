import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tada/data/data.dart';
import 'package:tada/fun/check_circle.dart';
import 'package:tada/ui/task_list_view.dart';
import 'package:tada/ui/task_tile.dart';
import 'package:tada/ui/week_list.dart';

import 'harness.dart';

Finder _checkOf(String title) => find.byWidgetPredicate(
  (widget) => widget is TadaCheck && widget.semanticLabel == title,
);

Finder _tab(String id) => find.byKey(ValueKey('tab-$id'));

/// A day's header by its date ('2026-11-27'), or 'overdue'.
Finder _day(String day) => find.byKey(ValueKey('week-day-label-$day'));

Finder _row(String title) => find.widgetWithText(TaskTile, title);

String _title(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const ValueKey('header-title'))).data!;

double _top(WidgetTester tester, Finder finder) => tester.getTopLeft(finder).dy;

/// Thursday 26 November 2026 (the harness's day): 🏡 Home and 💼 Work, with tasks overdue,
/// today, tomorrow, on Saturday and next Wednesday, plus one a week out and one undated.
TadaRepository _weekRepository() {
  final repo = TadaRepository.inMemory(clock: FakeClock(testNow), seed: false);
  final today = LocalDate.fromDateTime(testNow);
  final home = repo.data.lists.single;
  repo.updateList(home.id, name: 'Home', emoji: '🏡', color: ListColor.violet);
  final work = repo.createList('Work', emoji: '💼', color: ListColor.blue);
  repo
    ..addTask(
      listId: home.id,
      title: 'Renew passport',
      dueDate: today.addDays(-3),
    )
    ..addTask(listId: home.id, title: 'Pay the bill', dueDate: today)
    ..addTask(
      listId: work.id,
      title: 'Review the roadmap',
      dueDate: today,
      dueTime: 14 * 60,
    )
    ..addTask(
      listId: home.id,
      title: 'Book the dentist',
      dueDate: today.addDays(1),
    )
    ..addTask(
      listId: home.id,
      title: 'Call mom',
      dueDate: today.addDays(2),
      dueTime: 17 * 60,
    )
    ..addTask(listId: work.id, title: 'Team offsite', dueDate: today.addDays(6))
    ..addTask(listId: home.id, title: 'Book flights', dueDate: today.addDays(7))
    ..addTask(listId: home.id, title: 'Someday');
  return repo;
}

Future<void> _openWeek(WidgetTester tester) async {
  await tester.tap(_tab('week'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the This week bubble sits right after Today', (tester) async {
    final app = Harness(tester, repository: _weekRepository());
    await app.pump();
    final today = tester.getCenter(_tab('today')).dx;
    final week = tester.getCenter(_tab('week')).dx;
    final firstList = tester.getCenter(_tab(app.firstList.id)).dx;
    expect(today < week && week < firstList, isTrue);
    // No name under the bubble: the header says it.
    expect(find.text('This week'), findsNothing);
  });

  testWidgets(
    'selecting This week shows the week grouped by day, with each list',
    (tester) async {
      final app = Harness(tester, repository: _weekRepository());
      await app.pump();
      await _openWeek(tester);

      expect(_title(tester), 'This week');
      final headers = [
        ('overdue', 'Overdue'),
        ('2026-11-26', 'Today'),
        ('2026-11-27', 'Tomorrow'),
        ('2026-11-28', 'Sat 28 Nov'),
      ];
      for (final (day, label) in headers) {
        expect(tester.widget<Text>(_day(day)).data, label);
      }
      // In order, each day's tasks under its header: by time, then the lists' order.
      final order = [
        _day('overdue'),
        _row('Renew passport'),
        _day('2026-11-26'),
        _row('Review the roadmap'),
        _row('Pay the bill'),
        _day('2026-11-27'),
        _row('Book the dentist'),
        _day('2026-11-28'),
      ];
      final tops = [for (final finder in order) _top(tester, finder)];
      for (var i = 1; i < tops.length; i++) {
        expect(tops[i], greaterThan(tops[i - 1]), reason: '${order[i]}');
      }
      // Each row says which list it's from (look B: the list's emoji at the right).
      expect(
        find.descendant(
          of: _row('Review the roadmap'),
          matching: find.text('💼'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: _row('Pay the bill'), matching: find.text('🏡')),
        findsOneWidget,
      );

      // The last day of the week is there; the day after and undated tasks aren't.
      await tester.scrollUntilVisible(
        _day('2026-12-02'),
        200,
        scrollable: find.descendant(
          of: find.byType(TaskListView),
          matching: find.byType(Scrollable),
        ),
      );
      expect(tester.widget<Text>(_day('2026-12-02')).data, 'Wed 2 Dec');
      expect(find.text('Team offsite'), findsOneWidget);
      expect(find.text('Book flights'), findsNothing);
      expect(find.text('Someday'), findsNothing);
    },
  );

  testWidgets('completing a task there celebrates, and its day goes with it', (
    tester,
  ) async {
    final app = Harness(tester, repository: _weekRepository());
    await app.pump();
    await _openWeek(tester);

    await tester.ensureVisible(_checkOf('Book the dentist'));
    await tester.pumpAndSettle();
    await tester.tap(_checkOf('Book the dentist'));
    await tester.pump();
    final dentist = app.data.tasks.singleWhere(
      (t) => t.title == 'Book the dentist',
    );
    expect(dentist.done, isTrue);
    expect(app.celebrations.calls, ['completed 1 1']);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Done: Book the dentist'), findsOneWidget);

    // The card and its day's header stay while the check plays...
    await tester.pump(const Duration(milliseconds: 500));
    expect(_row('Book the dentist'), findsOneWidget);
    expect(_day('2026-11-27'), findsOneWidget);
    // ...then both go; the task waits in Completed.
    await app.settle();
    expect(_row('Book the dentist'), findsNothing);
    expect(_day('2026-11-27'), findsNothing);
    expect(find.byType(WeekDayHeader), findsWidgets);
    expect(find.text('Completed (1)'), findsOneWidget);
  });

  testWidgets('finishing the whole week is a cleared moment', (tester) async {
    final repo = TadaRepository.inMemory(
      clock: FakeClock(testNow),
      seed: false,
    );
    final list = repo.data.lists.single.id;
    final today = LocalDate.fromDateTime(testNow);
    repo
      ..addTask(listId: list, title: 'Bins', dueDate: today)
      ..addTask(listId: list, title: 'Haircut', dueDate: today.addDays(3))
      ..addTask(listId: list, title: 'Next month', dueDate: today.addDays(30));
    final app = Harness(tester, repository: repo);
    await app.pump();
    await _openWeek(tester);

    await tester.tap(_checkOf('Bins'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(app.celebrations.calls.last, 'completed 1 1');
    await tester.tap(_checkOf('Haircut'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(app.celebrations.calls.last, 'cleared This week');
    // While the engine's own "All done!" plays, the empty state keeps quiet...
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 600));
    double opacity() => tester
        .widget<AnimatedOpacity>(
          find
              .ancestor(
                of: find.text('Nothing due this week'),
                matching: find.byType(AnimatedOpacity),
              )
              .first,
        )
        .opacity;
    expect(opacity(), 0);
    // ...then fades in.
    await app.settle();
    expect(opacity(), 1);
    expect(find.text('🏝️'), findsOneWidget);
    expect(find.text('Completed (2)'), findsOneWidget);
  });

  testWidgets('quick add: the first list, due today, or on the day typed', (
    tester,
  ) async {
    final app = Harness(tester, repository: _weekRepository());
    await app.pump();
    await _openWeek(tester);
    final field = find.byKey(const ValueKey('quick-add'));
    expect(
      find.descendant(
        of: field,
        matching: find.text('Add a task for this week'),
      ),
      findsOneWidget,
    );

    await tester.enterText(field, 'Call the bank');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    final bank = app.data.tasks.singleWhere((t) => t.title == 'Call the bank');
    expect(bank.listId, app.firstList.id);
    expect(bank.dueDate, const LocalDate(2026, 11, 26));
    final todayTop = _top(tester, _day('2026-11-26'));
    expect(_top(tester, _row('Call the bank')), greaterThan(todayTop));
    expect(
      _top(tester, _row('Call the bank')),
      lessThan(_top(tester, _day('2026-11-27'))),
    );

    // A day this week: under its own header (a new one for Sunday).
    await tester.enterText(field, 'Brunch with Alex sun #work');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    final brunch = app.data.tasks.singleWhere(
      (t) => t.title == 'Brunch with Alex',
    );
    expect(brunch.dueDate, const LocalDate(2026, 11, 29));
    expect(app.data.list(brunch.listId)!.name, 'Work');
    await tester.scrollUntilVisible(
      _row('Brunch with Alex'),
      200,
      scrollable: find.descendant(
        of: find.byType(TaskListView),
        matching: find.byType(Scrollable),
      ),
    );
    expect(tester.widget<Text>(_day('2026-11-29')).data, 'Sun 29 Nov');
    expect(
      _top(tester, _row('Brunch with Alex')),
      greaterThan(_top(tester, _day('2026-11-29'))),
    );

    // Beyond the week: out of sight, so the snackbar says where it went.
    await tester.enterText(field, 'Plan the trip dec 20');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    final trip = app.data.tasks.singleWhere((t) => t.title == 'Plan the trip');
    expect(trip.dueDate, const LocalDate(2026, 12, 20));
    expect(find.text('Added to 🏡 Home'), findsOneWidget);
    await app.settle();
  });

  testWidgets('nothing due: a friendly line, and no "Edit list" in the menu', (
    tester,
  ) async {
    final app = Harness(
      tester,
      repository: TadaRepository.inMemory(
        clock: FakeClock(testNow),
        seed: false,
      ),
    );
    await app.pump();
    await _openWeek(tester);
    expect(_title(tester), 'This week');
    expect(find.text('Nothing due this week'), findsOneWidget);
    expect(find.text('Enjoy the quiet.'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('home-menu')));
    await tester.pumpAndSettle();
    expect(find.text('Manage lists'), findsOneWidget);
    expect(find.text('Edit list'), findsNothing);
  });

  testWidgets('This week in the dark theme', (tester) async {
    final app = Harness(tester, repository: _weekRepository());
    await app.pump(brightness: Brightness.dark);
    await _openWeek(tester);
    expect(_title(tester), 'This week');
    expect(tester.widget<Text>(_day('overdue')).data, 'Overdue');
    expect(tester.takeException(), isNull);
  });
}
