import 'package:sembast_web/sembast_web.dart';

/// The browser: a sembast database in IndexedDB, named [name], for this origin. Picked
/// by the conditional import in device_store.dart.
Future<Database> openDeviceDatabase(String name) =>
    databaseFactoryWeb.openDatabase(name);
