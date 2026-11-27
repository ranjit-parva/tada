import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:tada/app.dart';
import 'package:tada/data/device_store.dart';
import 'package:tada/reminders/reminders.dart';
import 'package:tada/state/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Load the lists and tasks saved on this device (IndexedDB in Chrome, a file on
  // Android) before the first frame, so screens never wait for them.
  final repository = await openDeviceRepository();
  runApp(
    ProviderScope(
      overrides: [repositoryProvider.overrideWithValue(repository)],
      child: const TadaApp(),
    ),
  );
  // Due-date reminders: notifications at due times on Android, nothing on the web.
  startReminders(repository);
}
