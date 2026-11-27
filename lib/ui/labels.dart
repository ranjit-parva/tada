import 'package:material_ui/material_ui.dart';

import 'package:tada/data/data.dart';

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// A due date as a chip says it: Today, Tomorrow, Yesterday, a weekday within a week
/// either way ("Fri"), or a date ("Dec 5", with the year when it isn't this year's).
String dueDateLabel(LocalDate due, LocalDate today) {
  final days = today.daysUntil(due);
  if (days == 0) return 'Today';
  if (days == 1) return 'Tomorrow';
  if (days == -1) return 'Yesterday';
  if (days.abs() < 7) return _weekdays[due.weekday - 1];
  return dateLabel(due, today);
}

/// "Dec 5", or "Dec 5, 2027" in another year.
String dateLabel(LocalDate date, LocalDate today) {
  final short = '${_months[date.month - 1]} ${date.day}';
  return date.year == today.year ? short : '$short, ${date.year}';
}

/// "Thu, Nov 26".
String longDateLabel(LocalDate date) =>
    '${_weekdays[date.weekday - 1]}, ${_months[date.month - 1]} ${date.day}';

/// A time of day in the device's format: "5:00 PM" or "17:00".
String timeLabel(BuildContext context, int minutes) =>
    MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );

/// The due date with its time, as one chip label: "Fri, 5:00 PM".
String dueLabel(BuildContext context, Task task, LocalDate today) {
  final date = dueDateLabel(task.dueDate!, today);
  return task.dueTime == null
      ? date
      : '$date, ${timeLabel(context, task.dueTime!)}';
}

String repeatLabel(Repeat repeat) => switch (repeat) {
  Repeat.none => 'Never',
  Repeat.daily => 'Daily',
  Repeat.weekly => 'Weekly',
  Repeat.monthly => 'Monthly',
  Repeat.yearly => 'Yearly',
};

/// The Monday after this week: what "next week" means (as in quick add).
LocalDate nextWeek(LocalDate today) => today.addDays(8 - today.weekday);

/// A time as look B writes it: "5 pm", "5:30 pm".
String compactTime(int minutes) {
  final hour = minutes ~/ 60;
  final minute = minutes % 60;
  final h12 = hour % 12 == 0 ? 12 : hour % 12;
  final mm = minute == 0 ? '' : ':${minute.toString().padLeft(2, '0')}';
  return '$h12$mm ${hour < 12 ? 'am' : 'pm'}';
}

/// A day's header in This week: "Overdue" (for null), "Today", "Tomorrow", or the day as
/// "Sat 28 Nov".
String weekDayLabel(LocalDate? date, LocalDate today) {
  if (date == null) return 'Overdue';
  final days = today.daysUntil(date);
  if (days == 0) return 'Today';
  if (days == 1) return 'Tomorrow';
  return '${_weekdays[date.weekday - 1]} ${date.day} ${_months[date.month - 1]}';
}
