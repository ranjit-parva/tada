import 'package:cloud_firestore/cloud_firestore.dart';

/// The Google account this device syncs with.
class SyncAccount {
  const SyncAccount({required this.uid, this.email = '', this.name = ''});

  /// Firebase's id for the account: its data lives under `users/{uid}`.
  final String uid;
  final String email;

  /// The name on the Google account, or ''.
  final String name;

  @override
  bool operator ==(Object other) =>
      other is SyncAccount &&
      other.uid == uid &&
      other.email == email &&
      other.name == name;

  @override
  int get hashCode => Object.hash(uid, email, name);

  @override
  String toString() => 'SyncAccount($uid, $email)';
}

/// The person closed Google's sign-in without signing in.
class SignInCancelled implements Exception {
  const SignInCancelled();

  @override
  String toString() => 'Sign-in cancelled';
}

/// What sync needs from Firebase: the app, Google sign-in and Firestore. The real one is
/// [FirebaseSyncBackend] (`firebase_backend.dart`); tests use firebase_auth_mocks and
/// fake_cloud_firestore.
abstract class SyncBackend {
  /// Starts Firebase, once; later calls wait for the first. Nothing calls it while the
  /// device is signed out, so a signed-out Tada never loads Firebase.
  Future<void> init();

  /// Firestore, after [init].
  FirebaseFirestore get firestore;

  /// The account Firebase remembers this device being signed in to, once it has
  /// restored it, or null.
  Future<SyncAccount?> restore();

  /// Signs in with Google: Firebase's popup on the web, Android's account sheet on the
  /// phone. Throws [SignInCancelled] when the person backs out.
  Future<SyncAccount> signIn();

  /// Signs out of Firebase (and Google's sign-in on Android).
  Future<void> signOut();
}
