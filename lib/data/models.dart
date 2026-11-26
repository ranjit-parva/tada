import 'local_date.dart';

/// The version of the stored JSON. Bump it when a stored shape changes, and teach the
/// `fromJson` constructors (or `TadaRepository.open`) to read the older shape.
const int schemaVersion = 1;

/// The colours a list can have. T4 styles each name for the light and dark themes.
///
/// Stored by name, so the order here can change; [index] is the palette position.
enum ListColor {
  violet,
  blue,
  teal,
  green,
  yellow,
  orange,
  red,
  pink;

  /// The colour called [name], or [violet] for anything unknown.
  static ListColor fromName(String? name) =>
      values.firstWhere((color) => color.name == name, orElse: () => violet);
}

/// How a task comes back once it's done.
enum Repeat {
  none,
  daily,
  weekly,
  monthly,
  yearly;

  /// The repeat called [name], or [none] for anything unknown.
  static Repeat fromName(String? name) =>
      values.firstWhere((repeat) => repeat.name == name, orElse: () => none);
}

/// A list of tasks, such as "My Tasks" or "Groceries".
class TaskList {
  const TaskList({
    required this.id,
    required this.name,
    this.emoji = '',
    this.color = ListColor.violet,
    this.order = 0,
    required this.createdAt,
  });

  factory TaskList.fromJson(Map<String, Object?> json) => TaskList(
    id: json['id']! as String,
    name: json['name'] as String? ?? '',
    emoji: json['emoji'] as String? ?? '',
    color: ListColor.fromName(json['color'] as String?),
    order: (json['order'] as num?)?.toInt() ?? 0,
    createdAt: _instant(json['createdAt']) ?? _epoch,
  );

  final String id;
  final String name;

  /// One emoji shown with the name, or '' for none.
  final String emoji;
  final ListColor color;

  /// Lists are shown by ascending [order].
  final int order;
  final DateTime createdAt;

  TaskList copyWith({
    String? name,
    String? emoji,
    ListColor? color,
    int? order,
  }) => TaskList(
    id: id,
    name: name ?? this.name,
    emoji: emoji ?? this.emoji,
    color: color ?? this.color,
    order: order ?? this.order,
    createdAt: createdAt,
  );

  Map<String, Object?> toJson() => {
    'v': schemaVersion,
    'id': id,
    'name': name,
    'emoji': emoji,
    'color': color.name,
    'order': order,
    'createdAt': _instantJson(createdAt),
  };

  @override
  bool operator ==(Object other) =>
      other is TaskList &&
      other.id == id &&
      other.name == name &&
      other.emoji == emoji &&
      other.color == color &&
      other.order == order &&
      other.createdAt == createdAt;

  @override
  int get hashCode => Object.hash(id, name, emoji, color, order, createdAt);

  @override
  String toString() => 'TaskList($id, $emoji $name, ${color.name}, #$order)';
}

/// A task in a list.
class Task {
  const Task({
    required this.id,
    required this.listId,
    required this.title,
    this.notes = '',
    this.dueDate,
    this.dueTime,
    this.repeat = Repeat.none,
    this.repeatAnchor,
    this.done = false,
    this.doneAt,
    this.order = 0,
    required this.createdAt,
    required this.updatedAt,
  }) : assert(dueTime == null || (dueTime >= 0 && dueTime < 24 * 60));

  factory Task.fromJson(Map<String, Object?> json) {
    final dueDate = _date(json['dueDate']);
    final createdAt = _instant(json['createdAt']) ?? _epoch;
    final dueTime = (json['dueTime'] as num?)?.toInt();
    return Task(
      id: json['id']! as String,
      listId: json['listId']! as String,
      title: json['title'] as String? ?? '',
      notes: json['notes'] as String? ?? '',
      dueDate: dueDate,
      // A time only means something on a date.
      dueTime: dueDate != null && dueTime != null && dueTime >= 0
          ? dueTime % (24 * 60)
          : null,
      repeat: Repeat.fromName(json['repeat'] as String?),
      repeatAnchor: _date(json['repeatAnchor']),
      done: json['done'] as bool? ?? false,
      doneAt: _instant(json['doneAt']),
      order: (json['order'] as num?)?.toInt() ?? 0,
      createdAt: createdAt,
      updatedAt: _instant(json['updatedAt']) ?? createdAt,
    );
  }

  final String id;
  final String listId;
  final String title;

  /// Free text under the title, or ''.
  final String notes;

  /// The calendar day it's due, or null.
  final LocalDate? dueDate;

  /// Minutes after midnight on [dueDate] (17:30 is 1050), or null for "any time".
  /// Only set together with [dueDate].
  final int? dueTime;

  final Repeat repeat;

  /// The date a repeat counts from, so "the 31st" and "29 February" survive short
  /// months. The repository sets it; screens can ignore it.
  final LocalDate? repeatAnchor;

  final bool done;

  /// When it was ticked off, or null while open.
  final DateTime? doneAt;

  /// Open tasks are shown by ascending [order]; new tasks go on top.
  final int order;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get repeats => repeat != Repeat.none;
  bool get hasDue => dueDate != null;

  /// Open, and due before [today].
  bool isOverdueOn(LocalDate today) =>
      !done && dueDate != null && dueDate!.isBefore(today);

  /// Due on [today] exactly.
  bool isDueOn(LocalDate today) => dueDate == today;

