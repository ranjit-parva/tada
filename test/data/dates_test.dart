import 'package:flutter_test/flutter_test.dart';
import 'package:tada/data/local_date.dart';
import 'package:tada/data/models.dart';
import 'package:tada/data/repeats.dart';
import 'package:tada/data/stats.dart';

LocalDate d(String text) => LocalDate.parse(text);

void main() {
  group('LocalDate', () {
    test('parses, prints and compares', () {
      expect(d('2026-11-26'), const LocalDate(2026, 11, 26));
      expect(d('2026-11-26').toString(), '2026-11-26');
      expect(d('2026-11-26').weekday, DateTime.thursday);
      expect(d('2026-11-26').isBefore(d('2026-12-01')), isTrue);
      expect(d('2026-12-01').daysUntil(d('2026-11-26')), -5);
      expect(() => LocalDate.parse('2026-02-30'), throwsFormatException);
      expect(LocalDate.tryCreate(2028, 2, 29), isNotNull);
      expect(LocalDate.tryCreate(2027, 2, 29), isNull);
    });

    test('adds days across months, years and daylight-saving changes', () {
      expect(d('2026-12-31').addDays(1), d('2027-01-01'));
      expect(d('2026-03-28').addDays(2), d('2026-03-30')); // DST in Europe
      expect(d('2026-11-01').addDays(-1), d('2026-10-31'));
    });

    test('adds months and years, clamping to the month end', () {
      expect(d('2026-01-31').addMonths(1), d('2026-02-28'));
      expect(d('2028-01-31').addMonths(1), d('2028-02-29'));
      expect(d('2026-12-15').addMonths(2), d('2027-02-15'));
      expect(d('2028-02-29').addYears(1), d('2029-02-28'));
      expect(d('2028-02-29').addYears(4), d('2032-02-29'));
    });
  });

  group('nextDueDate', () {
    final today = d('2026-11-26'); // a Thursday

    LocalDate next(Repeat repeat, String? due, {String? anchor}) => nextDueDate(
      repeat: repeat,
      today: today,
      due: due == null ? null : d(due),
      anchor: anchor == null ? null : d(anchor),
    );

    test('adds one interval to a date due today', () {
      expect(next(Repeat.daily, '2026-11-26'), d('2026-11-27'));
      expect(next(Repeat.weekly, '2026-11-26'), d('2026-12-03'));
      expect(next(Repeat.monthly, '2026-11-26'), d('2026-12-26'));
      expect(next(Repeat.yearly, '2026-11-26'), d('2027-11-26'));
    });

    test('rolls an overdue date forward until it is after today', () {
      expect(next(Repeat.daily, '2026-11-01'), d('2026-11-27'));
      expect(next(Repeat.weekly, '2026-11-02'), d('2026-11-30')); // stays Monday
      expect(next(Repeat.monthly, '2026-08-26'), d('2026-12-26'));
      expect(next(Repeat.yearly, '2020-03-01'), d('2027-03-01'));
      expect(next(Repeat.daily, '2020-01-01'), d('2026-11-27'));
    });

    test('a date in the future moves one interval from that date', () {
      expect(next(Repeat.weekly, '2026-11-30'), d('2026-12-07'));
      expect(next(Repeat.monthly, '2027-01-15'), d('2027-02-15'));
    });

    test('no due date starts from today', () {
      expect(next(Repeat.daily, null), d('2026-11-27'));
      expect(next(Repeat.weekly, null), d('2026-12-03'));
      expect(next(Repeat.monthly, null), d('2026-12-26'));
    });

    test('monthly keeps the day, clamped to the month end', () {
      final t = d('2027-01-31');
      LocalDate step(String due) => nextDueDate(
        repeat: Repeat.monthly,
        today: t,
        due: d(due),
        anchor: d('2027-01-31'),
      );
      expect(step('2027-01-31'), d('2027-02-28'));
      // Completed on 28 February: back to the 31st in March.
      expect(
        nextDueDate(
          repeat: Repeat.monthly,
          today: d('2027-02-28'),
          due: d('2027-02-28'),
          anchor: d('2027-01-31'),
        ),
        d('2027-03-31'),
      );
      expect(
        nextDueDate(
          repeat: Repeat.monthly,
          today: d('2027-03-31'),
          due: d('2027-03-31'),
          anchor: d('2027-01-31'),
        ),
        d('2027-04-30'),
      );
    });

    test('yearly on 29 February comes back in leap years', () {
      expect(
        nextDueDate(
          repeat: Repeat.yearly,
          today: d('2028-02-29'),
          due: d('2028-02-29'),
          anchor: d('2028-02-29'),
        ),
        d('2029-02-28'),
      );
      expect(
        nextDueDate(
          repeat: Repeat.yearly,
          today: d('2031-02-28'),
          due: d('2031-02-28'),
          anchor: d('2028-02-29'),
        ),
        d('2032-02-29'),
      );
    });

    test('refuses a task that does not repeat', () {
      expect(() => next(Repeat.none, '2026-11-26'), throwsArgumentError);
    });
  });

  group('Stats', () {
    final today = d('2026-11-26');
    var n = 0;
    Completion done(String day) => Completion(
      id: 'c${n++}',
      taskId: 't$n',
      listId: 'l',
      at: DateTime(2026, 1, 1),
      day: d(day),
    );

    test('is all zero with no log', () {
      expect(Stats.fromLog(const [], today), const Stats());
    });

    test('counts today, the streak, the best streak and the total', () {
      final stats = Stats.fromLog([
        done('2026-11-20'),
        done('2026-11-21'),
        done('2026-11-22'),
        done('2026-11-23'),
        done('2026-11-25'),
        done('2026-11-26'),
        done('2026-11-26'),
      ], today);
      expect(stats.doneToday, 2);
      expect(stats.streakDays, 2); // the 25th and the 26th
      expect(stats.bestStreak, 4); // the 20th to the 23rd
      expect(stats.totalDone, 7);
    });

    test('a streak ending yesterday is still alive today', () {
      final stats = Stats.fromLog([
        done('2026-11-24'),
        done('2026-11-25'),
      ], today);
      expect(stats.doneToday, 0);
      expect(stats.streakDays, 2);
    });

    test('a gap of a whole day ends the streak', () {
      final stats = Stats.fromLog([
        done('2026-11-23'),
        done('2026-11-24'),
      ], today);
      expect(stats.streakDays, 0);
      expect(stats.bestStreak, 2);
    });

    test('a streak crosses months and years', () {
      final stats = Stats.fromLog([
        done('2026-12-31'),
        done('2027-01-01'),
      ], d('2027-01-01'));
      expect(stats.streakDays, 2);
    });
  });

  group('JSON', () {
    test('a task survives a round trip', () {
      final task = Task(
        id: 't1',
        listId: 'l1',
        title: 'Call mom 📞',
        notes: 'about Sunday',
        dueDate: d('2026-11-27'),
        dueTime: 17 * 60,
        repeat: Repeat.weekly,
        repeatAnchor: d('2026-11-20'),
        done: true,
        doneAt: DateTime(2026, 11, 26, 9, 15),
        order: -2,
        createdAt: DateTime(2026, 11, 20, 8),
        updatedAt: DateTime(2026, 11, 26, 9, 15),
      );
      expect(Task.fromJson(task.toJson()), task);
      expect(task.toJson()['v'], schemaVersion);
    });

    test('a list and a completion survive a round trip', () {
      final list = TaskList(
        id: 'l1',
        name: 'Groceries',
        emoji: '🛒',
        color: ListColor.green,
        order: 3,
        createdAt: DateTime(2026, 11, 1),
      );
      expect(TaskList.fromJson(list.toJson()), list);
      final entry = Completion(
        id: 'c1',
        taskId: 't1',
        listId: 'l1',
        at: DateTime(2026, 11, 26, 23, 59),
        day: d('2026-11-26'),
        nextTaskId: 't2',
      );
      expect(Completion.fromJson(entry.toJson()), entry);
    });

    test('reads old or partial records with defaults', () {
      final task = Task.fromJson({
        'id': 't1',
        'listId': 'l1',
        'title': 'Old',
        'dueTime': 600, // no date: the time is dropped
        'repeat': 'fortnightly',
        'createdAt': '2026-01-01T00:00:00.000Z',
      });
      expect(task.dueTime, isNull);
      expect(task.repeat, Repeat.none);
      expect(task.done, isFalse);
      expect(task.updatedAt, task.createdAt);
      expect(ListColor.fromName('plaid'), ListColor.violet);
    });

    test('copyWith clears nullable fields only when asked', () {
      final task = Task(
        id: 't',
        listId: 'l',
        title: 'x',
        dueDate: d('2026-11-27'),
        dueTime: 60,
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );
      expect(task.copyWith(title: 'y').dueTime, 60);
      expect(task.copyWith(clearDueTime: true).dueTime, isNull);
      final undated = task.copyWith(clearDueDate: true);
      expect(undated.dueDate, isNull);
      expect(undated.dueTime, isNull);
    });
  });
}
