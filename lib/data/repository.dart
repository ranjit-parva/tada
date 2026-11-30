import 'dart:async';

import 'clock.dart';
import 'ids.dart';
import 'local_date.dart';
import 'models.dart';
import 'quick_add.dart';
import 'repeats.dart';
import 'seed.dart';
import 'stats.dart';
import 'store.dart';
import 'views.dart';

/// What finishing a task did, for the celebration.
class CompletionResult {
  const CompletionResult({
    required this.task,
    required this.list,
    this.next,
    required this.listCleared,
    required this.stats,
  });

  /// The task, now done.
  final Task task;

  /// Its list (for the celebration's colour and the list-cleared message).
  final TaskList list;

  /// The next occurrence, when the task repeats; it's open, in the same list.
  final Task? next;

  /// The list has no open tasks left (a repeat's next occurrence counts as open).
  final bool listCleared;

  /// The stats right after this completion.
  final Stats stats;

  /// Tasks finished today, including this one.
  int get doneToday => stats.doneToday;

  /// Days in a row with a finished task, including today.
  int get streakDays => stats.streakDays;
}

/// What a delete removed. Pass it to [TadaRepository.restore] to undo the delete.
class Removed {
  const Removed({this.lists = const [], this.tasks = const []});

  final List<TaskList> lists;
  final List<Task> tasks;

  bool get isEmpty => lists.isEmpty && tasks.isEmpty;
}

/// Tada's data and every change to it. Plain Dart; the UI reaches it through the
/// providers in `lib/state/providers.dart`.
///
/// Everything lives in memory, so reads ([data]) are instant and changes return their
/// result at once (a celebration can start on the same frame as the tap). Each change is
/// then saved in the background, in order; [whenSaved] waits for that.
///
/// There is always at least one list.
class TadaRepository {
  TadaRepository._(this._store, this.clock, StoreSnapshot snapshot, IdGenerator? ids)
    : _ids = ids ?? IdGenerator(),
      _meta = snapshot.meta,
      _zone = Zone.current {
    for (final list in snapshot.lists) {
      _lists[list.id] = list;
    }
    for (final task in snapshot.tasks) {
      _tasks[task.id] = task;
    }
    for (final entry in snapshot.log) {
      _log[entry.id] = entry;
    }
    _data = _snapshot();
  }

  /// Loads everything from [store]. On first run it adds the starter lists (unless
  /// [seed] is false, which leaves one empty "My Tasks").
  static Future<TadaRepository> open(
    TadaStore store, {
    Clock clock = const SystemClock(),
    IdGenerator? ids,
    bool seed = true,
  }) async {
    final repository = TadaRepository._(store, clock, await store.load(), ids);
    repository._prepare(seed: seed);
    return repository;
  }

  /// A repository that saves nothing: for tests, previews, and the app when device
  /// storage fails. Starts with the starter lists unless [seed] is false.
  factory TadaRepository.inMemory({
    Clock clock = const SystemClock(),
    IdGenerator? ids,
    bool seed = true,
  }) {
    final repository = TadaRepository._(
      MemoryStore(),
      clock,
      const StoreSnapshot(),
      ids,
    );
    repository._prepare(seed: seed);
    return repository;
  }

  /// Tells the time for due dates, Today and stats.
  final Clock clock;

  final TadaStore _store;
  final IdGenerator _ids;
  final Zone _zone;
  final Map<String, TaskList> _lists = {};
  final Map<String, Task> _tasks = {};
  final Map<String, Completion> _log = {};
  final StreamController<TadaData> _changes = StreamController.broadcast(
    sync: true,
  );
  StoreMeta _meta;
  late TadaData _data;
  Future<void> _saving = Future.value();

  /// Called when saving a change fails. By default the error goes to the zone's
  /// uncaught-error handler, which Flutter prints (and which fails a test).
  void Function(Object error, StackTrace stack)? onSaveError;

  /// Everything, as of now.
  TadaData get data => _data;

  /// A new [TadaData] after every change, delivered synchronously.
  Stream<TadaData> get changes => _changes.stream;

  /// Whether changes outlive the app. False in memory (tests, or when device storage
  /// couldn't be opened).
  bool get savesToDevice => _store.persistent;

