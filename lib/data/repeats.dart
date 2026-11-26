import 'local_date.dart';
import 'models.dart';

/// The due date of the next occurrence of a repeating task finished on [today].
///
/// The next due date is the due date plus one interval, rolled forward until it is after
/// today, so a weekly task that's three weeks overdue comes back once, next week, not
/// three times. A task with no due date starts from today.
///
/// Steps are counted from [anchor] (the series' first due date, when known) rather than
/// from the last due date, so monthly on the 31st goes 31 Jan, 28 Feb, 31 Mar, and yearly
/// on 29 February comes back on 29 February in leap years.
LocalDate nextDueDate({
  required Repeat repeat,
  required LocalDate today,
  LocalDate? due,
  LocalDate? anchor,
}) {
  if (repeat == Repeat.none) {
    throw ArgumentError.value(repeat, 'repeat', 'must repeat');
  }
  final from = due ?? today;
  final start = anchor == null || anchor.isAfter(from) ? from : anchor;
  final floor = from.isAfter(today) ? from : today; // the answer is after this

  // Jump close to the answer, staying at or before it, then step.
  var step = switch (repeat) {
    Repeat.daily => start.daysUntil(floor),
    Repeat.weekly => start.daysUntil(floor) ~/ 7,
    Repeat.monthly =>
      (floor.year - start.year) * 12 + floor.month - start.month - 1,
    Repeat.yearly => floor.year - start.year - 1,
    Repeat.none => 0,
  };
  if (step < 1) step = 1;
  while (true) {
    final candidate = stepDate(start, repeat, step);
    if (candidate.isAfter(floor)) return candidate;
    step++;
  }
}

/// [start] moved [steps] intervals of [repeat] forward, clamping short months.
LocalDate stepDate(LocalDate start, Repeat repeat, int steps) => switch (repeat) {
  Repeat.none => start,
  Repeat.daily => start.addDays(steps),
  Repeat.weekly => start.addDays(7 * steps),
  Repeat.monthly => start.addMonths(steps),
  Repeat.yearly => start.addYears(steps),
};
