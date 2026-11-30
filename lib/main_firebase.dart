// Tada with sync through the real Firebase project: what tool/apk.sh and tool/mac.sh build
// (with -t lib/main_firebase.dart). lib/firebase_options.dart holds the project's keys,
// so it stays out of this public repo (.gitignore): the scripts copy it in from
// ~/Library/Application Support/Tada/firebase/ first, and a fresh clone doesn't have it,
// which is why `flutter analyze` skips this file (analysis_options.yaml). Without the
// copy, the scripts build lib/main.dart, which has no sync. ARCHITECTURE.md, Sync.
import 'package:tada/sync/firebase_setup.dart';
import 'package:tada/sync/start.dart';

import 'firebase_options.dart';

Future<void> main() => startTada(
  firebase: FirebaseSetup(
    options: DefaultFirebaseOptions.currentPlatform,
    googleServerClientId: googleServerClientId,
  ),
);
