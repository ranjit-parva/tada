import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tada/data/clock.dart';
import 'package:tada/data/local_date.dart';
import 'package:tada/data/repository.dart';
import 'package:tada/state/providers.dart';

void main() {
  late FakeClock clock;
  late TadaRepository repo;
  late ProviderContainer container;

  setUp(() {
    clock = FakeClock(DateTime(2026, 11, 26, 10, 30));
    repo = TadaRepository.inMemory(clock: clock);
    container = ProviderContainer.test(
      overrides: [
        clockProvider.overrideWithValue(clock),
        repositoryProvider.overrideWithValue(repo),
      ],
    );
  });

  test('lists come with their open counts', () {
    final lists = container.read(listsProvider);
    expect([for (final s in lists) (s.list.name, s.openCount)], [
      ('My Tasks', 3),
      ('Groceries', 2),
    ]);
  });

  test('completing a task updates the list, counts, Today and stats at once', () {
    final listId = container.read(listsProvider).first.list.id;
    container.listen(listTasksProvider(listId), (_, _) {});
    final task = container.read(todayProvider).dueToday.single;

    final result = container.read(repositoryProvider).complete(task.id)!;

    expect(result.doneToday, 1);
    expect(container.read(todayProvider).isEmpty, isTrue);
    expect(container.read(statsProvider).doneToday, 1);
    expect(container.read(statsProvider).streakDays, 1);
    expect(container.read(listsProvider).first.openCount, 2);
    expect(container.read(listTasksProvider(listId)).completed.single.id, task.id);
    expect(container.read(taskProvider(task.id))!.done, isTrue);
  });

  test('listeners hear about changes (on the next tick, as widgets would)', () async {
    final counts = <int>[];
    container.listen(
      listsProvider,
      (_, next) => counts.add(next.first.openCount),
    );
    final repo = container.read(repositoryProvider);
    repo.addTask(listId: repo.data.lists.first.id, title: 'new');
    await container.pump();
    expect(counts, [4]);
  });

  test('a deleted list reads as null', () {
    final groceries = container.read(listsProvider).last.list;
    container.listen(listProvider(groceries.id), (_, _) {});
    container.read(repositoryProvider).deleteList(groceries.id);
    expect(container.read(listProvider(groceries.id)), isNull);
    expect(container.read(listTasksProvider(groceries.id)).isEmpty, isTrue);
  });

  test('the parser knows the lists, including new ones', () {
    container.read(repositoryProvider).createList('Work');
    final parsed = container.read(quickAddParserProvider).parse('slides fri #work');
    expect(parsed.list!.name, 'Work');
    expect(parsed.dueDate, const LocalDate(2026, 11, 27));
  });

  test('the default repository is in memory, seeded, on the clock provider', () {
    final plain = ProviderContainer.test(
      overrides: [clockProvider.overrideWithValue(clock)],
    );
    final repository = plain.read(repositoryProvider);
    expect(repository.savesToDevice, isFalse);
    expect(repository.clock, clock);
    expect(plain.read(listsProvider), hasLength(2));
  });

  testWidgets('today rolls over at midnight', (tester) async {
    clock.time = DateTime(2026, 11, 26, 23, 59, 30);
    final container = ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(clock),
        repositoryProvider.overrideWithValue(repo),
      ],
    );
    final dates = <LocalDate>[];
    container.listen(todayDateProvider, (_, next) => dates.add(next));
    expect(container.read(todayDateProvider), const LocalDate(2026, 11, 26));
    expect(container.read(todayProvider).dueToday, hasLength(1));

    clock.time = DateTime(2026, 11, 27, 0, 0, 1);
    await tester.pump(const Duration(seconds: 31));

    expect(dates, [const LocalDate(2026, 11, 27)]);
    // Yesterday's starter task is now overdue.
    expect(container.read(todayProvider).overdue, hasLength(1));
    // Dispose inside the test: the next check's timer must not outlive it.
    container.dispose();
  });
}
