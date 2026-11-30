import 'package:firebase_core/firebase_core.dart';

/// How a build of Tada reaches Firebase. A build without one has no sync at all and
/// works exactly as Tada did before sync (`lib/main.dart` without the emulator define).
class FirebaseSetup {
  const FirebaseSetup({
    required this.options,
    this.googleServerClientId,
    this.emulatorHost,
  });

  /// The Firebase project's settings for this platform: `lib/firebase_options.dart`'s
  /// `DefaultFirebaseOptions.currentPlatform`, or the demo project's.
  final FirebaseOptions options;

  /// The project's web OAuth client id, which Google sign-in on Android asks for (the
  /// Credential Manager's server client id). The web signs in through Firebase's popup.
  final String? googleServerClientId;

  /// Talk to the Firebase Emulator Suite on this host (auth on 9099, Firestore on 8080)
  /// instead of the real project, and sign in with a made-up Google account.
  final String? emulatorHost;

  bool get usesEmulator => emulatorHost != null;

  /// The emulator's ports, as `firebase.json` sets them.
  static const authEmulatorPort = 9099;
  static const firestoreEmulatorPort = 8080;
}
