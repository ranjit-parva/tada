import 'dart:async';
import 'dart:developer' as developer;

import '../data/clock.dart';
import '../data/repository.dart';
import '../data/views.dart';
import 'reminder_backend.dart';
import 'reminder_plan.dart';

/// Remembers whether Tada has asked for the notification permission.
abstract class ReminderPrefs {
  Future<bool> askedPermission();
  Future<void> setAskedPermission();
}

/// [ReminderPrefs] in memory: for tests.
class MemoryReminderPrefs implements ReminderPrefs {
  bool asked = false;

  @override
  Future<bool> askedPermission() async => asked;

  @override
  Future<void> setAskedPermission() async => asked = true;
}

/// Keeps the phone's notifications in step with the tasks: one reminder for every open
/// task with a due time ahead ([planReminders]), at that time.
///
/// [start] schedules every reminder the tasks call for, even ones the phone says it has
/// (a force-stop drops alarms but not that list), and cancels leftovers. Then each change
/// to the repository is compared with what's scheduled: a new or moved time schedules, a
/// renamed task or list reschedules, a task that's done, deleted or no longer timed
/// cancels (also taking its notification out of the shade). Completing a repeating task
/// cancels its reminder and schedules the next occurrence's; Undo puts both back.
///
/// The first time a change adds a reminder it asks for the notification permission
/// (Android 13+), so the dialog comes when the user sets a time, never at launch.
///
/// Calls to the phone run one at a time, in order; a burst of changes is synced once, to
/// the latest data. Failures are logged and never reach the screens.
class ReminderSync {
  ReminderSync({
    required this.backend,
    ReminderPrefs? prefs,
    this.clock = const SystemClock(),
    this.limit = maxReminders,
  }) : prefs = prefs ?? MemoryReminderPrefs();

  final ReminderBackend backend;
  final ReminderPrefs prefs;
  final Clock clock;
  final int limit;

  TadaRepository? _repository;
  StreamSubscription<TadaData>? _subscription;
  bool _enabled = false;
  bool _asking = false;
  Future<void> _queue = Future.value();
  Future<void> _asked = Future.value();
  int _requests = 0;

  /// What is scheduled or showing now, by notification id. A reminder that has gone off
  /// stays while its task is open and unchanged, so finishing the task clears it from the
  /// shade.
  final Map<int, Reminder> _armed = {};

  /// The reminders scheduled or showing, by id (for tests).
  Map<int, Reminder> get armed => Map.unmodifiable(_armed);

  /// Whether this platform has reminders; known once [start]'s work is done.
  bool get enabled => _enabled;

  /// Completes when every sync asked for so far is done, and the permission dialog one
  /// of them opened is answered. (The dialog doesn't hold up later syncs.)
  Future<void> get idle async {
    await _queue;
    await _asked;
  }

  /// Starts following [repository]: schedules what its tasks call for now, then keeps up
  /// with every change.
  Future<void> start(TadaRepository repository) {
    assert(_repository == null, 'ReminderSync.start called twice');
    _repository = repository;
    _queue = _queue.then((_) => _guard('start', () => _start(repository)));
    return _queue;
  }

  /// Syncs again: when the app comes back to the front. The clock may have moved past
  /// some reminders; a new time zone, or exact alarms allowed or taken away in Settings,
  /// schedules everything again.
  Future<void> refresh() => _request(checkSettings: true);

  /// Stops following the repository. What's scheduled stays scheduled.
  void dispose() {
    _subscription?.cancel();
    _subscription = null;
    _enabled = false;
  }

  Future<void> _start(TadaRepository repository) async {
    _enabled = await backend.init();
    if (!_enabled) return;
    // Changes from now on queue up behind this first sync.
    _subscription = repository.changes.listen((_) => _request());
    final data = repository.data;
    final now = clock.now();
    final plan = _planFor(data, now);

    // Leftovers: scheduled for tasks that are gone, done or moved while Tada wasn't running.
    for (final id in await backend.scheduledIds()) {
      if (!plan.containsKey(id)) {
        await _call('cancel', () => backend.cancel(id));
      }
    }
    // Showing in the shade: keep those whose task is still open, clear the rest.
    for (final MapEntry(key: id, value: taskId)
        in (await backend.shownReminders()).entries) {
      if (plan.containsKey(id)) continue;
      final task = data.task(taskId);
      final at = task?.dueAt;
      if (task == null || task.done || at == null || task.dueTime == null) {
        await _call('cancel', () => backend.cancel(id));
      } else {
        _armed[id] = Reminder(
          id: id,
          taskId: taskId,
          at: at,
          title: reminderTitle(task),
          body: reminderBody(data.list(task.listId)),
        );
      }
    }
    for (final reminder in plan.values) {
      if (await _call('schedule', () => backend.schedule(reminder))) {
        _armed[reminder.id] = reminder;
      }
    }
  }

  Future<void> _request({bool checkSettings = false}) {
    final request = ++_requests;
    _queue = _queue.then((_) async {
      // A newer request will sync to newer data; a settings check always runs.
      if (!_enabled || (request != _requests && !checkSettings)) return;
      await _guard('sync', () async {
        final rearm = checkSettings && await backend.settingsChanged();
        await _sync(_repository!.data, rearm: rearm);
      });
    });
    return _queue;
  }

  Future<void> _sync(TadaData data, {bool rearm = false}) async {
    final now = clock.now();
    final plan = _planFor(data, now);
    var added = false;

    for (final id in _armed.keys.toList()) {
      if (plan.containsKey(id)) continue;
      final old = _armed[id]!;
      final task = data.task(old.taskId);
      final wentOff = !old.at.isAfter(now);
      final unchanged =
          task != null &&
          !task.done &&
          task.dueTime != null &&
          task.dueAt == old.at;
      // It went off and its task is as it was: leave it in the shade.
      if (wentOff && unchanged) continue;
      if (await _call('cancel', () => backend.cancel(id))) _armed.remove(id);
    }

    for (final reminder in plan.values) {
      final old = _armed[reminder.id];
      if (old == reminder && !rearm) continue;
      if (old == null || old.at != reminder.at) added = true;
      if (await _call('schedule', () => backend.schedule(reminder))) {
        _armed[reminder.id] = reminder;
      }
    }

    if (added && !_asking) _asked = _askPermissionOnce();
  }

  Map<int, Reminder> _planFor(TadaData data, DateTime now) => {
    for (final reminder in planReminders(data, now: now, limit: limit))
      reminder.id: reminder,
  };

  Future<void> _askPermissionOnce() async {
    if (_asking) return;
    _asking = true;
    try {
      if (await prefs.askedPermission()) return;
      await prefs.setAskedPermission();
      await backend.requestPermission();
    } catch (error, stack) {
      developer.log(
        'Asking for the notification permission failed',
        name: 'tada.reminders',
        error: error,
        stackTrace: stack,
      );
    } finally {
      _asking = false;
    }
  }

  Future<void> _guard(String what, Future<void> Function() work) async {
    await _call(what, work);
  }

  /// Runs one call to the phone; logs a failure and says whether it worked, so the next
  /// sync tries again.
  Future<bool> _call(String what, Future<void> Function() work) async {
    try {
      await work();
      return true;
    } catch (error, stack) {
      developer.log(
        'Reminders: $what failed',
        name: 'tada.reminders',
        error: error,
        stackTrace: stack,
      );
      return false;
    }
  }
}
