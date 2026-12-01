import 'dart:async';
import 'dart:developer' as developer;

import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:flutter/foundation.dart';

import '../data/clock.dart';
import '../data/repository.dart';
import '../data/store.dart';
import 'cloud_store.dart';
import 'merge.dart';
import 'sync_backend.dart';
import 'sync_prefs.dart';
import 'sync_store.dart';

export 'cloud_store.dart' show SyncHealth;
export 'sync_backend.dart' show SyncAccount;

/// Where sync is.
enum SyncPhase {
  /// This build has no Firebase project: Tada keeps everything on the device.
  unavailable,

  /// Signed out: everything stays on this device, as before sync.
  off,

  /// Signing in with Google, then bringing this device's lists into the account.
  signingIn,

  /// Signed in: the lists are the account's, the same on every device signed in to it.
  on,

  /// Signed in, but the account couldn't be reached (or stopped answering): this device's
  /// own copy shows, and what changes here joins the account when sync is back.
  paused,

  /// Signing out: copying the account's lists to this device.
  signingOut,
}

/// The two halves of signing in, for the sheet's words.
enum SignInStep { google, merging }

/// Sync's state, for the menu, the sync sheet and the home screen's hint.
@immutable
class SyncState {
  const SyncState({
    required this.phase,
    this.account,
    this.health = SyncHealth.connecting,
    this.step,
    this.problem,
  });

  static const unavailable = SyncState(phase: SyncPhase.unavailable);

  final SyncPhase phase;

  /// The account, while signed in (or paused, or signing out).
  final SyncAccount? account;

  /// While [phase] is on: synced, saving, offline.
  final SyncHealth health;

  /// While signing in.
  final SignInStep? step;

  /// The last thing that went wrong, in words for the screen, or null.
  final String? problem;

  bool get available => phase != SyncPhase.unavailable;
  bool get busy => phase == SyncPhase.signingIn || phase == SyncPhase.signingOut;

  SyncState copyWith({SyncPhase? phase, SyncHealth? health}) => SyncState(
    phase: phase ?? this.phase,
    account: account,
    health: health ?? this.health,
    step: step,
    problem: problem,
  );

  @override
  bool operator ==(Object other) =>
      other is SyncState &&
      other.phase == phase &&
      other.account == account &&
      other.health == health &&
      other.step == step &&
      other.problem == problem;

  @override
  int get hashCode => Object.hash(phase, account, health, step, problem);

  @override
  String toString() => 'SyncState(${phase.name}, ${health.name}, $account, $problem)';
}

/// Runs sync for one device: opens Tada's repository on this device's data or the
/// account's, signs in and out, and keeps the repository following the account.
///
/// Local first: signed out, the repository saves to this device's store exactly as
/// before sync, and Firebase is never loaded. Signing in merges this device's lists into
/// the account ([planMerge]) and from then on the repository saves to Firestore (shown at
/// once, kept offline, sent in order) while a [CloudWatch] passes in what other devices
/// change. The device's store keeps its data as a backup; signing out replaces it with
/// the account's latest and carries on locally.
class SyncController {
  SyncController({
    required TadaStore local,
    required SyncBackend? backend,
    SyncPrefs? prefs,
    this.clock = const SystemClock(),
    this.timeout = const Duration(seconds: 15),
  }) : store = SyncingStore(local),
       _backend = backend,
       prefs = prefs ?? SyncPrefs(),
       state = ValueNotifier(
         SyncState(phase: backend == null ? SyncPhase.unavailable : SyncPhase.off),
       ) {
    store.onCloudError = (error, stack) =>
        _log('The server refused a change', error, stack);
  }

  final SyncBackend? _backend;

  /// The repository's store: the device's, or the account's while signed in.
  final SyncingStore store;
  final SyncPrefs prefs;
  final Clock clock;

  /// How long each step that needs the network may take.
  final Duration timeout;

  final ValueNotifier<SyncState> state;

  /// Tada's data: the one repository for the app's life, whichever store is behind it.
  late final TadaRepository repository;

  CloudWatch? _watch;
  Future<void> _queue = Future.value();

  /// Whether this build can sync.
  bool get available => _backend != null;

  /// Whether the home screen's hint was dismissed.
  bool get hintDone => prefs.hintDone;

