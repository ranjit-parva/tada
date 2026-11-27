import 'package:flutter_test/flutter_test.dart';
import 'package:tada/data/clock.dart';
import 'package:tada/data/local_date.dart';
import 'package:tada/data/models.dart';
import 'package:tada/data/quick_add.dart';
import 'package:tada/data/repository.dart';
import 'package:tada/reminders/reminder_backend.dart';
import 'package:tada/reminders/reminder_plan.dart';
import 'package:tada/reminders/reminder_sync.dart';

/// A phone that records what Tada asks of it.
class FakeBackend extends ReminderBackend {
  FakeBackend({this.available = true});

  final bool available;

  /// Scheduled and not yet shown, by id.
  final Map<int, Reminder> scheduled = {};

  /// In the notification shade: id to task id.
  final Map<int, String> shown = {};

  final List<String> calls = [];
  int permissionRequests = 0;
  bool zoneMoved = false;

  @override
  Future<bool> init() async {
    calls.add('init');
    return available;
  }

  @override
  Future<Set<int>> scheduledIds() async => scheduled.keys.toSet();

  @override
  Future<Map<int, String>> shownReminders() async => Map.of(shown);

  @override
  Future<void> schedule(Reminder reminder) async {
    calls.add('schedule ${reminder.title} ${reminder.at}');
    scheduled[reminder.id] = reminder;
  }

  @override
  Future<void> cancel(int id) async {
    calls.add('cancel $id');
    scheduled.remove(id);
    shown.remove(id);
  }

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return true;
  }

  @override
  Future<bool> settingsChanged() async {
    final moved = zoneMoved;
    zoneMoved = false;
    return moved;
  }

  /// The alarm for [id] goes off: the notification moves to the shade.
  void fire(int id) => shown[id] = scheduled.remove(id)!.taskId;

  /// Titles scheduled now, soonest first.
  List<String> get titles {
    final reminders = scheduled.values.toList()
      ..sort((a, b) => a.at.compareTo(b.at));
    return [for (final r in reminders) r.title];
  }
}