  /// Whether [deleteList] would work: false for the last list.
  bool get canDeleteList => _lists.length > 1;

  /// Completes when every change so far is saved. Never throws.
  Future<void> whenSaved() => _saving;

  /// Saves what's pending and closes the store.
  Future<void> close() async {
    await whenSaved();
    await _store.close();
    await _changes.close();
  }

  // Lists

  /// Adds a list at the end. Without a [color], it takes the first colour no other list
  /// uses.
  TaskList createList(String name, {String emoji = '', ListColor? color}) {
    final now = clock.now();
    final list = TaskList(
      id: _ids.next(now),
      name: name.trim(),
      emoji: emoji.trim(),
      color: color ?? _unusedColor(),
      order: _lists.isEmpty
          ? 0
          : _lists.values.map((l) => l.order).reduce(_max) + 1,
      createdAt: now,
    );
    _write(lists: [list]);
    return list;
  }

  /// Renames a list, or changes its emoji ('' for none) or colour.
  TaskList updateList(
    String listId, {
    String? name,
    String? emoji,
    ListColor? color,
  }) {
    final list = _list(listId);
    final updated = list.copyWith(
      name: name?.trim(),
      emoji: emoji?.trim(),
      color: color,
    );
    if (updated != list) _write(lists: [updated]);
    return updated;
  }

  /// Puts the lists in the order of [listIds]; lists not named keep their order after
  /// them.
  void reorderLists(List<String> listIds) {
    final ordered = _reorder(_data.lists, listIds, (list) => list.id);
    _write(
      lists: [
        for (var i = 0; i < ordered.length; i++)
          if (ordered[i].order != i) ordered[i].copyWith(order: i),
      ],
    );
  }

  /// Deletes a list and its tasks (their completion history stays in the stats).
  /// Throws a [StateError] for the last list: see [canDeleteList].
  Removed deleteList(String listId) {
    final list = _lists[listId];
    if (list == null) return const Removed();
    if (!canDeleteList) {
      throw StateError('Tada keeps at least one list');
    }
    final tasks = _tasks.values.where((t) => t.listId == listId).toList();
    _write(deleteLists: [listId], deleteTasks: [for (final t in tasks) t.id]);
    return Removed(lists: [list], tasks: tasks);
  }

  // Tasks

  /// Adds a task at the top of list [listId].
  Task addTask({
    required String listId,
    required String title,
    String notes = '',
    LocalDate? dueDate,
    int? dueTime,
    Repeat repeat = Repeat.none,
  }) {
    _list(listId);
    final now = clock.now();
    final task = Task(
      id: _ids.next(now),
      listId: listId,
      title: title.trim(),
      notes: notes.trim(),
      dueDate: dueDate,
      dueTime: dueDate == null ? null : dueTime,
      repeat: repeat,
      repeatAnchor: repeat == Repeat.none ? null : dueDate,
      order: _topOrder(listId),
      createdAt: now,
      updatedAt: now,
    );
    _write(tasks: [task]);
    return task;
  }

  /// Adds what the quick-add bar understood: into its `#list` if it named one,
  /// otherwise into [listId].
  Task addQuickAdd(QuickAdd parsed, {required String listId}) => addTask(
    listId: parsed.list?.id ?? listId,
    title: parsed.title,
    dueDate: parsed.dueDate,
    dueTime: parsed.dueTime,
    repeat: parsed.repeat,
  );

  /// Saves an edited task (title, notes, due date and time, repeat, or list), made with
  /// [Task.copyWith]. Changing its list moves it to the top of the new list. Done-ness
  /// can't change here: use [complete] and [uncomplete].
  Task updateTask(Task task) {
    final old = _task(task.id);
    _list(task.listId);
    var updated = task.copyWith(
      title: task.title.trim(),
      done: old.done,
      doneAt: old.doneAt,
      clearDoneAt: old.doneAt == null,
    );
    if (updated.dueDate != old.dueDate || updated.repeat != old.repeat) {
      updated = updated.repeats && updated.dueDate != null
          ? updated.copyWith(repeatAnchor: updated.dueDate)
          : updated.copyWith(clearRepeatAnchor: true);
    }
    if (updated.listId != old.listId) {
      updated = updated.copyWith(order: _topOrder(updated.listId));
    }
    if (updated == old) return old;
    updated = updated.copyWith(updatedAt: clock.now());
    _write(tasks: [updated]);
    return updated;
  }

