import 'reminder_backend.dart';

/// The browser: no reminders (a tab can't wake up at a due time).
ReminderBackend createReminderBackend() => const NoReminderBackend();
