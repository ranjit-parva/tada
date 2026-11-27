import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tada/data/data.dart';
import 'package:tada/state/providers.dart';

LocalDate d(String text) => LocalDate.parse(text);

/// Each group as one line: "2026-11-27: a, b", or "overdue: ...".
List<String> groups(WeekView week) => [
  for (final day in week.days)
    '${day.date ?? 'overdue'}: ${[for (final t in day.tasks) t.title].join(', ')}',
];

void main() {
  late FakeClock clock;

  setUp(() => clock = FakeClock(DateTime(2026, 11, 26, 10, 30))); // a Thursday

  TadaRepository empty() => TadaRepository.inMemory(clock: clock, seed: false);

  test(
    'groups overdue, today, tomorrow and the rest of the week, across lists',
    () {
      final repo = empty();
      final a = repo.data.lists.single.id;
      final b = repo.createList('B').id;
      repo
        ..addTask(
          listId: b,
          title: 'later today',
          dueDate: d('2026-11-26'),
          dueTime: 900,
        )
        ..addTask(listId: a, title: 'any time today', dueDate: d('2026-11-26'))
        ..addTask(
          listId: a,
          title: 'early today',
          dueDate: d('2026-11-26'),
          dueTime: 480,
        )
        ..addTask(listId: b, title: 'last week', dueDate: d('2026-11-19'))
        ..addTask(
          listId: a,
          title: 'yesterday',
          dueDate: d('2026-11-25'),
          dueTime: 600,
        )
        ..addTask(listId: a, title: 'tomorrow', dueDate: d('2026-11-27'))
        ..addTask(listId: b, title: 'saturday', dueDate: d('2026-11-28'))
        ..addTask(listId: a, title: 'wednesday', dueDate: d('2026-12-02'))
        ..addTask(listId: a, title: 'next thursday', dueDate: d('2026-12-03'))
        ..addTask(listId: a, title: 'no date');
      final done = repo.addTask(
        listId: b,
        title: 'done',
        dueDate: d('2026-11-27'),
      );
      repo.complete(done.id);

      final week = repo.data.week(clock.today());
      expect(groups(week), [
        'overdue: last week, yesterday',
        '2026-11-26: early today, later today, any time today',
        '2026-11-27: tomorrow',
        '2026-11-28: saturday',
        '2026-12-02: wednesday',
      ]);
      expect(week.days.first.isOverdue, isTrue);
      expect(week.count, 8);
      expect([for (final t in week.all) t.title].take(3), [
        'last week',
        'yesterday',
        'early today',
      ]);
      expect(week.isEmpty, isFalse);
    },
  );

  test('the week ends six days after today, across months and years', () {
    clock.time = DateTime(2026, 12, 28, 9); // a Monday
    final repo = empty();
    final list = repo.data.lists.single.id;
    repo
      ..addTask(
        listId: list,
        title: 'new year\'s eve',
        dueDate: d('2026-12-31'),
      )
      ..addTask(listId: list, title: 'sunday', dueDate: d('2027-01-03'))
      ..addTask(listId: list, title: 'next monday', dueDate: d('2027-01-04'));

    final week = repo.data.week(clock.today());
    expect(week.today, d('2026-12-28'));
    expect(week.end, d('2027-01-03'));
    expect(groups(week), ['2026-12-31: new year\'s eve', '2027-01-03: sunday']);
    expect(week.covers(d('2027-01-03')), isTrue);
    expect(week.covers(d('2027-01-04')), isFalse);
    expect(week.covers(d('2020-01-01')), isTrue); // overdue belongs too
  });

  test(
    'a day sorts by time, then by the lists\' order, then the user\'s order',
    () {
      final repo = empty();
      final a = repo.data.lists.single.id;
      final b = repo.createList('B').id;
      final saturday = d('2026-11-28');
      repo
        ..addTask(listId: a, title: 'a1', dueDate: saturday)
        ..addTask(listId: a, title: 'a2 (on top)', dueDate: saturday)
        ..addTask(listId: b, title: 'b1', dueDate: saturday)
        ..addTask(
          listId: a,
          title: 'a at 18:00',
          dueDate: saturday,
          dueTime: 18 * 60,
        )
        ..addTask(
          listId: b,
          title: 'b at 9:00',
          dueDate: saturday,
          dueTime: 9 * 60,
        );

      expect(groups(repo.data.week(clock.today())), [
        '2026-11-28: b at 9:00, a at 18:00, a2 (on top), a1, b1',
      ]);

      repo.reorderLists([b, a]);
      expect(groups(repo.data.week(clock.today())), [
        '2026-11-28: b at 9:00, a at 18:00, b1, a2 (on top), a1',
      ]);
    },
  );

  group('repeating tasks', () {
    test(
      'show once, on their due day; the next one appears when this one is done',
      () {
        final repo = empty();
        final list = repo.data.lists.single.id;
        final walk = repo.addTask(
          listId: list,
          title: 'Walk',
          dueDate: d('2026-11-26'),
          repeat: Repeat.daily,
        );
        expect(groups(repo.data.week(clock.today())), ['2026-11-26: Walk']);

        final next = repo.complete(walk.id)!.next!;
        final week = repo.data.week(clock.today());
        expect(groups(week), ['2026-11-27: Walk']);
        expect(week.all.single.id, next.id);
      },
    );

    test('a weekly one finished today comes back after the week', () {
      final repo = empty();
      final bins = repo.addTask(
        listId: repo.data.lists.single.id,
        title: 'Bins',
        dueDate: d('2026-11-26'),
        repeat: Repeat.weekly,
      );
      final next = repo.complete(bins.id)!.next!;
      expect(next.dueDate, d('2026-12-03'));
      final week = repo.data.week(clock.today());
      expect(week.isEmpty, isTrue);
      expect(week.covers(next.dueDate!), isFalse);
    });

    test('an overdue one rolls forward into the week when it is done', () {
      final repo = empty();
      final plants = repo.addTask(
        listId: repo.data.lists.single.id,
        title: 'Water plants',
        dueDate: d('2026-11-20'),
        repeat: Repeat.daily,
      );
      expect(groups(repo.data.week(clock.today())), ['overdue: Water plants']);
      repo.complete(plants.id);
      expect(groups(repo.data.week(clock.today())), [
        '2026-11-27: Water plants',
      ]);
    });
  });

  test('group keeps done tasks, for a just-finished task still on screen', () {
    final repo = empty();
    final list = repo.data.lists.single.id;
    final task = repo.addTask(
      listId: list,
      title: 'Done now',
      dueDate: d('2026-11-29'),
    );
    repo.complete(task.id);
    final data = repo.data;

    expect(data.week(clock.today()).isEmpty, isTrue);
    final shown = WeekView.group(
      data.tasks,
      clock.today(),
      compare: data.compareByDue,
    );
    expect(groups(shown), ['2026-11-29: Done now']);
  });

  test('nothing due: an empty week; equal views compare equal', () {
    final repo = empty();
    repo.addTask(listId: repo.data.lists.single.id, title: 'Some day');
    final week = repo.data.week(clock.today());
    expect(week.isEmpty, isTrue);
    expect(week.count, 0);
    expect(week.all, isEmpty);
    expect(repo.data.week(clock.today()), week);
    expect(repo.data.week(clock.today()).hashCode, week.hashCode);
    expect(repo.data.week(clock.today().addDays(1)), isNot(week));
  });

  testWidgets('weekProvider follows changes and moves on at midnight', (
    tester,
  ) async {
    clock.time = DateTime(2026, 11, 26, 23, 59, 30);
    final repo = TadaRepository.inMemory(clock: clock); // the starter lists
    final container = ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(clock),
        repositoryProvider.overrideWithValue(repo),
      ],
    );
    final weeks = <WeekView>[];
    container.listen(weekProvider, (_, next) => weeks.add(next));
    final starter = container.read(weekProvider);
    expect(starter.today, d('2026-11-26'));
    expect(groups(starter).single, startsWith('2026-11-26: '));

    repo.addTask(
      listId: repo.data.lists.first.id,
      title: 'Dentist',
      dueDate: d('2026-12-02'),
    );
    expect(groups(container.read(weekProvider)).last, '2026-12-02: Dentist');

    clock.time = DateTime(2026, 11, 27, 0, 0, 1);
    await tester.pump(const Duration(seconds: 31));

    final week = container.read(weekProvider);
    expect(week.today, d('2026-11-27'));
    expect(week.end, d('2026-12-03'));
    // Yesterday's starter task is overdue now.
    expect(week.days.first.isOverdue, isTrue);
    expect(weeks.last, week);
    // Dispose inside the test: the next check's timer must not outlive it.
    container.dispose();
  });
}
