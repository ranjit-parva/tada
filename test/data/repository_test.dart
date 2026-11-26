import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_io.dart';
import 'package:sembast/sembast_memory.dart';
import 'package:tada/data/clock.dart';
import 'package:tada/data/local_date.dart';
import 'package:tada/data/models.dart';
import 'package:tada/data/quick_add.dart';
import 'package:tada/data/repository.dart';
import 'package:tada/data/sembast_store.dart';
import 'package:tada/data/store.dart';

LocalDate d(String text) => LocalDate.parse(text);

void main() {
  late FakeClock clock;

  setUp(() => clock = FakeClock(DateTime(2026, 11, 26, 10, 30))); // a Thursday

  TadaRepository empty() => TadaRepository.inMemory(clock: clock, seed: false);

  group('first run', () {
    test('adds My Tasks with three teaching tasks and Groceries', () {
      final repo = TadaRepository.inMemory(clock: clock);
      final lists = repo.data.lists;
      expect([for (final l in lists) l.name], ['My Tasks', 'Groceries']);
      expect(lists.last.emoji, '🛒');
      expect([for (final t in repo.data.tasksIn(lists.first.id).open) t.title], [
        'Tap the circle to finish me 🎉',
        'Swipe me away to delete',
        "Add one: try 'water plants tomorrow 9am'",
      ]);
      expect(repo.data.tasksIn(lists.last.id).open, hasLength(2));
      expect(repo.data.today(clock.today()).dueToday.single.title,
          'Tap the circle to finish me 🎉');
    });

    test('seeds once: not again after a restart, even with every list emptied', () async {
      final store = MemoryStore();
      final first = await TadaRepository.open(store, clock: clock);
      for (final task in first.data.tasks.toList()) {
        first.deleteTask(task.id);
      }
      await first.whenSaved();
      final second = await TadaRepository.open(store, clock: clock);
      expect(second.data.lists, hasLength(2));
      expect(second.data.tasks, isEmpty);
    });

    test('without seeding there is still one list', () {
      final repo = empty();
      expect(repo.data.lists.single.name, 'My Tasks');
      expect(repo.data.tasks, isEmpty);
      expect(repo.canDeleteList, isFalse);
    });
  });

  group('lists', () {
    test('create goes last, with an unused colour', () {
      final repo = TadaRepository.inMemory(clock: clock);
      final work = repo.createList('  Work ', emoji: '💼');
      expect(work.name, 'Work');
      expect(repo.data.lists.last, work);
      expect(work.color, ListColor.blue); // violet and green are taken
    });

    test('rename, emoji and colour', () {
      final repo = empty();
      final id = repo.data.lists.single.id;
      repo.updateList(id, name: 'Inbox', emoji: '📥', color: ListColor.red);
      final list = repo.data.list(id)!;
      expect([list.name, list.emoji, list.color], ['Inbox', '📥', ListColor.red]);
    });

    test('reorder', () {
      final repo = empty();
      final a = repo.data.lists.single;
      repo.createList('B');
      final c = repo.createList('C');
      repo.reorderLists([c.id, a.id]);
      expect([for (final l in repo.data.lists) l.name], ['C', 'My Tasks', 'B']);
    });

    test('delete takes its tasks; restore brings both back', () {
      final repo = TadaRepository.inMemory(clock: clock);
      final groceries = repo.data.lists.last;
      final removed = repo.deleteList(groceries.id);
      expect(repo.data.lists, hasLength(1));
      expect(repo.data.tasks.where((t) => t.listId == groceries.id), isEmpty);
      expect(removed.tasks, hasLength(2));
      repo.restore(removed);
      expect(repo.data.list(groceries.id), groceries);
      expect(repo.data.tasksIn(groceries.id).open, hasLength(2));
    });

    test('the last list cannot be deleted', () {
      final repo = empty();
      expect(() => repo.deleteList(repo.data.lists.single.id), throwsStateError);
    });
  });

  group('tasks', () {
    test('add puts new tasks on top, trimmed', () {
      final repo = empty();
      final list = repo.data.lists.single.id;
      repo.addTask(listId: list, title: 'first');
      final second = repo.addTask(listId: list, title: ' second ');
      expect(second.title, 'second');
      expect(repo.data.tasksIn(list).open.first, second);
    });

    test('add from quick add, into its #list', () {
      final repo = TadaRepository.inMemory(clock: clock);
      final parser = QuickAddParser(clock: clock, lists: repo.data.lists);
      final task = repo.addQuickAdd(
        parser.parse('oat milk tomorrow 9am #groceries'),
        listId: repo.data.lists.first.id,
      );
      expect(task.listId, repo.data.lists.last.id);
      expect(task.title, 'oat milk');
      expect(task.dueDate, d('2026-11-27'));
      expect(task.dueTime, 9 * 60);
    });

    test('add to a missing list throws', () {
      expect(() => empty().addTask(listId: 'nope', title: 'x'), throwsArgumentError);
    });

    test('edit saves fields, stamps updatedAt and keeps done-ness', () {
      final repo = empty();
      final task = repo.addTask(listId: repo.data.lists.single.id, title: 'x');
      clock.advance(const Duration(minutes: 5));
      final edited = repo.updateTask(
        task.copyWith(
          title: 'Call mom',
          notes: 'Sunday',
          dueDate: d('2026-11-29'),
          dueTime: 600,
          done: true,
        ),
      );
      expect(edited.title, 'Call mom');
      expect(edited.dueTime, 600);
      expect(edited.done, isFalse);
      expect(edited.updatedAt, clock.now());
      expect(repo.data.task(task.id), edited);
      expect(repo.data.log, isEmpty);
    });

    test('move goes to the top of the other list', () {
      final repo = TadaRepository.inMemory(clock: clock);
      final [mine, groceries] = repo.data.lists;
      final task = repo.data.tasksIn(mine.id).open.last;
      repo.moveTask(task.id, groceries.id);
      expect(repo.data.tasksIn(groceries.id).open.first.id, task.id);
      expect(repo.data.tasksIn(mine.id).open, hasLength(2));
    });

    test('reorder within a list', () {
      final repo = TadaRepository.inMemory(clock: clock);
      final list = repo.data.lists.first.id;
      final ids = [for (final t in repo.data.tasksIn(list).open) t.id];
      repo.reorderTasks(list, [ids[2], ids[0], ids[1]]);
      expect([for (final t in repo.data.tasksIn(list).open) t.id], [
        ids[2],
        ids[0],
        ids[1],
      ]);
      // Naming only some keeps the rest after them.
      repo.reorderTasks(list, [ids[1]]);
      expect([for (final t in repo.data.tasksIn(list).open) t.id], [
        ids[1],
        ids[2],
        ids[0],
      ]);
    });

    test('delete and undo', () {
      final repo = TadaRepository.inMemory(clock: clock);
      final task = repo.data.tasksIn(repo.data.lists.first.id).open[1];
      final removed = repo.deleteTask(task.id);
      expect(repo.data.task(task.id), isNull);
      repo.restore(removed);
      expect(repo.data.task(task.id), task);
      expect(repo.data.tasksIn(task.listId).open[1], task); // same place
      expect(repo.deleteTask('nope').isEmpty, isTrue);
    });

    test('clear completed, and undo', () {
      final repo = TadaRepository.inMemory(clock: clock);
      final list = repo.data.lists.first.id;
      final [a, b, _] = repo.data.tasksIn(list).open;
      repo.complete(a.id);
      repo.complete(b.id);
      final removed = repo.clearCompleted(list);
      expect(removed.tasks, hasLength(2));
      expect(repo.data.tasksIn(list).completed, isEmpty);
      expect(repo.data.stats(clock.today()).totalDone, 2); // history stays
      repo.restore(removed);
      expect(repo.data.tasksIn(list).completed, hasLength(2));
    });

    test('a restored task whose list is gone lands in the first list', () {
      final repo = TadaRepository.inMemory(clock: clock);
      final groceries = repo.data.lists.last;
      final task = repo.data.tasksIn(groceries.id).open.first;
      final removedTask = repo.deleteTask(task.id);
      repo.deleteList(groceries.id);
      repo.restore(removedTask);
      expect(repo.data.task(task.id)!.listId, repo.data.lists.first.id);
    });
  });

  group('complete', () {
    test('returns what the celebration needs', () {
      final repo = TadaRepository.inMemory(clock: clock);
      final list = repo.data.lists.first;
      final task = repo.data.tasksIn(list.id).open.first;
      final result = repo.complete(task.id)!;
      expect(result.task.done, isTrue);
      expect(result.task.doneAt, clock.now());
      expect(result.list, list);
      expect(result.next, isNull);
      expect(result.listCleared, isFalse);
      expect(result.doneToday, 1);
      expect(result.streakDays, 1);
      expect(repo.data.tasksIn(list.id).completed.single.id, task.id);
    });

    test('says when the list is cleared', () {
      final repo = TadaRepository.inMemory(clock: clock);
      final groceries = repo.data.lists.last.id;
      final [a, b] = repo.data.tasksIn(groceries).open;
      expect(repo.complete(a.id)!.listCleared, isFalse);
      final result = repo.complete(b.id)!;
      expect(result.listCleared, isTrue);
      expect(result.doneToday, 2);
      expect(repo.data.openCount(groceries), 0);
    });

    test('nothing to celebrate twice, or for a missing task', () {
      final repo = TadaRepository.inMemory(clock: clock);
      final task = repo.data.tasks.first;
      expect(repo.complete(task.id), isNotNull);
      expect(repo.complete(task.id), isNull);
      expect(repo.complete('nope'), isNull);
      expect(repo.data.log, hasLength(1));
    });

    test('a repeating task comes back, and the next one is not "cleared"', () {
      final repo = empty();
      final list = repo.data.lists.single.id;
      final task = repo.addTask(
        listId: list,
        title: 'Take out bins',
        dueDate: d('2026-11-26'),
        dueTime: 19 * 60,
        repeat: Repeat.weekly,
      );
      final result = repo.complete(task.id)!;
      final next = result.next!;
      expect(next.id, isNot(task.id));
      expect(next.title, 'Take out bins');
      expect(next.dueDate, d('2026-12-03'));
      expect(next.dueTime, 19 * 60);
      expect(next.repeat, Repeat.weekly);
      expect(next.done, isFalse);
      expect(next.order, task.order);
      expect(result.listCleared, isFalse);
      expect(repo.data.log.single.nextTaskId, next.id);
    });

    test('a repeating task with no due date starts from today', () {
      final repo = empty();
      final task = repo.addTask(
        listId: repo.data.lists.single.id,
        title: 'Stretch',
        repeat: Repeat.daily,
      );
      expect(repo.complete(task.id)!.next!.dueDate, d('2026-11-27'));
    });

    test('monthly on the 31st keeps the 31st across completions', () {
      clock.time = DateTime(2027, 1, 31, 9);
      final repo = empty();
      final first = repo.addTask(
        listId: repo.data.lists.single.id,
        title: 'Pay card',
        dueDate: d('2027-01-31'),
        repeat: Repeat.monthly,
      );
      final feb = repo.complete(first.id)!.next!;
      expect(feb.dueDate, d('2027-02-28'));
      clock.time = DateTime(2027, 2, 28, 9);
      expect(repo.complete(feb.id)!.next!.dueDate, d('2027-03-31'));
    });

    test('editing a repeating task\'s date re-anchors it', () {
      final repo = empty();
      final task = repo.addTask(
        listId: repo.data.lists.single.id,
        title: 'Rent',
        dueDate: d('2026-11-30'),
        repeat: Repeat.monthly,
      );
      final edited = repo.updateTask(task.copyWith(dueDate: d('2026-12-01')));
      expect(edited.repeatAnchor, d('2026-12-01'));
      expect(repo.complete(edited.id)!.next!.dueDate, d('2027-01-01'));
    });

    test('streaks and done-today across days', () {
      final repo = empty();
      final list = repo.data.lists.single.id;
      String add() => repo.addTask(listId: list, title: 't').id;
      repo.complete(add());
      clock.advance(const Duration(days: 1));
      repo.complete(add());
      final result = repo.complete(add())!;
      expect(result.doneToday, 2);
      expect(result.streakDays, 2);
      clock.advance(const Duration(days: 2));
      final later = repo.complete(add())!;
      expect(later.streakDays, 1);
      expect(later.stats.bestStreak, 2);
      expect(later.stats.totalDone, 4);
    });
  });

  group('uncomplete', () {
    test('undoes a completion exactly', () {
      final repo = TadaRepository.inMemory(clock: clock);
      final task = repo.data.tasks.first;
      final before = repo.data.stats(clock.today());
      repo.complete(task.id);
      final reopened = repo.uncomplete(task.id)!;
      expect(reopened.copyWith(updatedAt: task.updatedAt), task);
      expect(repo.data.log, isEmpty);
      expect(repo.data.stats(clock.today()), before);
      expect(repo.uncomplete(task.id), isNull);
    });

    test('removes the next occurrence the completion created', () {
      final repo = empty();
      final task = repo.addTask(
        listId: repo.data.lists.single.id,
        title: 'Water plants',
        dueDate: d('2026-11-26'),
        repeat: Repeat.daily,
      );
      final next = repo.complete(task.id)!.next!;
      repo.uncomplete(task.id);
      expect(repo.data.task(next.id), isNull);
      expect(repo.data.tasksIn(task.listId).open.single.id, task.id);
      expect(repo.data.log, isEmpty);
    });

    test('keeps a next occurrence that was finished meanwhile', () {
      final repo = empty();
      final task = repo.addTask(
        listId: repo.data.lists.single.id,
        title: 'Water plants',
        dueDate: d('2026-11-26'),
        repeat: Repeat.daily,
      );
      final next = repo.complete(task.id)!.next!;
      clock.advance(const Duration(days: 1));
      repo.complete(next.id);
      repo.uncomplete(task.id);
      expect(repo.data.task(next.id)!.done, isTrue);
      expect(repo.data.log, hasLength(1));
    });

    test('deleting a finished task keeps its history', () {
      final repo = TadaRepository.inMemory(clock: clock);
      final task = repo.data.tasks.first;
      repo.complete(task.id);
      repo.deleteTask(task.id);
      expect(repo.data.stats(clock.today()).doneToday, 1);
    });
  });

  group('views', () {
    test('Today: overdue first, then timed, then untimed, across lists', () {
      final repo = TadaRepository.inMemory(clock: clock, seed: false);
      final a = repo.data.lists.single.id;
      final b = repo.createList('B').id;
      repo.addTask(listId: b, title: 'later today', dueDate: d('2026-11-26'), dueTime: 900);
      repo.addTask(listId: a, title: 'any time today', dueDate: d('2026-11-26'));
      repo.addTask(listId: a, title: 'early today', dueDate: d('2026-11-26'), dueTime: 480);
      repo.addTask(listId: b, title: 'last week', dueDate: d('2026-11-19'));
      repo.addTask(listId: a, title: 'yesterday', dueDate: d('2026-11-25'), dueTime: 600);
      repo.addTask(listId: a, title: 'tomorrow', dueDate: d('2026-11-27'));
      repo.addTask(listId: a, title: 'no date');
      final done = repo.addTask(listId: a, title: 'done', dueDate: d('2026-11-26'));
      repo.complete(done.id);

      final today = repo.data.today(clock.today());
      expect([for (final t in today.overdue) t.title], ['last week', 'yesterday']);
      expect([for (final t in today.dueToday) t.title], [
        'early today',
        'later today',
        'any time today',
      ]);
      expect(today.count, 5);
    });

    test('open counts per list', () {
      final repo = TadaRepository.inMemory(clock: clock);
      final [mine, groceries] = repo.data.summaries;
      expect([mine.openCount, groceries.openCount], [3, 2]);
      repo.complete(repo.data.tasksIn(groceries.list.id).open.first.id);
      final after = repo.data.summaries.last;
      expect([after.openCount, after.doneCount], [1, 1]);
    });

    test('completed tasks are newest first', () {
      final repo = TadaRepository.inMemory(clock: clock);
      final list = repo.data.lists.first.id;
      final [a, b, _] = repo.data.tasksIn(list).open;
      repo.complete(a.id);
      clock.advance(const Duration(minutes: 1));
      repo.complete(b.id);
      expect([for (final t in repo.data.tasksIn(list).completed) t.id], [b.id, a.id]);
    });
  });

  group('saving', () {
    test('a restart sees every change', () async {
      final store = MemoryStore();
      final repo = await TadaRepository.open(store, clock: clock);
      final list = repo.createList('Work', emoji: '💼');
      final task = repo.addTask(
        listId: list.id,
        title: 'Ship it',
        dueDate: d('2026-11-28'),
        dueTime: 600,
        repeat: Repeat.weekly,
      );
      repo.complete(task.id);
      repo.deleteTask(repo.data.tasksIn(repo.data.lists.first.id).open.last.id);
      await repo.whenSaved();

      final reopened = await TadaRepository.open(store, clock: clock);
      expect(reopened.data.lists, repo.data.lists);
      expect(reopened.data.tasks.toSet(), repo.data.tasks.toSet());
      expect(reopened.data.log, repo.data.log);
    });

    test('works on sembast, and a reopened database has the same data', () async {
      final factory = newDatabaseFactoryMemory();
      final db = await factory.openDatabase('tada.db');
      final repo = await TadaRepository.open(SembastStore(db), clock: clock);
      final task = repo.data.tasks.first;
      repo.complete(task.id);
      final added = repo.addTask(listId: repo.data.lists.last.id, title: 'Tea 🍵');
      await repo.close();

      final db2 = await factory.openDatabase('tada.db');
      final again = await TadaRepository.open(SembastStore(db2), clock: clock);
      expect(again.savesToDevice, isTrue);
      expect(again.data.lists, hasLength(2));
      expect(again.data.task(task.id)!.done, isTrue);
      expect(again.data.task(added.id)!.title, 'Tea 🍵');
      expect(again.data.stats(clock.today()).totalDone, 1);
      await again.close();
    });

    test('a sembast file (as on Android) keeps everything across a reopen', () async {
      // Under .dart_tool (gitignored) rather than the system temp folder.
      final folder = Directory('.dart_tool/test_db')..createSync(recursive: true);
      final dir = folder.createTempSync('tada');
      addTearDown(() => dir.deleteSync(recursive: true));
      final path = '${dir.path}/tada.db';

      final repo = await TadaRepository.open(
        SembastStore(await databaseFactoryIo.openDatabase(path)),
        clock: clock,
      );
      final task = repo.addTask(
        listId: repo.data.lists.first.id,
        title: 'Bins 🗑️',
        dueDate: d('2026-11-26'),
        repeat: Repeat.weekly,
      );
      final next = repo.complete(task.id)!.next!;
      await repo.close();

      final again = await TadaRepository.open(
        SembastStore(await databaseFactoryIo.openDatabase(path)),
        clock: clock,
      );
      expect(again.data.tasks.toSet(), repo.data.tasks.toSet());
      expect(again.data.task(next.id)!.dueDate, d('2026-12-03'));
      expect(again.data.log, repo.data.log);
      await again.close();
    });

    test('skips unreadable records instead of failing to open', () async {
      final factory = newDatabaseFactoryMemory();
      final db = await factory.openDatabase('tada.db');
      await stringMapStoreFactory.store('tasks').record('bad').put(db, {'title': 'no ids'});
      final repo = await TadaRepository.open(SembastStore(db), clock: clock);
      expect(repo.data.lists, hasLength(2)); // still seeded
      expect(repo.data.task('bad'), isNull);
    });

    test('moves orphaned tasks into the first list on open', () async {
      final store = MemoryStore();
      final repo = await TadaRepository.open(store, clock: clock, seed: false);
      await store.apply(
        StoreChange(
          putTasks: [
            Task(
              id: 'orphan',
              listId: 'gone',
              title: 'lost',
              createdAt: clock.now(),
              updatedAt: clock.now(),
            ),
          ],
        ),
      );
      final reopened = await TadaRepository.open(store, clock: clock);
      expect(reopened.data.task('orphan')!.listId, repo.data.lists.single.id);
    });

    test('a failed save is reported, and later saves still run', () async {
      final store = _FlakyStore();
      final repo = await TadaRepository.open(store, clock: clock);
      final errors = <Object>[];
      repo.onSaveError = (error, _) => errors.add(error);
      store.failNext = true;
      repo.createList('A');
      repo.createList('B');
      await repo.whenSaved();
      expect(errors, hasLength(1));
      expect(store.writes, 2); // the seed and list B
    });

    test('changes are announced synchronously', () {
      final repo = empty();
      final seen = <int>[];
      repo.changes.listen((data) => seen.add(data.tasks.length));
      repo.addTask(listId: repo.data.lists.single.id, title: 'x');
      expect(seen, [1]);
    });
  });
}

class _FlakyStore extends MemoryStore {
  bool failNext = false;

  @override
  Future<void> apply(StoreChange change) async {
    if (failNext) {
      failNext = false;
      throw StateError('disk full');
    }
    await super.apply(change);
  }
}
