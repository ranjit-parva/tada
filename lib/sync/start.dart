import 'dart:developer' as developer;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:tada/app.dart';
import 'package:tada/data/device_store.dart';
import 'package:tada/data/repository.dart';
import 'package:tada/reminders/reminders.dart';
import 'package:tada/state/providers.dart';

import 'firebase_backend.dart';
import 'firebase_setup.dart';
import 'sync_controller.dart';
import 'sync_providers.dart';

/// Starts Tada: opens the lists before the first frame, runs the app, then starts the
/// reminders. `lib/main.dart` and `lib/main_firebase.dart` call it.
///
/// Without [firebase] (a build without sync) it opens this device's storage exactly as
/// Tada always did. With it, a [SyncController] opens the lists: this device's while
/// signed out (Firebase isn't even loaded), the account's while signed in.
Future<void> startTada({FirebaseSetup? firebase}) async {
  WidgetsFlutterBinding.ensureInitialized();
  // Load the lists and tasks before the first frame (IndexedDB in Chrome, a file on
  // Android; with sync, maybe Firestore's cache), so screens never wait for them.
  TadaRepository repository;
  SyncController? sync;
  final store = firebase == null ? null : await openDeviceStore();
  if (store == null) {
    repository = await openDeviceRepository();
  } else {
    sync = SyncController(local: store, backend: FirebaseSyncBackend(firebase!));
    try {
      repository = await sync.open();
    } catch (error, stack) {
      developer.log(
        'Could not open device storage; nothing will be saved',
        name: 'tada.store',
        error: error,
        stackTrace: stack,
      );
      repository = TadaRepository.inMemory();
      sync = null;
    }
  }
  runApp(
    ProviderScope(
      overrides: [
        repositoryProvider.overrideWithValue(repository),
        if (sync != null) syncControllerProvider.overrideWithValue(sync),
      ],
      child: const TadaApp(),
    ),
  );
  // Due-date reminders: notifications at due times on Android, nothing on the web.
  startReminders(repository);
}