  /// Moves a task to the top of another list.
  Task moveTask(String taskId, String toListId) {
    final task = _task(taskId);
    if (task.listId == toListId) return task;
    return updateTask(task.copyWith(listId: toListId));
  }

  /// Puts the open tasks of list [listId] in the order of [openTaskIds] (for example
  /// after a drag); open tasks not named keep their order after them.
  void reorderTasks(String listId, List<String> openTaskIds) {
    final ordered = _reorder(
      _data.tasksIn(listId).open,
      openTaskIds,
      (task) => task.id,
    );
    final now = clock.now();
    _write(
      tasks: [
        for (var i = 0; i < ordered.length; i++)
          if (ordered[i].order != i)
            ordered[i].copyWith(order: i, updatedAt: now),
      ],
    );
  }

  /// Deletes a task; its completion history stays in the stats.
  Removed deleteTask(String taskId) {
    final task = _tasks[taskId];
    if (task == null) return const Removed();
    _write(deleteTasks: [taskId]);
    return Removed(tasks: [task]);
  }

  /// Deletes the finished tasks of list [listId].
  Removed clearCompleted(String listId) {
    final done = _data.tasksIn(listId).completed;
    if (done.isNotEmpty) _write(deleteTasks: [for (final t in done) t.id]);
    return Removed(tasks: done);
  }

  /// Undoes a delete: puts back exactly what [removed] holds. A task whose list is
  /// gone meanwhile lands on top of the first list.
  void restore(Removed removed) {
    if (removed.isEmpty) return;
    final listIds = {..._lists.keys, for (final l in removed.lists) l.id};
    final fallback = [..._lists.values, ...removed.lists].reduce(
      (a, b) => compareLists(a, b) <= 0 ? a : b,
    );
    var top = _topOrder(fallback.id);
    _write(
      lists: removed.lists,
      tasks: [
        for (final task in removed.tasks)
          listIds.contains(task.listId)
              ? task
              : task.copyWith(listId: fallback.id, order: top--),
      ],
    );
  }

  // Completing

  /// Ticks a task off. Logs the completion for the stats and, for a repeating task,
  /// adds its next occurrence. Returns what the celebration needs, or null when there's
  /// nothing to celebrate (no such task, or it was already done).
  CompletionResult? complete(String taskId) {
    final task = _tasks[taskId];
    if (task == null || task.done) return null;
    final now = clock.now();
    final today = LocalDate.fromDateTime(now);

    Task? next;
    if (task.repeats) {
      final from = task.dueDate ?? today;
      final anchor = task.repeatAnchor;
      final start = anchor == null || anchor.isAfter(from) ? from : anchor;
      next = Task(
        id: _ids.next(now),
        listId: task.listId,
        title: task.title,
        notes: task.notes,
        dueDate: nextDueDate(
          repeat: task.repeat,
          today: today,
          due: task.dueDate,
          anchor: start,
        ),
        dueTime: task.dueTime,
        repeat: task.repeat,
        repeatAnchor: start,
        order: task.order,
        createdAt: now,
        updatedAt: now,
      );
    }
    final done = task.copyWith(done: true, doneAt: now, updatedAt: now);
    final entry = Completion(
      id: _ids.next(now),
      taskId: task.id,
      listId: task.listId,
      at: now,
      day: today,
      nextTaskId: next?.id,
    );
    _write(tasks: [done, ?next], log: [entry]);
    return CompletionResult(
      task: done,
      list: _lists[task.listId]!,
      next: next,
      listCleared: _data.openCount(task.listId) == 0,
      stats: _data.stats(today),
    );
  }

