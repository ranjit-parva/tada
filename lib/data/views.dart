import 'local_date.dart';
import 'models.dart';
import 'stats.dart';

/// Everything Tada knows at one moment: lists, tasks and the completion log. Immutable;
/// the repository makes a new one after every change. The queries below are pure.
class TadaData {
  TadaData({
    required List<TaskList> lists,
    required Iterable<Task> tasks,
    required List<Completion> log,
  }) : lists = List.unmodifiable(lists.toList()..sort(compareLists)),
       _tasks = {for (final task in tasks) task.id: task},
       log = List.unmodifiable(log.toList()..sort(_byTime));

  /// Every list, in display order. Never empty once the repository is open.
  final List<TaskList> lists;

  /// Every completion, oldest first.
  final List<Completion> log;

  final Map<String, Task> _tasks;

  /// Every task, done or not, in no particular order.
  Iterable<Task> get tasks => _tasks.values;

  late final Map<String, TaskList> _listsById = {
    for (final list in lists) list.id: list,
  };

  late final Map<String, List<Task>> _tasksByList = () {
    final byList = <String, List<Task>>{};
    for (final task in _tasks.values) {
      (byList[task.listId] ??= []).add(task);
    }
    return byList;
  }();

  TaskList? list(String id) => _listsById[id];
  Task? task(String id) => _tasks[id];

  /// The tasks of list [listId]: open ones in the user's order, finished ones newest
  /// first. Empty for a list that doesn't exist.
  ListTasks tasksIn(String listId) {
    final open = <Task>[];
    final completed = <Task>[];
    for (final task in _tasksByList[listId] ?? const <Task>[]) {
      (task.done ? completed : open).add(task);
    }
    open.sort(compareByOrder);
    completed.sort(compareByDoneAt);
    return ListTasks(open: open, completed: completed);
  }

  /// How many open tasks list [listId] has.
  int openCount(String listId) =>
      (_tasksByList[listId] ?? const <Task>[]).where((t) => !t.done).length;

  /// Every list with its counts, in display order.
  List<ListSummary> get summaries => [
    for (final list in lists)
      ListSummary(
        list: list,
        openCount: openCount(list.id),
        doneCount: (_tasksByList[list.id] ?? const <Task>[])
            .where((t) => t.done)
            .length,
      ),
  ];

  /// The Today view on [today]: open tasks due today or earlier, from every list.
  TodayView today(LocalDate today) {
    final due = _tasks.values
        .where((t) => !t.done && t.dueDate != null && !t.dueDate!.isAfter(today))
        .toList()
      ..sort(compareByDue);
    return TodayView(
      overdue: [for (final t in due) if (t.dueDate!.isBefore(today)) t],
      dueToday: [for (final t in due) if (t.dueDate == today) t],
    );
  }

  /// The stats as of [today].
  Stats stats(LocalDate today) => Stats.fromLog(log, today);

  /// Orders tasks by due date (no date last), then time (timed before untimed), then
  /// their list's order and their own. The Today view uses it; so can a "by date" sort.
  int compareByDue(Task a, Task b) {
    final dates = _compareNullsLast(a.dueDate, b.dueDate);
    if (dates != 0) return dates;
    final times = _compareNullsLast(a.dueTime, b.dueTime);
    if (times != 0) return times;
    final lists = (_listsById[a.listId]?.order ?? 0).compareTo(
      _listsById[b.listId]?.order ?? 0,
    );
    if (lists != 0) return lists;
    return compareByOrder(a, b);
  }

  static int _byTime(Completion a, Completion b) {
    final at = a.at.compareTo(b.at);
    return at != 0 ? at : a.id.compareTo(b.id);
  }
}

/// A list and its counts, for the list switcher.
class ListSummary {
  const ListSummary({
    required this.list,
    required this.openCount,
    required this.doneCount,
  });

  final TaskList list;
  final int openCount;
  final int doneCount;

  @override
  bool operator ==(Object other) =>
      other is ListSummary &&
      other.list == list &&
      other.openCount == openCount &&
      other.doneCount == doneCount;

  @override
  int get hashCode => Object.hash(list, openCount, doneCount);
}

/// One list's tasks, split the way the list screen shows them.
class ListTasks {
  const ListTasks({this.open = const [], this.completed = const []});

  /// Not done yet, in the user's order (new ones on top).
  final List<Task> open;

  /// Done, most recently finished first.
  final List<Task> completed;

  bool get isEmpty => open.isEmpty && completed.isEmpty;

  /// Everything is done (and there was something to do).
  bool get allDone => open.isEmpty && completed.isNotEmpty;

  @override
  bool operator ==(Object other) =>
      other is ListTasks &&
      _listEquals(other.open, open) &&
      _listEquals(other.completed, completed);

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(open), Object.hashAll(completed));
}

/// The Today smart view: open tasks due today or overdue, from every list.
class TodayView {
  const TodayView({this.overdue = const [], this.dueToday = const []});

  /// Due before today, oldest first, then by time.
  final List<Task> overdue;

  /// Due today: tasks with a time first, by time, then the rest.
  final List<Task> dueToday;

  /// [overdue] then [dueToday].
  List<Task> get all => [...overdue, ...dueToday];

  int get count => overdue.length + dueToday.length;
  bool get isEmpty => count == 0;

  @override
  bool operator ==(Object other) =>
      other is TodayView &&
      _listEquals(other.overdue, overdue) &&
      _listEquals(other.dueToday, dueToday);

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(overdue), Object.hashAll(dueToday));
}

/// Lists by [TaskList.order], then age.
int compareLists(TaskList a, TaskList b) {
  final order = a.order.compareTo(b.order);
  if (order != 0) return order;
  final age = a.createdAt.compareTo(b.createdAt);
  return age != 0 ? age : a.id.compareTo(b.id);
}

/// Open tasks by [Task.order]; ties put the newer task first.
int compareByOrder(Task a, Task b) {
  final order = a.order.compareTo(b.order);
  if (order != 0) return order;
  final age = b.createdAt.compareTo(a.createdAt);
  return age != 0 ? age : a.id.compareTo(b.id);
}

/// Finished tasks, most recently finished first.
int compareByDoneAt(Task a, Task b) {
  final at = _compareNullsLast(b.doneAt, a.doneAt);
  return at != 0 ? at : compareByOrder(a, b);
}

int _compareNullsLast(Comparable<Object?>? a, Comparable<Object?>? b) {
  if (a == null) return b == null ? 0 : 1;
  if (b == null) return -1;
  return a.compareTo(b);
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
