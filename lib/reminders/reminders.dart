import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/repository.dart';
import 'reminder_platform.dart';
import 'reminder_sync.dart';

/// Starts Tada's due-date reminders for [repository]: on Android a notification at each
/// task's due time, kept in step with every change; on the web, nothing.
///
/// Call it once from `main` after `runApp`. The first sync waits for the first frame, so
/// it never delays the app's start, and each return to the front syncs again (the clock
/// or the time zone may have moved meanwhile).
ReminderSync startReminders(TadaRepository repository) {
  final sync = ReminderSync(
    backend: platformReminderBackend(),
    prefs: const SharedReminderPrefs(),
  );
  WidgetsBinding.instance.addPostFrameCallback((_) {
    sync.start(repository);
    _lifecycle = AppLifecycleListener(onResume: sync.refresh);
  });
  return sync;
}

// Lives as long as the app.
// ignore: unused_element
AppLifecycleListener? _lifecycle;

/// Whether Tada has asked for the notification permission, in `shared_preferences` under
/// `reminders.askedPermission`.
class SharedReminderPrefs implements ReminderPrefs {
  const SharedReminderPrefs();

  static const _askedKey = 'reminders.askedPermission';

  @override
  Future<bool> askedPermission() async {
    try {
      return (await SharedPreferences.getInstance()).getBool(_askedKey) ??
          false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> setAskedPermission() async {
    try {
      await (await SharedPreferences.getInstance()).setBool(_askedKey, true);
    } catch (_) {
      // Not saved: at worst Tada asks once more, and Android stops showing the dialog
      // after the user has declined twice.
    }
  }
}
