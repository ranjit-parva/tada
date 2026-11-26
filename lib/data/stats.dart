import 'dart:math' as math;

import 'local_date.dart';
import 'models.dart';

/// Counts from the completion log, for the celebrations and a stats screen.
class Stats {
  const Stats({
    this.doneToday = 0,
    this.streakDays = 0,
    this.bestStreak = 0,
    this.totalDone = 0,
  });

  /// Works the stats out from every [Completion] as of [today].
  factory Stats.fromLog(Iterable<Completion> log, LocalDate today) {
    final days = <LocalDate>{};
    var total = 0;
    var doneToday = 0;
    for (final completion in log) {
      total++;
      if (completion.day == today) doneToday++;
      days.add(completion.day);
    }

    // The current run ends today, or yesterday while nothing is done yet today.
    var streak = 0;
    var day = days.contains(today) ? today : today.addDays(-1);
    while (days.contains(day)) {
      streak++;
      day = day.addDays(-1);
    }

    var best = 0;
    var run = 0;
    LocalDate? previous;
    for (final day in days.toList()..sort()) {
      run = previous != null && previous.addDays(1) == day ? run + 1 : 1;
      best = math.max(best, run);
      previous = day;
    }

    return Stats(
      doneToday: doneToday,
      streakDays: streak,
      bestStreak: math.max(best, streak),
      totalDone: total,
    );
  }

  /// Tasks finished today.
  final int doneToday;

  /// Days in a row with at least one finished task, ending today (or yesterday, while
  /// nothing is done yet today: the streak is still alive until midnight).
  final int streakDays;

  /// The longest run of such days ever.
  final int bestStreak;

  /// Every task ever finished (uncompleting takes one back).
  final int totalDone;

  @override
  bool operator ==(Object other) =>
      other is Stats &&
      other.doneToday == doneToday &&
      other.streakDays == streakDays &&
      other.bestStreak == bestStreak &&
      other.totalDone == totalDone;

  @override
  int get hashCode => Object.hash(doneToday, streakDays, bestStreak, totalDone);

  @override
  String toString() =>
      'Stats(today $doneToday, streak $streakDays, best $bestStreak, total $totalDone)';
}
