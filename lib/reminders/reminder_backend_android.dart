import 'dart:developer' as developer;
import 'dart:ui' show Color;

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'reminder_backend.dart';
import 'reminder_plan.dart';

/// Reminders on Android, through flutter_local_notifications: each one an alarm that
/// posts a notification on the "Reminders" channel; tapping it opens Tada.
///
/// Exact alarms, which the manifest's USE_EXACT_ALARM grants from Android 13 on (and
/// SCHEDULE_EXACT_ALARM on Android 12); if they're ever refused, inexact ones, which
/// Android may deliver up to an hour late. The plugin's receivers (AndroidManifest.xml)
/// post them and schedule them again after a reboot or an app update.
class AndroidReminderBackend extends ReminderBackend {
  AndroidReminderBackend();

  /// The status-bar icon, `res/drawable/ic_stat_tada.xml` (kept by `res/raw/keep.xml`).
  static const String icon = 'ic_stat_tada';

  static const AndroidNotificationChannel channel = AndroidNotificationChannel(
    'reminders',
    'Reminders',
    description: 'When a task with a time is due',
    importance: Importance.high,
  );

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  String? _zone;
  bool? _exact;

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  @override
  Future<bool> init() async {
    tzdata.initializeTimeZones();
    final ready = await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings(icon),
      ),
    );
    await _android?.createNotificationChannel(channel);
    await settingsChanged();
    return ready ?? false;
  }

  @override
  Future<bool> settingsChanged() async {
    final zone = await _zoneChanged();
    final exact = await _canExact();
    final exactChanged = _exact != null && exact != _exact;
    _exact = exact;
    return zone || exactChanged;
  }

  Future<bool> _canExact() async =>
      await _android?.canScheduleExactNotifications() ?? false;

  Future<bool> _zoneChanged() async {
    String name;
    try {
      name = (await FlutterTimezone.getLocalTimezone()).identifier;
    } catch (error) {
      developer.log(
        'No time zone; using UTC',
        name: 'tada.reminders',
        error: error,
      );
      name = 'UTC';
    }
    if (name == _zone) return false;
    try {
      tz.setLocalLocation(tz.getLocation(name));
    } catch (error) {
      developer.log(
        'Unknown time zone $name',
        name: 'tada.reminders',
        error: error,
      );
      tz.setLocalLocation(tz.UTC);
    }
    final changed = _zone != null;
    _zone = name;
    return changed;
  }

  @override
  Future<Set<int>> scheduledIds() async => {
    for (final pending in await _plugin.pendingNotificationRequests())
      pending.id,
  };

  @override
  Future<Map<int, String>> shownReminders() async => {
    for (final shown in await _plugin.getActiveNotifications())
      if (shown.id != null && (shown.payload ?? '').isNotEmpty)
        shown.id!: shown.payload!,
  };

  @override
  Future<void> schedule(Reminder reminder) async {
    final at = reminder.at;
    final when = tz.TZDateTime(
      tz.local,
      at.year,
      at.month,
      at.day,
      at.hour,
      at.minute,
    );
    if (!when.isAfter(tz.TZDateTime.now(tz.local))) return;

    Future<void> scheduleWith(AndroidScheduleMode mode) =>
        _plugin.zonedSchedule(
          id: reminder.id,
          scheduledDate: when,
          notificationDetails: _details(reminder, when),
          androidScheduleMode: mode,
          title: reminder.title,
          body: reminder.body,
          payload: reminder.taskId,
        );

    if (await _canExact()) {
      try {
        return await scheduleWith(AndroidScheduleMode.exactAllowWhileIdle);
      } on PlatformException catch (error) {
        // The permission went away in between: fall back to inexact.
        developer.log(
          'Exact alarm refused',
          name: 'tada.reminders',
          error: error,
        );
      }
    }
    await scheduleWith(AndroidScheduleMode.inexactAllowWhileIdle);
  }

  @override
  Future<void> cancel(int id) => _plugin.cancel(id: id);

  @override
  Future<bool> requestPermission() async =>
      await _android?.requestNotificationsPermission() ?? false;

  NotificationDetails _details(Reminder reminder, tz.TZDateTime when) =>
      NotificationDetails(
        android: AndroidNotificationDetails(
          channel.id,
          channel.name,
          channelDescription: channel.description,
          importance: Importance.high,
          priority: Priority.high,
          category: AndroidNotificationCategory.reminder,
          color: const Color(0xFF7C5CFF), // Pop's Grape
          when: when.millisecondsSinceEpoch,
          ticker: reminder.title,
        ),
      );
}
