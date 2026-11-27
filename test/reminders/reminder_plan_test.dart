import 'package:flutter_test/flutter_test.dart';
import 'package:tada/data/clock.dart';
import 'package:tada/data/local_date.dart';
import 'package:tada/data/models.dart';
import 'package:tada/data/repository.dart';
import 'package:tada/reminders/reminder_plan.dart';

void main() {
  late FakeClock clock;
  late TadaRepository repo;
  late TaskList groceries;

  const today = LocalDate(2026, 11, 26); // a Thursday
  const tomorrow = LocalDate(2026, 11, 27);

  setUp(() {
    clock = FakeClock(DateTime(2026, 11, 26, 10, 30));
    repo = TadaRepository.inMemory(clock: clock, seed: false);
    groceries = repo.createList('Groceries', emoji: '🛒');
  });

  List<Reminder> plan({int limit = maxReminders}) =>
      planReminders(repo.data, now: clock.now(), limit: limit);

  test('an open task with a time ahead gets one reminder at that time', () {
    final task = repo.addTask(
      listId: groceries.id,
      title: 'Buy milk',
      dueDate: today,
      dueTime: 17 * 60 + 30,
    );
    expect(plan(), [
      Reminder(
        id: reminderIdFor(task.id),
        taskId: task.id,
        at: DateTime(2026, 11, 26, 17, 30),
        title: '⏰ Buy milk',
        body: '🛒 Groceries',
      ),
    ]);
  });

  test('a list without an emoji is just its name', () {
    final list = repo.data.lists.first; // "My Tasks", no emoji
    repo.addTask(
      listId: list.id,
      title: 'Call mom',
      dueDate: tomorrow,
      dueTime: 9 * 60,
    );
    expect(plan().single.body, 'My Tasks');
  });

  test(
    'no reminder without a time, without a date, once done, or in the past',
    () {
      final list = groceries.id;
      repo.addTask(listId: list, title: 'Date only', dueDate: tomorrow);
      repo.addTask(listId: list, title: 'Nothing');
      repo.addTask(
        listId: list,
        title: 'Earlier today',
        dueDate: today,
        dueTime: 9 * 60,
      );
      repo.addTask(
        listId: list,
        title: 'Right now',
        dueDate: today,
        dueTime: 10 * 60 + 30,
      );
      repo.addTask(
        listId: list,
        title: 'Yesterday',
        dueDate: today.addDays(-1),
        dueTime: 20 * 60,
      );
      final done = repo.addTask(
        listId: list,
        title: 'Done',
        dueDate: tomorrow,
        dueTime: 8 * 60,
      );
      repo.complete(done.id);
      expect(plan(), isEmpty);
    },
  );

  test('soonest first, and at most the limit, keeping the soonest', () {
    final list = groceries.id;
    repo.addTask(
      listId: list,
      title: 'Late',
      dueDate: tomorrow,
      dueTime: 20 * 60,
    );
    repo.addTask(listId: list, title: 'Soon', dueDate: today, dueTime: 11 * 60);
    repo.addTask(
      listId: list,
      title: 'Next week',
      dueDate: today.addDays(7),
      dueTime: 9 * 60,
    );
    expect(
      [for (final r in plan()) r.title],
      ['⏰ Soon', '⏰ Late', '⏰ Next week'],
    );
    expect([for (final r in plan(limit: 2)) r.title], ['⏰ Soon', '⏰ Late']);
  });

  test('a repeating task reminds for the occurrence that is open', () {
    final task = repo.addTask(
      listId: groceries.id,
      title: 'Vitamins',
      dueDate: today,
      dueTime: 9 * 60,
      repeat: Repeat.daily,
    );
    expect(plan(), isEmpty); // 9:00 has gone by
    final next = repo.complete(task.id)!.next!;
    expect(plan().single.taskId, next.id);
    expect(plan().single.at, DateTime(2026, 11, 27, 9));
  });

  test('ids come from the task id, so they stay the same from one plan to the next', () {
    final task = repo.addTask(
      listId: groceries.id,
      title: 'A',
      dueDate: tomorrow,
      dueTime: 60,
    );
    final first = plan().single.id;
    repo.addTask(
      listId: groceries.id,
      title: 'B',
      dueDate: today,
      dueTime: 23 * 60,
    );
    expect(plan().firstWhere((r) => r.taskId == task.id).id, first);
    expect(plan().map((r) => r.id).toSet(), hasLength(2));
  });

  test('clashing ids: the newer task takes the next free number', () {
    final a = repo.addTask(
      listId: groceries.id,
      title: 'A',
      dueDate: tomorrow,
      dueTime: 60,
    );
    final b = repo.addTask(
      listId: groceries.id,
      title: 'B',
      dueDate: today,
      dueTime: 23 * 60,
    );
    final reminders = planReminders(
      repo.data,
      now: clock.now(),
      idFor: (_) => 7,
    );
    final ids = {for (final r in reminders) r.taskId: r.id};
    expect(ids, {a.id: 7, b.id: 8});
  });

  test('reminderIdFor is a stable positive 31-bit number', () {
    expect(reminderIdFor('mif3k2a9x1b2'), reminderIdFor('mif3k2a9x1b2'));
    expect(reminderIdFor(''), 0x811c9dc5 & 0x7fffffff);
    // FNV-1a 32 of "a" is 0xe40c292c.
    expect(reminderIdFor('a'), 0xe40c292c & 0x7fffffff);
    for (final id in ['x', 'mif3k2a9x1b2', 'zzzzzzzzzzzzzzzz']) {
      final n = reminderIdFor(id);
      expect(n, inInclusiveRange(0, 0x7fffffff));
    }
  });
}
