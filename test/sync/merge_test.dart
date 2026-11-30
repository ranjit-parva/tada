import 'package:flutter_test/flutter_test.dart';
import 'package:tada/data/clock.dart';
import 'package:tada/data/local_date.dart';
import 'package:tada/data/models.dart';
import 'package:tada/data/repository.dart';
import 'package:tada/data/stats.dart';
import 'package:tada/data/store.dart';
import 'package:tada/sync/merge.dart';

/// A device's data after its first run on [day] (the starter lists, its own ids), then
/// whatever [use] does with it.
StoreSnapshot deviceData(DateTime day, [void Function(TadaRepository repo)? use]) {
  final repo = TadaRepository.inMemory(clock: FakeClock(day));
  use?.call(repo);
  return snapshotOf(repo);
}

StoreSnapshot snapshotOf(TadaRepository repo) => StoreSnapshot(
  lists: repo.data.lists,
  tasks: repo.data.tasks.toList(),
  log: repo.data.log,
);

/// [snapshot] with [change] applied, as the account would hold it.
StoreSnapshot applied(StoreSnapshot snapshot, StoreChange change) {
  final lists = {for (final l in snapshot.lists) l.id: l};
  final tasks = {for (final t in snapshot.tasks) t.id: t};
  final log = {for (final e in snapshot.log) e.id: e};
  for (final l in change.putLists) {
    lists[l.id] = l;
  }
  for (final t in change.putTasks) {
    tasks[t.id] = t;
  }
  for (final e in change.putLog) {
    log[e.id] = e;
  }
  change.deleteLists.forEach(lists.remove);
  change.deleteTasks.forEach(tasks.remove);
  change.deleteLog.forEach(log.remove);
  return StoreSnapshot(
    lists: lists.values.toList(),
    tasks: tasks.values.toList(),
    log: log.values.toList(),
  );
}

List<String> titles(StoreSnapshot data, [String? listName]) {
  final ids = {
    for (final l in data.lists)
      if (listName == null || l.name == listName) l.id,
  };
  return [
    for (final t in data.tasks)
      if (ids.contains(t.listId)) t.title,
  ]..sort();
}

List<String> listNames(StoreSnapshot data) =>
    [for (final l in [...data.lists]..sort((a, b) => a.order.compareTo(b.order))) l.name];

const empty = StoreSnapshot();

