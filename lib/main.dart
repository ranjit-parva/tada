import 'package:tada/sync/firebase_demo.dart';
import 'package:tada/sync/start.dart';

/// Tada. Built as it is, it keeps everything on the device, with no sync. Built with
/// `--dart-define=TADA_FIREBASE_EMULATOR=127.0.0.1` it syncs through the Firebase
/// Emulator Suite's demo project; Ranjit's builds sync through the real project from
/// `lib/main_firebase.dart` (tool/apk.sh, tool/mac.sh). ARCHITECTURE.md, Sync.
Future<void> main() => startTada(firebase: demoFirebaseSetup());
