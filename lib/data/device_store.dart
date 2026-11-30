import 'dart:developer' as developer;

import 'clock.dart';
import 'device_db_io.dart' if (dart.library.js_interop) 'device_db_web.dart';
import 'repository.dart';
import 'sembast_store.dart';
import 'store.dart';

/// The name of Tada's database: an IndexedDB database in a browser, a file on Android.
const String deviceDatabaseName = 'tada.db';

/// Opens the store [openDeviceRepository] uses, without loading it: for sync (lib/sync/),
/// which wraps it. Null when device storage can't be opened.
Future<TadaStore?> openDeviceStore() async {
  try {
    return SembastStore(await openDeviceDatabase(deviceDatabaseName));
  } catch (error, stack) {
    developer.log(
      'Could not open device storage; nothing will be saved',
      name: 'tada.store',
      error: error,
      stackTrace: stack,
    );
    return null;
  }
}

/// Opens Tada's data on this device: IndexedDB in a browser (per origin, so Ranjit's
/// Tada always runs on 127.0.0.1:4321), a file in the app's private folder on Android.
///
/// If device storage can't be opened, the app still starts, on memory with the starter
/// lists, and [TadaRepository.savesToDevice] is false so a screen can warn about it.
Future<TadaRepository> openDeviceRepository({
  Clock clock = const SystemClock(),
}) async {
  try {
    final db = await openDeviceDatabase(deviceDatabaseName);
    return await TadaRepository.open(SembastStore(db), clock: clock);
  } catch (error, stack) {
    developer.log(
      'Could not open device storage; nothing will be saved',
      name: 'tada.store',
      error: error,
      stackTrace: stack,
    );
    return TadaRepository.inMemory(clock: clock);
  }
}