void main() {
  final phoneDay = DateTime(2026, 11, 20, 8);
  final macDay = DateTime(2026, 11, 28, 19);

  group('the first device', () {
    test('brings everything into an empty account, starter lists too', () {
      final phone = deviceData(phoneDay, (repo) {
        repo.addTask(listId: repo.data.lists.first.id, title: 'Call mom');
      });
      final plan = planMerge(device: phone, account: empty);
      expect(plan.upload.putLists, hasLength(2));
      expect(plan.upload.putTasks, hasLength(6));
      expect(plan.upload.deleteTasks, isEmpty);
      expect(listNames(plan.result), ['My Tasks', 'Groceries']);
      expect(titles(plan.result), contains('Call mom'));
      expect(plan.baseline, hasLength(8));
    });
  });

  group('the second device', () {
    late StoreSnapshot account;

    setUp(() {
      final phone = deviceData(phoneDay, (repo) {
        final groceries = repo.data.lists.last.id;
        repo.addTask(listId: groceries, title: 'Oat milk');
        repo.addTask(listId: repo.data.lists.first.id, title: 'Call mom');
      });
      account = planMerge(device: phone, account: empty).result;
    });

    test('keeps one of each starter list and task, and both devices own tasks', () {
      final mac = deviceData(macDay, (repo) {
        final groceries = repo.data.lists.last.id;
        repo.addTask(listId: groceries, title: 'Bread');
        repo.createList('Work', emoji: '💼');
      });
      final plan = planMerge(device: mac, account: account);
      final result = applied(account, plan.upload);

      expect(listNames(result), ['My Tasks', 'Groceries', 'Work']);
      expect(titles(result, 'Groceries'), ['Avocados 🥑', 'Bread', 'Coffee ☕', 'Oat milk']);
      expect(titles(result, 'My Tasks'), [
        "Add one: try 'water plants tomorrow 9am'",
        'Call mom',
        'Swipe me away to delete',
        'Tap the circle to finish me 🎉',
      ]);
      // Only the new list and the Mac's own task went up.
      expect([for (final l in plan.upload.putLists) l.name], ['Work']);
      expect([for (final t in plan.upload.putTasks) t.title], ['Bread']);
      expect(plan.result.tasks, hasLength(result.tasks.length));
    });

    test("doesn't bring back starter tasks the account deleted", () {
      // The phone deletes the starter tasks and the whole of Groceries.
      final tasks = account.tasks
          .where((t) => t.title == 'Call mom')
          .toList();
      final myTasks = account.lists.firstWhere((l) => l.name == 'My Tasks');
      final pruned = StoreSnapshot(lists: [myTasks], tasks: tasks, log: account.log);

      final mac = deviceData(macDay); // untouched starter lists
      final plan = planMerge(device: mac, account: pruned);
      expect(plan.upload.isEmpty, isTrue);
      expect(listNames(plan.result), ['My Tasks']);
      expect(titles(plan.result), ['Call mom']);
      // They count as settled: a later merge of the same data doesn't add them either.
      expect(plan.baseline, containsAll([for (final t in mac.tasks) t.id]));
    });

    test('a starter list the device added to comes along, without its untouched items', () {
      final myTasks = account.lists.firstWhere((l) => l.name == 'My Tasks');
      final pruned = StoreSnapshot(
        lists: [myTasks],
        tasks: [for (final t in account.tasks) if (t.listId == myTasks.id) t],
      );
      final mac = deviceData(macDay, (repo) {
        repo.addTask(listId: repo.data.lists.last.id, title: 'Bread');
      });
      final plan = planMerge(device: mac, account: pruned);
      final result = applied(pruned, plan.upload);
      expect(listNames(result), ['My Tasks', 'Groceries']);
      expect(titles(result, 'Groceries'), ['Bread']);
    });

    test('a starter task ticked on the device wins over the untouched twin', () {
      late String tickedId;
      final mac = deviceData(macDay, (repo) {
        final task = repo.data.tasks.firstWhere(
          (t) => t.title == 'Tap the circle to finish me 🎉',
        );
        tickedId = task.id;
        repo.complete(task.id);
      });
      final plan = planMerge(device: mac, account: account);
      final result = applied(account, plan.upload);
      final twins = result.tasks.where((t) => t.title == 'Tap the circle to finish me 🎉');
      expect(twins, hasLength(1));
      expect(twins.single.done, isTrue);
      expect(twins.single.id, isNot(tickedId)); // the account's id stays
      // The completion counts, and points at the task that's there.
      expect(result.log.single.taskId, twins.single.id);
      expect(Stats.fromLog(result.log, LocalDate.fromDateTime(macDay)).doneToday, 1);
    });
  });

  group('the same records', () {
    test('the task changed last wins', () {
      final repo = TadaRepository.inMemory(clock: FakeClock(phoneDay));
      final task = repo.addTask(listId: repo.data.lists.first.id, title: 'Draft');
      final account = snapshotOf(repo);
      final older = task.copyWith(title: 'Older edit', updatedAt: phoneDay.subtract(const Duration(days: 1)));
      final newer = task.copyWith(title: 'Newer edit', updatedAt: phoneDay.add(const Duration(hours: 1)));

      StoreSnapshot device(Task t) => StoreSnapshot(
        lists: account.lists,
        tasks: [for (final x in account.tasks) x.id == t.id ? t : x],
      );
      expect(planMerge(device: device(older), account: account).upload.isEmpty, isTrue);
      final plan = planMerge(device: device(newer), account: account);
      expect([for (final t in plan.upload.putTasks) t.title], ['Newer edit']);
    });

    test('both devices completions count', () {
      final phone = deviceData(phoneDay, (repo) {
        repo.complete(repo.data.tasks.firstWhere((t) => t.title == 'Coffee ☕').id);
      });
      final account = planMerge(device: phone, account: empty).result;
      final mac = deviceData(macDay, (repo) {
        final list = repo.data.lists.first.id;
        repo.complete(repo.addTask(listId: list, title: 'Mac thing').id);
      });
      final result = applied(account, planMerge(device: mac, account: account).upload);
      expect(result.log, hasLength(2));
      expect(Stats.fromLog(result.log, LocalDate.fromDateTime(macDay)).totalDone, 2);
    });
  });

  group('with a baseline (signing in again, or after a pause)', () {
    late TadaRepository repo;
    late StoreSnapshot account;
    late Set<String> baseline;

    setUp(() {
      repo = TadaRepository.inMemory(clock: FakeClock(phoneDay));
      final list = repo.data.lists.first.id;
      repo.addTask(listId: list, title: 'Keep');
      repo.addTask(listId: list, title: 'Deleted elsewhere');
      repo.addTask(listId: list, title: 'Deleted here');
      account = snapshotOf(repo);
      baseline = idsOf(account); // signed out with exactly this
    });

    test('what the account deleted stays deleted; what the device deleted goes', () {
      String id(String title) => account.tasks.firstWhere((t) => t.title == title).id;
      final there = StoreSnapshot(
        lists: account.lists,
        tasks: [for (final t in account.tasks) if (t.title != 'Deleted elsewhere') t],
      );
      repo.deleteTask(id('Deleted here'));
      repo.addTask(listId: repo.data.lists.first.id, title: 'New here');
      final plan = planMerge(device: snapshotOf(repo), account: there, baseline: baseline);

      expect([for (final t in plan.upload.putTasks) t.title], ['New here']);
      expect(plan.upload.deleteTasks, [id('Deleted here')]);
      final names = titles(plan.result);
      expect(names, containsAll(['Keep', 'New here']));
      expect(names, isNot(contains('Deleted elsewhere')));
      expect(names, isNot(contains('Deleted here')));
    });

    test('a first sign-in deletes nothing', () {
      final plan = planMerge(device: const StoreSnapshot(), account: account);
      expect(plan.upload.isEmpty, isTrue);
      expect(plan.result.tasks, hasLength(account.tasks.length));
    });

    test('never deletes every list', () {
      final plan = planMerge(
        device: const StoreSnapshot(),
        account: StoreSnapshot(lists: account.lists),
        baseline: {for (final l in account.lists) l.id},
      );
      expect(plan.upload.deleteLists, isEmpty);
      expect(plan.result.lists, hasLength(account.lists.length));
    });
  });
}