  /// Unticks a task, undoing [complete] exactly: the log entry goes, and so does the
  /// next occurrence that completion added (if it's still open). Returns the reopened
  /// task, or null when there's nothing to undo (no such task, or it's open).
  Task? uncomplete(String taskId) {
    final task = _tasks[taskId];
    if (task == null || !task.done) return null;
    Completion? entry;
    for (final candidate in _log.values) {
      if (candidate.taskId != taskId) continue;
      if (entry == null || candidate.at.compareTo(entry.at) >= 0) {
        entry = candidate;
      }
    }
    final next = entry?.nextTaskId == null ? null : _tasks[entry!.nextTaskId];
    final reopened = task.copyWith(
      done: false,
      clearDoneAt: true,
      updatedAt: clock.now(),
    );
    _write(
      tasks: [reopened],
      deleteTasks: [if (next != null && !next.done) next.id],
      deleteLog: [?entry?.id],
    );
    return reopened;
  }

  // Sync (lib/sync/, T13)

  /// Takes in a change made elsewhere and already saved there, such as another device's
  /// edit arriving through sync: updates what's in memory and tells listeners, but saves
  /// nothing. Records that are already exactly so are skipped, so an echo of an earlier
  /// change tells nobody. A task whose list isn't here (yet) is kept but left out of
  /// [data] until the list arrives. If the change leaves no list at all, one empty list is
  /// made and saved, as [open] does.
  void receive(StoreChange change) {
    var changed = false;
    for (final list in change.putLists) {
      if (_lists[list.id] != list) {
        _lists[list.id] = list;
        changed = true;
      }
    }
    for (final id in change.deleteLists) {
      changed = _lists.remove(id) != null || changed;
    }
    for (final task in change.putTasks) {
      if (_tasks[task.id] != task) {
        _tasks[task.id] = task;
        changed = true;
      }
    }
    for (final id in change.deleteTasks) {
      changed = _tasks.remove(id) != null || changed;
    }
    for (final entry in change.putLog) {
      if (_log[entry.id] != entry) {
        _log[entry.id] = entry;
        changed = true;
      }
    }
    for (final id in change.deleteLog) {
      changed = _log.remove(id) != null || changed;
    }
    if (_lists.isEmpty) {
      _write(lists: [_defaultList()]); // tells listeners too
    } else if (changed) {
      _data = _snapshot();
      if (!_changes.isClosed) _changes.add(_data);
    }
  }

  /// Replaces every list, task and completion in memory with [snapshot]'s and tells
  /// listeners, saving nothing: for switching to data that's kept elsewhere, such as
  /// signing in to sync or out of it. The store's meta stays. With no lists in
  /// [snapshot], one empty list is made and saved, as [open] does.
  void replaceAll(StoreSnapshot snapshot) {
    _lists
      ..clear()
      ..addEntries([for (final list in snapshot.lists) MapEntry(list.id, list)]);
    _tasks
      ..clear()
      ..addEntries([for (final task in snapshot.tasks) MapEntry(task.id, task)]);
    _log
      ..clear()
      ..addEntries([for (final entry in snapshot.log) MapEntry(entry.id, entry)]);
    if (_lists.isEmpty) {
      _write(lists: [_defaultList()]);
    } else {
      _data = _snapshot();
      if (!_changes.isClosed) _changes.add(_data);
    }
  }

  TaskList _defaultList() =>
      TaskList(id: _ids.next(clock.now()), name: defaultListName, createdAt: clock.now());

  // Internals

  /// First-run seeding, schema stamp and repairs, saved as one change.
  void _prepare({required bool seed}) {
    final now = clock.now();
    final lists = <TaskList>[];
    final tasks = <Task>[];
    var meta = _meta;

    if (meta.seededAt == null) {
      if (seed && _lists.isEmpty) {
        final today = LocalDate.fromDateTime(now);
        for (final (i, starter) in starterLists.indexed) {
          final list = TaskList(
            id: _ids.next(now),
            name: starter.name,
            emoji: starter.emoji,
            color: starter.color,
            order: i,
            createdAt: now,
          );
          lists.add(list);
          for (final (j, item) in starter.tasks.indexed) {
            tasks.add(
              Task(
                id: _ids.next(now),
                listId: list.id,
                title: item.title,
                dueDate: item.dueToday ? today : null,
                order: j,
                createdAt: now,
                updatedAt: now,
              ),
            );
          }
        }
      }
      meta = StoreMeta(schema: meta.schema, seededAt: now);
    }
    if (_lists.isEmpty && lists.isEmpty) {
      lists.add(
        TaskList(
          id: _ids.next(now),
          name: defaultListName,
          createdAt: now,
        ),
      );
    }
    if (meta.schema == null || meta.schema! < schemaVersion) {
      // Migrations from older schemas go here, before the stamp.
      meta = StoreMeta(schema: schemaVersion, seededAt: meta.seededAt);
    }

    // Repairs: a task whose list is missing moves to the first list.
    final listIds = {..._lists.keys, for (final l in lists) l.id};
    final first = [..._lists.values, ...lists].reduce(
      (a, b) => compareLists(a, b) <= 0 ? a : b,
    );
    for (final task in _tasks.values) {
      if (!listIds.contains(task.listId)) {
        tasks.add(task.copyWith(listId: first.id));
      }
    }

    if (lists.isNotEmpty || tasks.isNotEmpty || !identical(meta, _meta)) {
      _write(lists: lists, tasks: tasks, meta: meta);
    }
  }

