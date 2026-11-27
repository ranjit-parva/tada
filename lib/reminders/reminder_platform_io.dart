import 'dart:io' show Platform;

import 'reminder_backend.dart';
import 'reminder_backend_android.dart';

/// Android gets real reminders. Other native platforms (macOS, iOS) would need their own
/// setup, and `flutter test` has no plugins, so they get none.
ReminderBackend createReminderBackend() =>
    Platform.isAndroid && !Platform.environment.containsKey('FLUTTER_TEST')
    ? AndroidReminderBackend()
    : const NoReminderBackend();
