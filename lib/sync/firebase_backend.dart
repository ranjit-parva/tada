import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';

import 'firebase_setup.dart';
import 'sync_backend.dart';

/// The made-up Google account every emulator build signs in as, so two of them (two
/// browsers, or a browser and the Android emulator) share one account. The Auth
/// emulator takes an unsigned token like this one; the real Firebase never would.
const emulatorGoogleAccount = {
  'sub': 'tada-emulator-user',
  'email': 'tada.tester@example.com',
  'email_verified': true,
  'name': 'Tada Tester',
};

/// [SyncBackend] on Firebase: Firebase Auth with Google sign-in, and Cloud Firestore
/// with its offline cache (on the device for Android, in IndexedDB on the web, shared by
/// Tada's windows).
class FirebaseSyncBackend implements SyncBackend {
  FirebaseSyncBackend(this.setup);

  final FirebaseSetup setup;

  Future<void>? _started;
  Future<void>? _googleReady;
  late FirebaseAuth _auth;
  late FirebaseFirestore _firestore;

  @override
  FirebaseFirestore get firestore => _firestore;

  @override
  Future<void> init() => _started ??= _start().catchError((Object error) {
    _started = null; // let the next call try again
    throw error;
  });

  Future<void> _start() async {
    final app = await Firebase.initializeApp(options: setup.options);
    _auth = FirebaseAuth.instanceFor(app: app);
    _firestore = FirebaseFirestore.instanceFor(app: app);
    // Settings first: on Android, useFirestoreEmulator writes its host into them.
    _firestore.settings = const Settings(
      persistenceEnabled: true,
      webPersistentTabManager: WebPersistentMultipleTabManager(),
    );
    final host = setup.emulatorHost;
    if (host != null) {
      await _auth.useAuthEmulator(host, FirebaseSetup.authEmulatorPort);
      _firestore.useFirestoreEmulator(host, FirebaseSetup.firestoreEmulatorPort);
    }
  }

  @override
  Future<SyncAccount?> restore() async {
    final user = await _auth.authStateChanges().first;
    return user == null ? null : _account(user);
  }

  @override
  Future<SyncAccount> signIn() async {
    try {
      final UserCredential credential;
      if (setup.usesEmulator) {
        credential = await _auth.signInWithCredential(
          GoogleAuthProvider.credential(idToken: jsonEncode(emulatorGoogleAccount)),
        );
      } else if (kIsWeb) {
        credential = await _auth.signInWithPopup(
          GoogleAuthProvider()..setCustomParameters({'prompt': 'select_account'}),
        );
      } else {
        // Android's Credential Manager account sheet, through google_sign_in_android
        // itself: the app-facing google_sign_in package would bring its web half along,
        // which loads Google's sign-in script at every start, signed in or not.
        final google = GoogleSignInPlatform.instance;
        await (_googleReady ??= google.init(
          InitParameters(serverClientId: setup.googleServerClientId),
        ));
        final result = await google.authenticate(const AuthenticateParameters());
        credential = await _auth.signInWithCredential(
          GoogleAuthProvider.credential(idToken: result.authenticationTokens.idToken),
        );
      }
      return _account(credential.user!);
    } on FirebaseAuthException catch (error) {
      if (const {
        'popup-closed-by-user',
        'cancelled-popup-request',
        'user-cancelled',
        'web-context-canceled',
      }.contains(error.code)) {
        throw const SignInCancelled();
      }
      rethrow;
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) {
        throw const SignInCancelled();
      }
      rethrow;
    }
  }

  @override
  Future<void> signOut() async {
    await _auth.signOut();
    if (!kIsWeb && !setup.usesEmulator) {
      // Android's sign-in too (also after a restart), so the next sign-in asks which account.
      try {
        final google = GoogleSignInPlatform.instance;
        await (_googleReady ??= google.init(
          InitParameters(serverClientId: setup.googleServerClientId),
        ));
        await google.signOut(const SignOutParams());
      } catch (_) {
        // Firebase is signed out, which is what counts.
      }
    }
  }

  static SyncAccount _account(User user) => SyncAccount(
    uid: user.uid,
    email: user.email ?? '',
    name: user.displayName ?? '',
  );
}