  /// Applies a change in memory, tells listeners, and queues it for saving.
  void _write({
    List<TaskList> lists = const [],
    List<String> deleteLists = const [],
    List<Task> tasks = const [],
    List<String> deleteTasks = const [],
    List<Completion> log = const [],
    List<String> deleteLog = const [],
    StoreMeta? meta,
  }) {
    final change = StoreChange(
      putLists: lists,
      deleteLists: deleteLists,
      putTasks: tasks,
      deleteTasks: deleteTasks,
      putLog: log,
      deleteLog: deleteLog,
      meta: meta,
    );
    if (change.isEmpty) return;
    for (final list in lists) {
      _lists[list.id] = list;
    }
    deleteLists.forEach(_lists.remove);
    for (final task in tasks) {
      _tasks[task.id] = task;
    }
    deleteTasks.forEach(_tasks.remove);
    for (final entry in log) {
      _log[entry.id] = entry;
    }
    deleteLog.forEach(_log.remove);
    if (meta != null) _meta = meta;

    _data = _snapshot();
    if (!_changes.isClosed) _changes.add(_data);
    _saving = _saving
        .then((_) => _store.apply(change))
        .catchError(_reportSaveError);
  }

  void _reportSaveError(Object error, StackTrace stack) {
    final handler = onSaveError;
    if (handler != null) {
      handler(error, stack);
    } else {
      _zone.handleUncaughtError(error, stack);
    }
  }

  // A task without its list can only come from sync, for a moment (its list is on its
  // way) or after one device deleted the list while another edited the task; it isn't
  // shown (see [receive]).
  TadaData _snapshot() => TadaData(
    lists: _lists.values.toList(),
    tasks: _tasks.values.where((task) => _lists.containsKey(task.listId)),
    log: _log.values.toList(),
  );

  TaskList _list(String id) =>
      _lists[id] ?? (throw ArgumentError.value(id, 'listId', 'no such list'));

  Task _task(String id) =>
      _tasks[id] ?? (throw ArgumentError.value(id, 'taskId', 'no such task'));

  /// An order above every task in the list, done or not (an unticked task goes back to
  /// where it was).
  int _topOrder(String listId) {
    final orders = _tasks.values
        .where((t) => t.listId == listId)
        .map((t) => t.order);
    return orders.isEmpty ? 0 : orders.reduce(_min) - 1;
  }

  ListColor _unusedColor() {
    final used = {for (final list in _lists.values) list.color};
    for (final color in ListColor.values) {
      if (!used.contains(color)) return color;
    }
    return ListColor.values[_lists.length % ListColor.values.length];
  }

  static List<T> _reorder<T>(
    List<T> current,
    List<String> ids,
    String Function(T) idOf,
  ) {
    final byId = {for (final item in current) idOf(item): item};
    final named = [
      for (final id in ids.toSet())
        if (byId[id] != null) byId[id] as T,
    ];
    final namedIds = {for (final item in named) idOf(item)};
    return [
      ...named,
      ...current.where((item) => !namedIds.contains(idOf(item))),
    ];
  }

  static int _min(int a, int b) => a < b ? a : b;
  static int _max(int a, int b) => a > b ? a : b;
}
