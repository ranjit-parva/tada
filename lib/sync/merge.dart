import '../data/models.dart';
import '../data/seed.dart';
import '../data/store.dart';
import '../data/views.dart';

/// What bringing a device's data into an account comes to: see [planMerge].
class MergePlan {
  const MergePlan({
    required this.upload,
    required this.result,
    required this.baseline,
  });

  /// The writes that bring the device's data into the account.
  final StoreChange upload;

  /// The account as it is once [upload] is in.
  final StoreSnapshot result;

  /// Every record id the device had: the account has now taken each one in, or chosen
  /// not to (a duplicate, untouched starter content). The next merge from the same
  /// device data reads a baseline id that's gone from the account as deleted there.
  final Set<String> baseline;
}

/// Brings a device's data into an account when the device signs in (or comes back after
/// sync was paused), so nothing either side has is lost and nothing is doubled:
///
/// - Lists: the same id is the same list; a list with the same name and emoji as one in
///   the account is that list (so both devices' "🛒 Groceries" become one). Others are
///   added after the account's lists.
/// - Tasks: the same id is the same task, and the one changed last wins. Both devices'
///   other tasks are kept, in the matching list, except the starter tasks (the first-run
///   "✨ My Tasks" and "🛒 Groceries" items): one already in the account isn't added
///   again, and an untouched one isn't added to an account already in use (that's the
///   other device's, which may have deleted them). A starter list left with nothing to
///   add isn't added either.
/// - The completion log: both devices' completions are kept, so streaks and done-today
///   count everything.
/// - [baseline]: the ids an earlier merge (or sign-out) of this device's data already
///   settled with the account. One the account no longer has was deleted there and isn't
///   brought back; one the device no longer has was deleted on the device since, and is
///   deleted from the account. Empty on a first sign-in: nothing is deleted then.
MergePlan planMerge({
  required StoreSnapshot device,
  required StoreSnapshot account,
  Set<String> baseline = const {},
}) {
  final accountLists = {for (final l in account.lists) l.id: l};
  final accountTasks = {for (final t in account.tasks) t.id: t};
  final accountLog = {for (final e in account.log) e.id: e};
  final deviceLists = {for (final l in device.lists) l.id: l};
  final deviceTasks = {for (final t in device.tasks) t.id: t};
  final deviceLog = {for (final e in device.log) e.id: e};
  final accountInUse =
      account.lists.isNotEmpty || account.tasks.isNotEmpty || account.log.isNotEmpty;

  final byName = <String, TaskList>{};
  for (final list in [...account.lists]..sort(compareLists)) {
    byName.putIfAbsent(_nameKey(list), () => list);
  }

  // Lists: where each of the device's lists goes in the account.
  final listTarget = <String, String>{};
  final newLists = <String, TaskList>{}; // device lists to add, in the device's order
  final deletedThere = <String>{}; // in the baseline, gone from the account
  for (final list in [...device.lists]..sort(compareLists)) {
    final same = byName[_nameKey(list)];
    if (accountLists.containsKey(list.id)) {
      listTarget[list.id] = list.id;
    } else if (same != null) {
      listTarget[list.id] = same.id;
    } else if (baseline.contains(list.id)) {
      deletedThere.add(list.id);
    } else {
      listTarget[list.id] = list.id;
      newLists[list.id] = list;
    }
  }

  // Tasks.
  final putTasks = <String, Task>{};
  final taskTarget = <String, String>{};
  for (final task in device.tasks) {
    final there = accountTasks[task.id];
    if (there != null) {
      if (task.updatedAt.isAfter(there.updatedAt)) {
        final listId = accountLists.containsKey(task.listId)
            ? task.listId
            : listTarget[task.listId] ?? there.listId;
        putTasks[task.id] = task.copyWith(listId: listId);
      }
      continue;
    }
    if (baseline.contains(task.id)) continue; // deleted in the account
    var listId = listTarget[task.listId];
    if (listId == null) {
      final list = deviceLists[task.listId];
      if (list == null || !deletedThere.contains(list.id)) continue;
      // A new task in a list the account deleted: the newer change wins, the list is back.
      deletedThere.remove(list.id);
      listId = listTarget[list.id] = list.id;
      newLists[list.id] = list;
    }
    final starter = _isStarterTask(task, deviceLists[task.listId]);
    if (starter) {
      final twin = account.tasks
          .where((t) => t.listId == listId && t.title == task.title)
          .firstOrNull;
      if (twin != null) {
        taskTarget[task.id] = twin.id;
        if (!_untouched(task) && task.updatedAt.isAfter(twin.updatedAt)) {
          putTasks[twin.id] = Task.fromJson({
            ...task.toJson(),
            'id': twin.id,
            'listId': twin.listId,
            'order': twin.order,
            'createdAt': twin.toJson()['createdAt'],
          });
        }
        continue;
      }
      if (accountInUse && _untouched(task)) continue;
    }
    putTasks[task.id] = task.copyWith(listId: listId);
  }

  // New lists, unless a starter list ends up with nothing to add to an account in use.
  final putLists = <String, TaskList>{};
  var order = account.lists.isEmpty
      ? 0
      : account.lists.map((l) => l.order).reduce((a, b) => a > b ? a : b) + 1;
  for (final list in newLists.values) {
    final empty = !putTasks.values.any((t) => t.listId == list.id);
    if (accountInUse && empty && _isStarterList(list)) continue;
    putLists[list.id] = list.order == order ? list : list.copyWith(order: order);
    order++;
  }
  // A task can only go where a list is.
  final listIds = {...accountLists.keys, ...putLists.keys};
  putTasks.removeWhere((_, task) => !listIds.contains(task.listId));

  // The completion log.
  final putLog = <String, Completion>{};
  for (final entry in device.log) {
    if (accountLog.containsKey(entry.id) || baseline.contains(entry.id)) continue;
    putLog[entry.id] = Completion(
      id: entry.id,
      taskId: taskTarget[entry.taskId] ?? entry.taskId,
      listId: listTarget[entry.listId] ?? entry.listId,
      at: entry.at,
      day: entry.day,
      nextTaskId: entry.nextTaskId == null
          ? null
          : taskTarget[entry.nextTaskId] ?? entry.nextTaskId,
    );
  }

  // What the device deleted since its last merge or sign-out.
  final deleteTasks = [
    for (final id in baseline)
      if (accountTasks.containsKey(id) && !deviceTasks.containsKey(id)) id,
  ];
  final deleteLog = [
    for (final id in baseline)
      if (accountLog.containsKey(id) && !deviceLog.containsKey(id)) id,
  ];
  final gone = deleteTasks.toSet();
  final deleteLists = [
    for (final id in baseline)
      if (accountLists.containsKey(id) &&
          !deviceLists.containsKey(id) &&
          // Keep a list that still has tasks (added elsewhere since).
          !account.tasks.any((t) => t.listId == id && !gone.contains(t.id)) &&
          !putTasks.values.any((t) => t.listId == id))
        id,
  ];
  // Never every list.
  if (deleteLists.length >= accountLists.length && putLists.isEmpty) {
    deleteLists.clear();
  }

  final resultLists = {...accountLists, ...putLists}
    ..removeWhere((id, _) => deleteLists.contains(id));
  final resultTasks = {...accountTasks, ...putTasks}
    ..removeWhere((id, _) => gone.contains(id));
  final resultLog = {...accountLog, ...putLog}
    ..removeWhere((id, _) => deleteLog.contains(id));

  return MergePlan(
    upload: StoreChange(
      putLists: putLists.values.toList(),
      putTasks: putTasks.values.toList(),
      putLog: putLog.values.toList(),
      deleteLists: deleteLists,
      deleteTasks: deleteTasks,
      deleteLog: deleteLog,
    ),
    result: StoreSnapshot(
      lists: resultLists.values.toList(),
      tasks: resultTasks.values.toList(),
      log: resultLog.values.toList(),
    ),
    baseline: {...deviceLists.keys, ...deviceTasks.keys, ...deviceLog.keys},
  );
}

/// Every record id in [data]: the baseline after copying the account into the device.
Set<String> idsOf(StoreSnapshot data) => {
  for (final l in data.lists) l.id,
  for (final t in data.tasks) t.id,
  for (final e in data.log) e.id,
};

String _nameKey(TaskList list) =>
    '${list.name.trim().toLowerCase()}\u0000${list.emoji.trim()}';

StarterList? _starterFor(TaskList? list) {
  if (list == null) return null;
  for (final starter in starterLists) {
    if (starter.name == list.name && starter.emoji == list.emoji) return starter;
  }
  return null;
}

bool _isStarterList(TaskList list) => _starterFor(list) != null;

bool _isStarterTask(Task task, TaskList? list) =>
    _starterFor(list)?.tasks.any((s) => s.title == task.title) ?? false;

/// Never ticked, edited or moved since it was made.
bool _untouched(Task task) =>
    !task.done &&
    task.updatedAt == task.createdAt &&
    task.notes.isEmpty &&
    task.repeat == Repeat.none;
