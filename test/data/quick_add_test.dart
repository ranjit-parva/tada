import 'package:flutter_test/flutter_test.dart';
import 'package:tada/data/clock.dart';
import 'package:tada/data/local_date.dart';
import 'package:tada/data/models.dart';
import 'package:tada/data/quick_add.dart';

/// One case: what's typed, and what should come out.
class Case {
  const Case(
    this.text,
    this.title, {
    this.date,
    this.time,
    this.repeat = Repeat.none,
    this.list,
  });

  final String text;
  final String title;
  final String? date;
  final String? time; // HH:MM
  final Repeat repeat;
  final String? list;
}

// "Now" is Thursday 26 November 2026, 10:30.
const cases = <Case>[
  // The examples from the brief and the starter task.
  Case('Call mom fri 5pm', 'Call mom', date: '2026-11-27', time: '17:00'),
  Case('water plants tomorrow 9am', 'water plants', date: '2026-11-27', time: '09:00'),
  Case('Read Friday Night Lights', 'Read Friday Night Lights'),
  Case('Watch Friday Night Lights on friday', 'Watch Friday Night Lights', date: '2026-11-27'),

  // Relative days.
  Case('Buy milk today', 'Buy milk', date: '2026-11-26'),
  Case('Pay rent tonight', 'Pay rent', date: '2026-11-26', time: '20:00'),
  Case('Dentist tomorrow', 'Dentist', date: '2026-11-27'),
  Case('Dentist tmrw', 'Dentist', date: '2026-11-27'),
  Case('Dentist tmr', 'Dentist', date: '2026-11-27'),
  Case('Tomorrow buy bread', 'buy bread', date: '2026-11-27'),
  Case('tomorrow 9am water plants', 'water plants', date: '2026-11-27', time: '09:00'),
  Case('Tomorrow: dentist', 'dentist', date: '2026-11-27'),

  // Weekdays.
  Case('Gym mon', 'Gym', date: '2026-11-30'),
  Case('Gym Monday', 'Gym', date: '2026-11-30'),
  Case('Call dad thu', 'Call dad', date: '2026-11-26'), // today is Thursday
  Case('Call dad this thursday', 'Call dad', date: '2026-11-26'),
  Case('Call dad next thursday', 'Call dad', date: '2026-12-03'),
  Case('Plan trip next fri', 'Plan trip', date: '2026-12-04'),
  Case('Doctor next wed at 9:15am', 'Doctor', date: '2026-12-02', time: '09:15'),
  Case('Coffee with Ann tmrw @ 3', 'Coffee with Ann', date: '2026-11-27', time: '15:00'),
  Case('Report due tues', 'Report', date: '2026-12-01'),
  Case('Review goals next week', 'Review goals', date: '2026-11-30'),
  Case('Clean up this weekend', 'Clean up', date: '2026-11-28'),
  Case('Book flights next month', 'Book flights', date: '2026-12-01'),

  // In N days / weeks / months.
  Case('Renew passport in 3 days', 'Renew passport', date: '2026-11-29'),
  Case('Dentist in 2 weeks', 'Dentist', date: '2026-12-10'),
  Case('Follow up in a week', 'Follow up', date: '2026-12-03'),
  Case('Renew lease in 2 months', 'Renew lease', date: '2027-01-26'),

  // Calendar dates.
  Case('Pay rent on the 5th', 'Pay rent', date: '2026-12-05'),
  Case('Pay rent on the 26th', 'Pay rent', date: '2026-11-26'),
  Case('Pay bills by the 15th', 'Pay bills', date: '2026-12-15'),
  Case('Pay rent on 1st', 'Pay rent', date: '2026-12-01'),
  Case('Watch the 5th element', 'Watch the 5th element'),
  Case('Party dec 5', 'Party', date: '2026-12-05'),
  Case('Party 5 dec', 'Party', date: '2026-12-05'),
  Case('Party December 5th', 'Party', date: '2026-12-05'),
  Case('Party 5th of december', 'Party', date: '2026-12-05'),
  Case('Party on the 5th of December', 'Party', date: '2026-12-05'),
  Case('Flight 12/5', 'Flight', date: '2026-12-05'),
  Case('Flight 1/15', 'Flight', date: '2027-01-15'), // passed this year
  Case('Flight dec 5 2027', 'Flight', date: '2027-12-05'),
  Case('Taxes 4/15/2027', 'Taxes', date: '2027-04-15'),
  Case('Taxes 13/45', 'Taxes 13/45'), // not a date
  Case('Thing feb 30', 'Thing feb 30'), // no such day

  // Times.
  Case('Meet Sam at 5', 'Meet Sam', date: '2026-11-26', time: '17:00'),
  Case('Breakfast at 8', 'Breakfast', date: '2026-11-27', time: '08:00'), // 8am passed
  Case('Call 5:30 pm', 'Call', date: '2026-11-26', time: '17:30'),
  Case('Call 5:30pm', 'Call', date: '2026-11-26', time: '17:30'),
  Case('Standup 17:30', 'Standup', date: '2026-11-26', time: '17:30'),
  Case('Wake up 05:30', 'Wake up', date: '2026-11-27', time: '05:30'),
  Case('Lunch at noon', 'Lunch', date: '2026-11-26', time: '12:00'),
  Case('Lunch with Sam on Friday at noon', 'Lunch with Sam', date: '2026-11-27', time: '12:00'),
  Case('Call mom fri at 5:30', 'Call mom', date: '2026-11-27', time: '17:30'),
  Case('Snack 12am', 'Snack', date: '2026-11-27', time: '00:00'),
  Case('Dinner 7 p.m.', 'Dinner', date: '2026-11-26', time: '19:00'),
  Case('Yoga tomorrow morning', 'Yoga', date: '2026-11-27', time: '09:00'),
  Case('Call bank this afternoon', 'Call bank', date: '2026-11-26', time: '14:00'),
  Case('Read in the evening', 'Read', date: '2026-11-26', time: '18:00'),
  Case('Movie fri night', 'Movie', date: '2026-11-27', time: '20:00'),
  Case('Bins out tonight at 10', 'Bins out', date: '2026-11-26', time: '22:00'),
  Case('Party fri evening at 7', 'Party', date: '2026-11-27', time: '19:00'),

  // Repeats.
  Case('Water plants daily', 'Water plants', date: '2026-11-26', repeat: Repeat.daily),
  Case('Water plants every day at 9am', 'Water plants',
      date: '2026-11-27', time: '09:00', repeat: Repeat.daily),
  Case('Standup weekly', 'Standup', date: '2026-11-26', repeat: Repeat.weekly),
  Case('Gym every monday 7am', 'Gym', date: '2026-11-30', time: '07:00', repeat: Repeat.weekly),
  Case('Review every Tue 10am', 'Review', date: '2026-12-01', time: '10:00', repeat: Repeat.weekly),
  Case('Pay rent monthly', 'Pay rent', date: '2026-11-26', repeat: Repeat.monthly),
  Case('Pay rent every month on the 1st', 'Pay rent', date: '2026-12-01', repeat: Repeat.monthly),
  Case('Mum birthday yearly dec 5', 'Mum birthday', date: '2026-12-05', repeat: Repeat.yearly),
  Case('Renew domain every year', 'Renew domain', date: '2026-11-26', repeat: Repeat.yearly),
  Case('Journal every evening', 'Journal', date: '2026-11-26', time: '18:00', repeat: Repeat.daily),

  // Lists.
  Case('Buy eggs #groceries', 'Buy eggs', list: 'Groceries'),
  Case('Buy eggs #GROCERIES tomorrow', 'Buy eggs', date: '2026-11-27', list: 'Groceries'),
  Case('Buy eggs tomorrow #groc', 'Buy eggs', date: '2026-11-27', list: 'Groceries'),
  Case('#work finish slides fri', 'finish slides', date: '2026-11-27', list: 'Work stuff'),
  Case('Fix bug #1 priority', 'Fix bug #1 priority'), // matches no list
  Case('Pack #my-tasks', 'Pack', list: 'My Tasks'),

  // Conservative: these stay as typed.
  Case('Plan a lovely evening', 'Plan a lovely evening'),
  Case('Movie night', 'Movie night'),
  Case('Enjoy the sun', 'Enjoy the sun'),
  Case('Call mom 5', 'Call mom 5'),
  Case('Buy 3 apples', 'Buy 3 apples'),
  Case('Next steps', 'Next steps'),
  Case('Friday Night Lights season 2', 'Friday Night Lights season 2'),
  Case('Write good morning message', 'Write good morning message'),
  Case('Thank God it\'s Friday tomorrow', 'Thank God it\'s Friday', date: '2026-11-27'),
  Case('Read "Friday" tomorrow', 'Read "Friday"', date: '2026-11-27'),
  Case('Finish today\'s report', 'Finish today\'s report'),
  Case('tomorrow', 'tomorrow'), // nothing left for a title
  Case('every monday', 'every monday'),
  Case('Call mom, tomorrow.', 'Call mom', date: '2026-11-27'),
  Case('Gift (fri)', 'Gift', date: '2026-11-27'),
];

