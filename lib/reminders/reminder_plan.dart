import 'package:flutter/foundation.dart' show immutable;

import '../data/models.dart';
import '../data/views.dart';

/// At most this many reminders are scheduled at once, the soonest first. Android lets an
/// app hold 500 alarms; the later ones are scheduled once these have gone by and Tada runs
/// again.
const int maxReminders = 64;

/// One notification Tada wants at a task's due time.
@immutable
class Reminder {
  const Reminder({
    required this.id,
    required this.taskId,
    required this.at,
    required this.title,
    required this.body,
  });

  /// The notification's id, made from [taskId] by [reminderIdFor].
  final int id;
  final String taskId;

  /// When, as local wall time: the task's due date at its due time.
  final DateTime at;

  /// "⏰ Call mom".
  final String title;

  /// The task's list: "🛒 Groceries".
  final String body;

  @override
  bool operator ==(Object other) =>
      other is Reminder &&
      other.id == id &&
      other.taskId == taskId &&
      other.at == at &&
      other.title == title &&
      other.body == body;

  @override
  int get hashCode => Object.hash(id, taskId, at, title, body);

  @override
  String toString() => 'Reminder($id, $taskId, $at, $title, $body)';
}

/// The reminders [data] calls for at [now]: one for every open task with a due date and a
/// due time still ahead, soonest first, at most [limit].
///
/// Each gets the id [idFor] makes from its task's id; if two tasks clash (rare: about one
/// chance in 400,000 with a hundred timed tasks), the newer task takes the next free number.
List<Reminder> planReminders(
  TadaData data, {
  required DateTime now,
  int limit = maxReminders,
  int Function(String taskId) idFor = reminderIdFor,
}) {
  final due = <(Task, DateTime)>[];
  for (final task in data.tasks) {
    if (task.done || task.dueTime == null) continue;
    final at = task.dueAt;
    if (at == null || !at.isAfter(now)) continue;
    due.add((task, at));
  }
  due.sort((a, b) {
    final byTime = a.$2.compareTo(b.$2);
    return byTime != 0 ? byTime : a.$1.id.compareTo(b.$1.id);
  });
  final chosen = due.take(limit).toList();

  final ids = <String, int>{};
  final taken = <int>{};
  final byAge = [for (final (task, _) in chosen) task.id]..sort();
  for (final taskId in byAge) {
    var id = idFor(taskId);
    while (!taken.add(id)) {
      id = (id + 1) & 0x7fffffff;
    }
    ids[taskId] = id;
  }

  return [
    for (final (task, at) in chosen)
      Reminder(
        id: ids[task.id]!,
        taskId: task.id,
        at: at,
        title: reminderTitle(task),
        body: reminderBody(data.list(task.listId)),
      ),
  ];
}

/// The notification's title: "⏰ " and the task's title.
String reminderTitle(Task task) => '⏰ ${task.title}';

/// The notification's text: the list's emoji and name ("🛒 Groceries"), or just the name.
String reminderBody(TaskList? list) {
  if (list == null) return '';
  return list.emoji.isEmpty ? list.name : '${list.emoji} ${list.name}';
}

/// A stable notification id for [taskId]: its 32-bit FNV-1a hash, made positive (31 bits).
/// The same on every platform (the multiply is split so the web's doubles stay exact).
int reminderIdFor(String taskId) {
  var hash = 0x811c9dc5;
  for (final unit in taskId.codeUnits) {
    hash ^= unit;
    // hash * 0x01000193 (FNV's prime, 2^24 + 0x193), modulo 2^32.
    hash = (((hash << 24) & 0xffffffff) + hash * 0x193) & 0xffffffff;
  }
  return hash & 0x7fffffff;
}