  /// When it's due as a local time: [dueDate] at [dueTime], or at midnight without a
  /// time. Null without a due date.
  DateTime? get dueAt => dueDate?.atMinutes(dueTime ?? 0);

  /// A copy with the given fields changed. Nullable fields are cleared with the
  /// `clear...` flags: `task.copyWith(clearDueDate: true)` (which clears the time too).
  Task copyWith({
    String? listId,
    String? title,
    String? notes,
    LocalDate? dueDate,
    bool clearDueDate = false,
    int? dueTime,
    bool clearDueTime = false,
    Repeat? repeat,
    LocalDate? repeatAnchor,
    bool clearRepeatAnchor = false,
    bool? done,
    DateTime? doneAt,
    bool clearDoneAt = false,
    int? order,
    DateTime? updatedAt,
  }) {
    final newDueDate = clearDueDate ? null : dueDate ?? this.dueDate;
    return Task(
      id: id,
      listId: listId ?? this.listId,
      title: title ?? this.title,
      notes: notes ?? this.notes,
      dueDate: newDueDate,
      dueTime: newDueDate == null || clearDueTime
          ? null
          : dueTime ?? this.dueTime,
      repeat: repeat ?? this.repeat,
      repeatAnchor: clearRepeatAnchor
          ? null
          : repeatAnchor ?? this.repeatAnchor,
      done: done ?? this.done,
      doneAt: clearDoneAt ? null : doneAt ?? this.doneAt,
      order: order ?? this.order,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toJson() => {
    'v': schemaVersion,
    'id': id,
    'listId': listId,
    'title': title,
    'notes': notes,
    'dueDate': dueDate?.toJson(),
    'dueTime': dueTime,
    'repeat': repeat.name,
    'repeatAnchor': repeatAnchor?.toJson(),
    'done': done,
    'doneAt': doneAt == null ? null : _instantJson(doneAt!),
    'order': order,
    'createdAt': _instantJson(createdAt),
    'updatedAt': _instantJson(updatedAt),
  };

  @override
  bool operator ==(Object other) =>
      other is Task &&
      other.id == id &&
      other.listId == listId &&
      other.title == title &&
      other.notes == notes &&
      other.dueDate == dueDate &&
      other.dueTime == dueTime &&
      other.repeat == repeat &&
      other.repeatAnchor == repeatAnchor &&
      other.done == done &&
      other.doneAt == doneAt &&
      other.order == order &&
      other.createdAt == createdAt &&
      other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(
    id,
    listId,
    title,
    notes,
    dueDate,
    dueTime,
    repeat,
    repeatAnchor,
    done,
    doneAt,
    order,
    createdAt,
    updatedAt,
  );

  @override
  String toString() {
    final due = dueDate == null
        ? ''
        : ' due $dueDate${dueTime == null ? '' : ' ${formatMinutes(dueTime!)}'}';
    final repeating = repeats ? ' ${repeat.name}' : '';
    return 'Task($id, "$title"$due$repeating${done ? ', done' : ''})';
  }
}

/// One entry in the completion log, which the stats count. Completing a task adds one,
/// uncompleting removes it, and deleting the task keeps it.
class Completion {
  const Completion({
    required this.id,
    required this.taskId,
    required this.listId,
    required this.at,
    required this.day,
    this.nextTaskId,
  });

  factory Completion.fromJson(Map<String, Object?> json) {
    final at = _instant(json['at']) ?? _epoch;
    return Completion(
      id: json['id']! as String,
      taskId: json['taskId']! as String,
      listId: json['listId'] as String? ?? '',
      at: at,
      day: _date(json['day']) ?? LocalDate.fromDateTime(at),
      nextTaskId: json['nextTaskId'] as String?,
    );
  }

  final String id;
  final String taskId;
  final String listId;

  /// The moment it was ticked off.
  final DateTime at;

  /// The local calendar day it was ticked off, kept as a date so streaks don't move when
  /// the time zone does.
  final LocalDate day;

  /// The next occurrence this completion created for a repeating task, if any.
  final String? nextTaskId;

  Map<String, Object?> toJson() => {
    'v': schemaVersion,
    'id': id,
    'taskId': taskId,
    'listId': listId,
    'at': _instantJson(at),
    'day': day.toJson(),
    'nextTaskId': nextTaskId,
  };

  @override
  bool operator ==(Object other) =>
      other is Completion &&
      other.id == id &&
      other.taskId == taskId &&
      other.listId == listId &&
      other.at == at &&
      other.day == day &&
      other.nextTaskId == nextTaskId;

  @override
  int get hashCode => Object.hash(id, taskId, listId, at, day, nextTaskId);

  @override
  String toString() => 'Completion($taskId on $day)';
}

/// `17:05` for 1025 minutes after midnight.
String formatMinutes(int minutes) =>
    '${(minutes ~/ 60).toString().padLeft(2, '0')}:'
    '${(minutes % 60).toString().padLeft(2, '0')}';

final DateTime _epoch = DateTime.fromMillisecondsSinceEpoch(0);

/// Instants are stored as UTC ISO-8601 text and read back in local time.
String _instantJson(DateTime time) => time.toUtc().toIso8601String();

DateTime? _instant(Object? json) =>
    json is String ? DateTime.tryParse(json)?.toLocal() : null;

LocalDate? _date(Object? json) {
  if (json is! String) return null;
  try {
    return LocalDate.parse(json);
  } on FormatException {
    return null;
  }
}