void main() {
  final clock = FakeClock(DateTime(2026, 11, 26, 10, 30));
  final lists = [
    TaskList(id: 'mine', name: 'My Tasks', createdAt: DateTime(2026)),
    TaskList(id: 'groceries', name: 'Groceries', createdAt: DateTime(2026)),
    TaskList(id: 'work', name: 'Work stuff', createdAt: DateTime(2026)),
    TaskList(id: 'wellness', name: 'Wellness', createdAt: DateTime(2026)),
  ];
  final parser = QuickAddParser(clock: clock, lists: lists);

  test('has at least 40 cases', () => expect(cases.length, greaterThan(40)));

  for (final c in cases) {
    test(c.text, () {
      final parsed = parser.parse(c.text);
      final time = parsed.dueTime == null ? null : formatMinutes(parsed.dueTime!);
      expect(
        (
          parsed.title,
          parsed.dueDate?.toString(),
          time,
          parsed.repeat,
          parsed.list?.name,
        ),
        (c.title, c.date, c.time, c.repeat, c.list),
      );
    });
  }

  group('matches', () {
    List<(QuickAddKind, String)> spans(String text) => [
      for (final m in parser.parse(text).matches)
        (m.kind, text.substring(m.start, m.end)),
    ];

    test('mark each understood phrase, in order', () {
      expect(spans('Call mom fri 5pm'), [
        (QuickAddKind.date, 'fri'),
        (QuickAddKind.time, '5pm'),
      ]);
    });

    test('include the little words that go with them', () {
      expect(spans('Lunch with Sam on Friday at noon'), [
        (QuickAddKind.date, 'on Friday'),
        (QuickAddKind.time, 'at noon'),
      ]);
    });

    test('mark lists and repeats, and leave out punctuation', () {
      expect(spans('Gym every monday, 7am #wellness!'), [
        (QuickAddKind.repeat, 'every monday'),
        (QuickAddKind.time, '7am'),
        (QuickAddKind.list, '#wellness'),
      ]);
      expect(spans('Tomorrow: dentist'), [(QuickAddKind.date, 'Tomorrow')]);
    });

    test('are empty when nothing is understood', () {
      final parsed = parser.parse('Read Friday Night Lights');
      expect(parsed.matches, isEmpty);
      expect(parsed.understoodAnything, isFalse);
    });
  });

  test('a time later today stays today, a passed one moves to tomorrow', () {
    final evening = QuickAddParser(clock: FakeClock(DateTime(2026, 11, 26, 18)));
    expect(evening.parse('Call at 5').dueDate, const LocalDate(2026, 11, 27));
    expect(evening.parse('Call at 7pm').dueDate, const LocalDate(2026, 11, 26));
  });
}