void main() {
  late FakeClock clock;
  late TadaRepository repo;
  late FakeBackend phone;
  late MemoryReminderPrefs prefs;
  late ReminderSync sync;
  late TaskList list;

  const today = LocalDate(2026, 11, 26); // a Thursday
  const tomorrow = LocalDate(2026, 11, 27);

  setUp(() {
    clock = FakeClock(DateTime(2026, 11, 26, 10, 30));
    repo = TadaRepository.inMemory(clock: clock, seed: false);
    list = repo.data.lists.single;
    phone = FakeBackend();
    prefs = MemoryReminderPrefs();
    sync = ReminderSync(backend: phone, prefs: prefs, clock: clock);
  });

  tearDown(() => sync.dispose());

  Task timed(
    String title,
    LocalDate date,
    int hour, {
    Repeat repeat = Repeat.none,
  }) => repo.addTask(
    listId: list.id,
    title: title,
    dueDate: date,
    dueTime: hour * 60,
    repeat: repeat,
  );

  Future<void> settle() => sync.idle;

  group('start', () {
    test(
      'schedules every timed task ahead, and never asks for permission',
      () async {
        timed('Call mom', today, 17);
        timed('Dentist', tomorrow, 9);
        repo.addTask(listId: list.id, title: 'Untimed', dueDate: today);
        await sync.start(repo);
        expect(phone.titles, ['⏰ Call mom', '⏰ Dentist']);
        expect(phone.permissionRequests, 0);
        expect(sync.enabled, isTrue);
      },
    );

    test('schedules again what the phone already lists (a force-stop drops alarms)', () async {
      final task = timed('Call mom', today, 17);
      final id = reminderIdFor(task.id);
      phone.scheduled[id] = planReminders(repo.data, now: clock.now()).single;
      await sync.start(repo);
      expect(
        phone.calls,
        contains('schedule ⏰ Call mom ${DateTime(2026, 11, 26, 17)}'),
      );
    });

    test(
      'cancels leftovers for tasks that went away while Tada was closed',
      () async {
        phone.scheduled[42] = Reminder(
          id: 42,
          taskId: 'gone',
          at: DateTime(2026, 11, 27, 9),
          title: '⏰ Gone',
          body: 'My Tasks',
        );
        await sync.start(repo);
        expect(phone.calls, contains('cancel 42'));
        expect(phone.scheduled, isEmpty);
      },
    );

    test(
      'clears shown reminders of finished tasks, keeps those of open ones',
      () async {
        final open = timed('Open', today, 9); // went off at 9:00
        final done = timed('Done', today, 10);
        repo.complete(done.id);
        phone.shown[reminderIdFor(open.id)] = open.id;
        phone.shown[reminderIdFor(done.id)] = done.id;
        await sync.start(repo);
        expect(phone.shown.keys, [reminderIdFor(open.id)]);
        // Finishing the open one later takes it out of the shade.
        repo.complete(open.id);
        await settle();
        expect(phone.shown, isEmpty);
      },
    );

    test('on the web (no backend) nothing is ever called again', () async {
      final web = FakeBackend(available: false);
      final webSync = ReminderSync(backend: web, clock: clock);
      await webSync.start(repo);
      timed('Call mom', today, 17);
      await webSync.idle;
      expect(web.calls, ['init']);
      expect(webSync.enabled, isFalse);
      webSync.dispose();
    });
  });

  group('changes', () {
    setUp(() => sync.start(repo));

    test('adding a timed task schedules it; the first one asks for permission, once', () async {
      await settle();
      timed('Call mom', today, 17);
      await settle();
      expect(phone.titles, ['⏰ Call mom']);
      expect(phone.permissionRequests, 1);
      timed('Dentist', tomorrow, 9);
      await settle();
      expect(phone.titles, ['⏰ Call mom', '⏰ Dentist']);
      expect(phone.permissionRequests, 1);
    });

    test('a task without a time neither schedules nor asks', () async {
      repo.addTask(listId: list.id, title: 'Someday');
      repo.addTask(listId: list.id, title: 'Today', dueDate: today);
      await settle();
      expect(phone.scheduled, isEmpty);
      expect(phone.permissionRequests, 0);
    });

    test(
      'if Tada asked before (an earlier run), it does not ask again',
      () async {
        prefs.asked = true;
        timed('Call mom', today, 17);
        await settle();
        expect(phone.permissionRequests, 0);
        expect(phone.titles, ['⏰ Call mom']);
      },
    );

    test('quick add with a time schedules it', () async {
      final parser = QuickAddParser(clock: clock, lists: repo.data.lists);
      repo.addQuickAdd(
        parser.parse('water plants tomorrow 9am'),
        listId: list.id,
      );
      await settle();
      expect(phone.titles, ['⏰ water plants']);
      expect(phone.scheduled.values.single.at, DateTime(2026, 11, 27, 9));
    });

    test(
      'moving the time reschedules the same notification; clearing it cancels',
      () async {
        final task = timed('Call mom', today, 17);
        await settle();
        final id = reminderIdFor(task.id);
        repo.updateTask(task.copyWith(dueTime: 18 * 60));
        await settle();
        expect(phone.scheduled[id]!.at, DateTime(2026, 11, 26, 18));
        repo.updateTask(repo.data.task(task.id)!.copyWith(clearDueTime: true));
        await settle();
        expect(phone.scheduled, isEmpty);
        expect(phone.calls.last, 'cancel $id');
      },
    );

    test('renaming the task or its list updates the notification', () async {
      final task = timed('Call mom', today, 17);
      await settle();
      repo.updateTask(task.copyWith(title: 'Call mum'));
      repo.updateList(list.id, name: 'Family', emoji: '👪');
      await settle();
      final reminder = phone.scheduled[reminderIdFor(task.id)]!;
      expect(reminder.title, '⏰ Call mum');
      expect(reminder.body, '👪 Family');
    });

    test('completing cancels; unticking schedules it again', () async {
      final task = timed('Call mom', today, 17);
      await settle();
      repo.complete(task.id);
      await settle();
      expect(phone.scheduled, isEmpty);
      repo.uncomplete(task.id);
      await settle();
      expect(phone.titles, ['⏰ Call mom']);
    });

    test(
      'completing a repeat schedules the next occurrence; Undo swaps them back',
      () async {
        final task = timed('Vitamins', today, 20, repeat: Repeat.daily);
        await settle();
        final next = repo.complete(task.id)!.next!;
        await settle();
        expect(phone.scheduled.values.single.taskId, next.id);
        expect(phone.scheduled.values.single.at, DateTime(2026, 11, 27, 20));
        repo.uncomplete(task.id);
        await settle();
        expect(phone.scheduled.values.single.taskId, task.id);
        expect(phone.scheduled.values.single.at, DateTime(2026, 11, 26, 20));
      },
    );

    test('deleting cancels; restoring schedules again', () async {
      final task = timed('Call mom', today, 17);
      await settle();
      final removed = repo.deleteTask(task.id);
      await settle();
      expect(phone.scheduled, isEmpty);
      repo.restore(removed);
      await settle();
      expect(phone.titles, ['⏰ Call mom']);
    });

    test(
      'deleting a list cancels its tasks; restoring brings them back',
      () async {
        final errands = repo.createList('Errands', emoji: '🚗');
        repo.addTask(
          listId: errands.id,
          title: 'Post office',
          dueDate: tomorrow,
          dueTime: 600,
        );
        timed('Call mom', today, 17);
        await settle();
        expect(phone.scheduled, hasLength(2));
        final removed = repo.deleteList(errands.id);
        await settle();
        expect(phone.titles, ['⏰ Call mom']);
        repo.restore(removed);
        await settle();
        expect(phone.titles, ['⏰ Call mom', '⏰ Post office']);
      },
    );

    test('moving a task to another list updates the list name', () async {
      final task = timed('Call mom', today, 17);
      final family = repo.createList('Family', emoji: '👪');
      await settle();
      repo.moveTask(task.id, family.id);
      await settle();
      expect(phone.scheduled.values.single.body, '👪 Family');
    });

    test(
      'a reminder that went off stays in the shade until its task is done',
      () async {
        final task = timed('Call mom', today, 11);
        await settle();
        final id = reminderIdFor(task.id);
        clock.time = DateTime(2026, 11, 26, 11, 1);
        phone.fire(id);
        timed('Something else', tomorrow, 9); // any change syncs
        await settle();
        expect(phone.shown, {id: task.id});
        expect(phone.calls, isNot(contains('cancel $id')));
        repo.complete(task.id);
        await settle();
        expect(phone.shown, isEmpty);
      },
    );

    test(
      'a burst of changes ends with exactly what the tasks call for',
      () async {
        final tasks = [
          for (var i = 0; i < 10; i++) timed('Task $i', tomorrow, 8 + i),
        ];
        for (final task in tasks.take(4)) {
          repo.complete(task.id);
        }
        repo.deleteTask(tasks[4].id);
        await settle();
        final want = planReminders(repo.data, now: clock.now());
        expect(phone.scheduled.values.toSet(), want.toSet());
        expect(sync.armed.values.toSet(), want.toSet());
      },
    );

    test('back in front: a new time zone or exact-alarm setting schedules all again', () async {
      timed('Call mom', today, 17);
      await settle();
      phone.calls.clear();
      await sync.refresh();
      expect(phone.calls, isEmpty); // same zone, nothing changed
      phone.zoneMoved = true;
      await sync.refresh();
      expect(phone.calls, [
        'schedule ⏰ Call mom ${DateTime(2026, 11, 26, 17)}',
      ]);
    });
  });

  test(
    'a failing schedule is logged, and tried again on the next sync',
    () async {
      final flaky = _FlakyBackend();
      final flakySync = ReminderSync(backend: flaky, clock: clock);
      await flakySync.start(repo);
      timed('Call mom', today, 17);
      await flakySync.idle;
      expect(flaky.scheduled, isEmpty);
      flaky.failing = false;
      timed('Dentist', tomorrow, 9);
      await flakySync.idle;
      expect(flaky.titles, ['⏰ Call mom', '⏰ Dentist']);
      flakySync.dispose();
    },
  );
}

class _FlakyBackend extends FakeBackend {
  bool failing = true;

  @override
  Future<void> schedule(Reminder reminder) async {
    if (failing) throw StateError('no alarms today');
    return super.schedule(reminder);
  }
}
