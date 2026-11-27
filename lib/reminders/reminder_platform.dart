import 'reminder_backend.dart';
import 'reminder_platform_io.dart'
    if (dart.library.js_interop) 'reminder_platform_web.dart'
    as platform;

/// This platform's reminders: flutter_local_notifications on Android, nothing elsewhere.
/// The conditional import keeps the plugin's Dart code out of the web build.
ReminderBackend platformReminderBackend() => platform.createReminderBackend();
