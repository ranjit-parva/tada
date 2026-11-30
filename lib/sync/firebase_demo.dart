import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import 'firebase_setup.dart';

/// The committed stand-in for `lib/firebase_options.dart`, which holds the real project's
/// keys and stays out of this public repo: Firebase's demo project `demo-tada`, which
/// exists only inside the Firebase Emulator Suite (any `demo-` project needs no real one).
///
/// `lib/main.dart` uses it. Built with the emulator's host, Tada syncs through the
/// emulator; built without (the default), it has no sync at all:
///
/// ```sh
/// flutter build web --dart-define=TADA_FIREBASE_EMULATOR=127.0.0.1
/// ```
FirebaseSetup? demoFirebaseSetup() {
  const host = String.fromEnvironment('TADA_FIREBASE_EMULATOR');
  if (host.isEmpty) return null;
  return FirebaseSetup(options: demoFirebaseOptions, emulatorHost: host);
}

/// `demo-tada`'s made-up settings: the emulator checks none of them.
FirebaseOptions get demoFirebaseOptions => FirebaseOptions(
  apiKey: 'demo-api-key',
  appId: kIsWeb
      ? '1:123456789012:web:0123456789abcdef'
      : '1:123456789012:android:0123456789abcdef',
  messagingSenderId: '123456789012',
  projectId: 'demo-tada',
  authDomain: 'demo-tada.firebaseapp.com',
  storageBucket: 'demo-tada.appspot.com',
);