  /// Opens the repository, before the first frame: on the account's data when this device
  /// is signed in (from Firestore's cache on the device, so it opens offline too), else on
  /// the device's. If the account can't be reached, it opens on the device's copy and sync
  /// is paused.
  Future<TadaRepository> open() async {
    await prefs.load();
    final backend = _backend;
    final uid = prefs.uid;
    if (backend != null && uid != null) {
      try {
        await backend.init().timeout(timeout);
        final account = await backend.restore().timeout(timeout);
        if (account == null || account.uid != uid) throw const _SignedOut();
        final connection = await _connect(backend, account, merge: prefs.mergePending);
        store.attach(connection.cloud, opening: connection.data);
        repository = await TadaRepository.open(store, clock: clock);
        _follow(connection);
        return repository;
      } catch (error, stack) {
        _log("Couldn't open the account's lists; showing this device's", error, stack);
        store.detach();
        prefs.mergePending = true;
        await _savePrefs();
        state.value = SyncState(
          phase: SyncPhase.paused,
          account: SyncAccount(uid: uid, email: prefs.email),
          problem: describeSyncProblem(error),
        );
      }
    }
    repository = await TadaRepository.open(store, clock: clock);
    return repository;
  }

  /// Signs in with Google and brings this device's lists into the account; from a pause,
  /// tries to reach the account again. Never throws: problems end up in [state].
  Future<void> signIn() => _serial(() async {
    final backend = _backend;
    final before = state.value;
    if (backend == null ||
        (before.phase != SyncPhase.off && before.phase != SyncPhase.paused)) {
      return;
    }
    final paused = before.phase == SyncPhase.paused;
    state.value = SyncState(
      phase: SyncPhase.signingIn,
      step: SignInStep.google,
      account: before.account,
    );
    SyncAccount? account;
    try {
      await backend.init().timeout(timeout);
      if (paused) account = await backend.restore().timeout(timeout);
      account ??= await backend.signIn();
      state.value = SyncState(
        phase: SyncPhase.signingIn,
        step: SignInStep.merging,
        account: account,
      );
      await repository.whenSaved();
      if (prefs.baselineUid != account.uid) {
        prefs.baseline = {};
        prefs.baselineUid = account.uid;
      }
      final connection = await _connect(backend, account, merge: true);
      store.attach(connection.cloud);
      repository.replaceAll(connection.data);
      _follow(connection);
    } on SignInCancelled {
      state.value = paused ? before : const SyncState(phase: SyncPhase.off);
    } catch (error, stack) {
      _log("Couldn't sign in", error, stack);
      if (account != null && !paused) {
        try {
          await backend.signOut();
        } catch (_) {}
      }
      state.value = SyncState(
        phase: paused ? SyncPhase.paused : SyncPhase.off,
        account: paused ? before.account : null,
        problem: describeSyncProblem(error),
      );
    }
  });

  /// Signs out: copies the account's latest lists to this device, which carries on with
  /// them on its own. (Paused, the device's copy is what's showing already.)
  Future<void> signOut() => _serial(() async {
    final backend = _backend;
    final before = state.value;
    if (backend == null ||
        (before.phase != SyncPhase.on && before.phase != SyncPhase.paused)) {
      return;
    }
    state.value = before.copyWith(phase: SyncPhase.signingOut);
    if (before.phase == SyncPhase.on) await _copyToDevice();
    prefs
      ..uid = null
      ..email = ''
      ..mergePending = false;
    await _savePrefs();
    try {
      await backend.signOut();
    } catch (error, stack) {
      _log("Couldn't sign out of Firebase", error, stack);
    }
    state.value = const SyncState(phase: SyncPhase.off);
  });

  /// The home screen's hint was dismissed or used: it doesn't come back.
  Future<void> dismissHint() async {
    if (prefs.hintDone) return;
    prefs.hintDone = true;
    await _savePrefs();
  }

  /// Stops following the account (for tests and the app's end).
  Future<void> close() async {
    await _watch?.close();
    _watch = null;
  }

  Future<_Connection> _connect(
    SyncBackend backend,
    SyncAccount account, {
    required bool merge,
  }) async {
    final cloud = CloudStore(backend.firestore, account.uid);
    MergePlan? plan;
    if (merge) {
      final device = await store.local.load();
      final remote = await cloud.fetch().timeout(timeout);
      plan = planMerge(device: device, account: remote, baseline: prefs.baseline);
      if (!plan.upload.isEmpty) await cloud.write(plan.upload).timeout(timeout);
    }
    final watch = CloudWatch(cloud)..start();
    try {
      final data = await watch.first.timeout(timeout);
      return _Connection(account, cloud, watch, data, plan);
    } catch (_) {
      await watch.close();
      rethrow;
    }
  }

