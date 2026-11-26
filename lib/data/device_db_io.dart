import 'package:path_provider/path_provider.dart';
import 'package:sembast/sembast_io.dart';

/// Android (and other native platforms): one sembast file in the app's private support
/// folder, which `path_provider` finds. Picked by the conditional import in
/// device_store.dart; the web uses device_db_web.dart.
Future<Database> openDeviceDatabase(String name) async {
  final folder = await getApplicationSupportDirectory();
  return databaseFactoryIo.openDatabase('${folder.path}/$name');
}
