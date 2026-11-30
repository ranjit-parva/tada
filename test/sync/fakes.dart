import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tada/data/clock.dart';
import 'package:tada/data/ids.dart';
import 'package:tada/data/repository.dart';
import 'package:tada/data/store.dart';
import 'package:tada/sync/sync_backend.dart';
import 'package:tada/sync/sync_controller.dart';
import 'package:tada/sync/sync_prefs.dart';

/// Ranjit's made-up Google account.
final ranjit = MockUser(uid: 'ranjit-uid', email: 'ranjit@example.com', displayName: 'Ranjit');

/// [SyncBackend] on firebase_auth_mocks and fake_cloud_firestore: one per device, sharing
/// one [FakeFirebaseFirestore] as their "server".
class FakeBackend implements SyncBackend {
  FakeBackend(this.firestore, {MockUser? user, bool signedIn = false})
    : auth = MockFirebaseAuth(mockUser: user ?? ranjit, signedIn: signedIn);

  @override
  final FirebaseFirestore firestore;
  final MockFirebaseAuth auth;

  /// The next sign-in is cancelled.
  bool cancelNext = false;

  /// [init] fails (Firebase couldn't load: offline, say).
  Object? initError;

  int inits = 0;

  @override
  Future<void> init() async {
    inits++;
    if (initError != null) throw initError!;
  }

  @override
  Future<SyncAccount?> restore() async {
    final user = auth.currentUser;
    return user == null ? null : _account(user);
  }

  @override
  Future<SyncAccount> signIn() async {
    if (cancelNext) {
      cancelNext = false;
      throw const SignInCancelled();
    }
    final credential = await auth.signInWithCredential(
      GoogleAuthProvider.credential(idToken: 'id-token', accessToken: 'access'),
    );
    return _account(credential.user!);
  }

  @override
  Future<void> signOut() => auth.signOut();

  static SyncAccount _account(User user) => SyncAccount(
    uid: user.uid,
    email: user.email ?? '',
    name: user.displayName ?? '',
  );
}

/// One device: its own store, prefs and clock, and a backend on the shared server.
class Device {
  Device(this.server, {DateTime? now, SyncBackend? backend, MockUser? user})
    : clock = FakeClock(now ?? DateTime(2026, 11, 30, 9)),
      store = MemoryStore() {
    this.backend = backend ?? FakeBackend(server, user: user);
  }

  final FirebaseFirestore server;
  final FakeClock clock;
  final MemoryStore store;
  late SyncBackend backend;
  late SyncController sync;
  bool _started = false;
  final prefs = MemoryPrefs();

  TadaRepository get repo => sync.repository;
  SyncPhase get phase => sync.state.value.phase;

  /// Starts the app on this device: a new controller over the same store and prefs.
  Future<TadaRepository> start() async {
    _started = true;
    sync = SyncController(
      local: store,
      backend: backend,
      prefs: prefs.prefs,
      clock: clock,
      timeout: const Duration(seconds: 5),
    );
    return sync.open();
  }

  /// Stops following the account, if it started.
  Future<void> close() async {
    if (_started) await sync.close();
  }

  /// Tada's first run on this device, before sync: the starter lists, with its own ids.
  Future<void> firstRun() async {
    final repo = await TadaRepository.open(store, clock: clock, ids: IdGenerator());
    await repo.close();
  }
}

/// SyncPrefs over a map of its own (one per device), in place of shared_preferences.
class MemoryPrefs {
  final Map<String, Object> values = {};

  late final SyncPrefs prefs = SyncPrefs(open: () async => _MapPrefs(values));
}

class _MapPrefs implements SharedPreferences {
  _MapPrefs(this._values);

  final Map<String, Object> _values;

  @override
  String? getString(String key) => _values[key] as String?;
  @override
  bool? getBool(String key) => _values[key] as bool?;
  @override
  Future<bool> setString(String key, String value) async {
    _values[key] = value;
    return true;
  }

  @override
  Future<bool> setBool(String key, bool value) async {
    _values[key] = value;
    return true;
  }

  @override
  Future<bool> remove(String key) async {
    _values.remove(key);
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}