  void _follow(_Connection connection) {
    _watch = connection.watch;
    prefs
      ..uid = connection.account.uid
      ..email = connection.account.email
      ..baselineUid = connection.account.uid;
    final plan = connection.plan;
    if (plan != null) {
      prefs
        ..baseline = plan.baseline
        ..mergePending = false;
    }
    unawaited(_savePrefs());
    state.value = SyncState(
      phase: SyncPhase.on,
      account: connection.account,
      health: connection.watch.health,
    );
    connection.watch.follow(
      onChange: repository.receive,
      onHealth: (health) {
        if (state.value.phase == SyncPhase.on) {
          state.value = state.value.copyWith(health: health);
        }
      },
      onError: (error) => unawaited(_pause(error)),
    );
  }

  /// The account stopped answering (it refused access, say): keep what's showing on the
  /// device and pause, so changes made meanwhile join the account later.
  Future<void> _pause(Object error) => _serial(() async {
    if (state.value.phase != SyncPhase.on) return;
    _log('Sync stopped', error, StackTrace.current);
    final account = state.value.account;
    await _copyToDevice();
    prefs.mergePending = true;
    await _savePrefs();
    state.value = SyncState(
      phase: SyncPhase.paused,
      account: account,
      problem: describeSyncProblem(error),
    );
  });

  /// Stops following the account and makes the device's store what's showing now.
  Future<void> _copyToDevice() async {
    await _watch?.close();
    _watch = null;
    await repository.whenSaved();
    store.detach();
    final data = repository.data;
    final snapshot = StoreSnapshot(
      lists: data.lists,
      tasks: data.tasks.toList(),
      log: data.log,
    );
    final keep = idsOf(snapshot);
    final device = await store.local.load();
    await store.local.apply(
      StoreChange(
        putLists: snapshot.lists,
        putTasks: snapshot.tasks,
        putLog: snapshot.log,
        deleteLists: [
          for (final l in device.lists)
            if (!keep.contains(l.id)) l.id,
        ],
        deleteTasks: [
          for (final t in device.tasks)
            if (!keep.contains(t.id)) t.id,
        ],
        deleteLog: [
          for (final e in device.log)
            if (!keep.contains(e.id)) e.id,
        ],
      ),
    );
    prefs.baseline = keep;
  }

  Future<void> _savePrefs() async {
    try {
      await prefs.save();
    } catch (error, stack) {
      _log("Couldn't save sync's settings", error, stack);
    }
  }

  /// Runs [action] after the ones before it, so sign-in, sign-out and pauses never mix.
  Future<void> _serial(Future<void> Function() action) {
    final next = _queue.then((_) => action());
    _queue = next.catchError((Object _) {});
    return next;
  }

  static void _log(String message, Object error, StackTrace stack) =>
      developer.log(message, name: 'tada.sync', error: error, stackTrace: stack);
}

class _Connection {
  const _Connection(this.account, this.cloud, this.watch, this.data, this.plan);

  final SyncAccount account;
  final CloudStore cloud;
  final CloudWatch watch;

  /// The account's data, as the watch first saw it.
  final StoreSnapshot data;

  /// The merge that came first, if any.
  final MergePlan? plan;
}

class _SignedOut implements Exception {
  const _SignedOut();
}

/// What went wrong, for the screen.
String describeSyncProblem(Object error) {
  if (error is _SignedOut) {
    return 'This device is no longer signed in to your Google account. '
        'Sign in again to sync.';
  }
  if (error is TimeoutException) {
    return "Couldn't reach Google. Check the connection and try again.";
  }
  if (error is FirebaseException) {
    switch (error.code) {
      case 'network-request-failed':
      case 'unavailable':
        return "Couldn't reach Google. Check the connection and try again.";
      case 'popup-blocked':
        return "The browser blocked Google's sign-in window. Allow pop-ups for "
            'Tada, then try again.';
      case 'unauthorized-domain':
        return "Google sign-in isn't set up for this address yet (Firebase's "
            'authorized domains).';
      case 'operation-not-allowed':
        return 'Google sign-in is switched off for this Firebase project.';
      case 'permission-denied':
      case 'unauthenticated':
        return 'Your account refused access. Sign out and in again.';
    }
    if (error.code.contains('are-blocked')) {
      // The web API key is restricted to Tada's address (ARCHITECTURE.md, Sync).
      return "Tada's Firebase project doesn't take sign-ins from this address. "
          'Use Tada at http://127.0.0.1:4321.';
    }
    return 'Something went wrong (${error.code}). Try again in a moment.';
  }
  return 'Something went wrong. Try again in a moment.';
}
