import 'local_date.dart';
import 'models.dart';
import 'views.dart';

/// How many days This week covers, today included. It's a rolling week (today and the
/// next six days), so it's as useful on a Saturday as on a Monday.
const int weekLength = 7;

/// One group of the This week view: the overdue tasks, or one day's.
class WeekDay {
  const WeekDay({this.date, this.tasks = const []});

  /// The day, or null for the overdue group.
  final LocalDate? date;

  /// In order: by due date (overdue ones, oldest first), then time (timed before untimed),
  /// then their list's order and their own.
  final List<Task> tasks;

  bool get isOverdue => date == null;

  @override
  bool operator ==(Object other) =>
      other is WeekDay && other.date == date && _listEquals(other.tasks, tasks);

  @override
  int get hashCode => Object.hash(date, Object.hashAll(tasks));

  @override
  String toString() => 'WeekDay(${date ?? 'overdue'}, ${tasks.length})';
}

/// The This week smart view: open tasks that are overdue or due from today through the
/// next six days, from every list, grouped by day.
class WeekView {
  const WeekView({required this.today, this.days = const []});

  /// Splits [tasks] into the groups of the week starting [today]: Overdue, then one group
  /// per day that has tasks, each sorted by [compare] (usually [TadaData.compareByDue]).
  /// Tasks without a due date or due after the week are left out; done ones are kept, so
  /// a screen can group a just-finished task that is still on show.
  factory WeekView.group(
    Iterable<Task> tasks,
    LocalDate today, {
    required Comparator<Task> compare,
  }) {
    final end = today.addDays(weekLength - 1);
    final inWeek = [
      for (final task in tasks)
        if (task.dueDate case final due? when !due.isAfter(end)) task,
    ]..sort(compare);
    final days = <WeekDay>[];
    LocalDate? date;
    var group = <Task>[];
    for (final task in inWeek) {
      final due = task.dueDate!;
      final day = due.isBefore(today) ? null : due;
      if (group.isNotEmpty && day != date) {
        days.add(WeekDay(date: date, tasks: List.unmodifiable(group)));
        group = [];
      }
      date = day;
      group.add(task);
    }
    if (group.isNotEmpty) {
      days.add(WeekDay(date: date, tasks: List.unmodifiable(group)));
    }
    return WeekView(today: today, days: List.unmodifiable(days));
  }

  /// The first day of the week.
  final LocalDate today;

  /// Overdue first (when anything is), then each day that has tasks, in order. Days with
  /// nothing due are left out.
  final List<WeekDay> days;

  /// The last day of the week: six days after [today].
  LocalDate get end => today.addDays(weekLength - 1);

  /// Whether a task due on [date] belongs here: overdue, or due by [end].
  bool covers(LocalDate date) => !date.isAfter(end);

  /// Every task, in order.
  List<Task> get all => [for (final day in days) ...day.tasks];

  int get count => days.fold(0, (sum, day) => sum + day.tasks.length);
  bool get isEmpty => days.isEmpty;

  @override
  bool operator ==(Object other) =>
      other is WeekView &&
      other.today == today &&
      _listEquals(other.days, days);

  @override
  int get hashCode => Object.hash(today, Object.hashAll(days));
}

/// The This week query, beside [TadaData.today].
extension WeekQuery on TadaData {
  /// The This week view on [today]: open tasks overdue or due in the seven days from
  /// [today], from every list.
  WeekView week(LocalDate today) => WeekView.group(
    tasks.where((task) => !task.done),
    today,
    compare: compareByDue,
  );
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
