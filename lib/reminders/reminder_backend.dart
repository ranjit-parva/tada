import 'reminder_plan.dart';

/// The phone's side of reminders: it schedules and cancels the notifications.
///
/// Android uses flutter_local_notifications ([platformReminderBackend] in
/// reminder_platform.dart picks it); the web and tests have none ([NoReminderBackend]).
/// [ReminderSync] decides what to call.
abstract class ReminderBackend {
  const ReminderBackend();

  /// Gets ready. False when this platform can't remind; then nothing else is called.
  Future<bool> init();

  /// The ids of reminders scheduled and not yet shown, as far as the phone knows. A
  /// force-stop drops the alarms but not this list, so [ReminderSync] schedules again.
  Future<Set<int>> scheduledIds();

  /// The reminders showing in the notification shade: notification id to task id.
  Future<Map<int, String>> shownReminders();

  /// Schedules [reminder] at its time, replacing any with the same id.
  Future<void> schedule(Reminder reminder);

  /// Cancels reminder [id], taking it out of the notification shade if it's showing.
  Future<void> cancel(int id);

  /// Asks to show notifications (the Android 13+ dialog; older Androids just allow them).
  /// Whether they're allowed.
  Future<bool> requestPermission();

  /// Whether reminders need scheduling again because the phone changed since the last
  /// call (or [init]): a new time zone (due times are wall times), or exact alarms
  /// allowed or taken away in Settings.
  Future<bool> settingsChanged();
}

/// No reminders: the web (a browser tab can't wake up at a due time) and tests.
class NoReminderBackend extends ReminderBackend {
  const NoReminderBackend();

  @override
  Future<bool> init() async => false;

  @override
  Future<Set<int>> scheduledIds() async => const {};

  @override
  Future<Map<int, String>> shownReminders() async => const {};

  @override
  Future<void> schedule(Reminder reminder) async {}

  @override
  Future<void> cancel(int id) async {}

  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<bool> settingsChanged() async => false;
}
