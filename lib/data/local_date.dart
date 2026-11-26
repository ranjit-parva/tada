import 'dart:math' as math;

/// A calendar date with no time of day and no time zone: what "due Friday" means.
///
/// Arithmetic runs on UTC midnights, so daylight-saving changes never shift a date.
/// Serialised as `2026-11-26`.
class LocalDate implements Comparable<LocalDate> {
  /// [month] is 1-12 and [day] 1-31. Use [tryCreate] for input that may not exist.
  const LocalDate(this.year, this.month, this.day)
    : assert(month >= 1 && month <= 12),
      assert(day >= 1 && day <= 31);

  /// The local calendar date of [time].
  LocalDate.fromDateTime(DateTime time) : this(time.year, time.month, time.day);

  /// Parses the JSON form, `2026-11-26`. Throws a [FormatException] otherwise.
  factory LocalDate.parse(String text) {
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(text);
    final date = match == null
        ? null
        : tryCreate(
            int.parse(match[1]!),
            int.parse(match[2]!),
            int.parse(match[3]!),
          );
    if (date == null) throw FormatException('Not a date', text);
    return date;
  }

  /// The date, or null when it doesn't exist (31 April, 29 February 2027).
  static LocalDate? tryCreate(int year, int month, int day) {
    if (month < 1 || month > 12 || day < 1) return null;
    if (day > daysInMonth(year, month)) return null;
    return LocalDate(year, month, day);
  }

  /// How many days [month] has in [year].
  static int daysInMonth(int year, int month) =>
      DateTime.utc(year, month + 1, 0).day;

  final int year;
  final int month;
  final int day;

  DateTime get _utc => DateTime.utc(year, month, day);

  /// 1 for Monday to 7 for Sunday, like [DateTime.weekday].
  int get weekday => _utc.weekday;

  /// The date [days] later (or earlier, when negative).
  LocalDate addDays(int days) =>
      LocalDate.fromDateTime(DateTime.utc(year, month, day + days));

  /// The same day [months] later, clamped to the month's end: 31 January plus one
  /// month is 28 (or 29) February.
  LocalDate addMonths(int months) {
    final index = year * 12 + (month - 1) + months;
    final newYear = index ~/ 12;
    final newMonth = index % 12 + 1;
    return LocalDate(
      newYear,
      newMonth,
      math.min(day, daysInMonth(newYear, newMonth)),
    );
  }

  /// The same day [years] later; 29 February becomes 28 February in other years.
  LocalDate addYears(int years) => addMonths(12 * years);

  /// Whole days from this date to [other]: negative when [other] is earlier.
  int daysUntil(LocalDate other) => other._utc.difference(_utc).inDays;

  bool isBefore(LocalDate other) => compareTo(other) < 0;
  bool isAfter(LocalDate other) => compareTo(other) > 0;

  /// This date at [minutes] after midnight, as a local [DateTime] (for reminders).
  DateTime atMinutes(int minutes) =>
      DateTime(year, month, day, minutes ~/ 60, minutes % 60);

  @override
  int compareTo(LocalDate other) {
    if (year != other.year) return year.compareTo(other.year);
    if (month != other.month) return month.compareTo(other.month);
    return day.compareTo(other.day);
  }

  @override
  bool operator ==(Object other) =>
      other is LocalDate &&
      other.year == year &&
      other.month == month &&
      other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);

  /// `2026-11-26`.
  @override
  String toString() =>
      '${year.toString().padLeft(4, '0')}-${_two(month)}-${_two(day)}';

  String toJson() => toString();

  static String _two(int n) => n.toString().padLeft(2, '0');
}
