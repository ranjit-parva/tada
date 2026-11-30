import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../data/models.dart';
import '../data/store.dart';

/// How up to date this device is with the account.
enum SyncHealth {
  /// Waiting for the server's first answer.
  connecting,

  /// Everything here is on the server, and the server's latest is here.
  synced,

  /// Changes made here are on their way to the server.
  saving,

  /// No connection: changes are kept here and sent once it's back.
  offline,
}

/// One account's data in Cloud Firestore: `users/{uid}/lists`, `users/{uid}/tasks` and
/// `users/{uid}/log`, one document per record, holding the model's JSON (as on the device)
/// under its id. Last write wins per document.
class CloudStore {
  CloudStore(this.db, this.uid);

  final FirebaseFirestore db;
  final String uid;

  /// The most writes Firestore takes in one batch.
  static const maxBatch = 500;

  static const collections = [StoreNames.lists, StoreNames.tasks, StoreNames.log];

  CollectionReference<Map<String, dynamic>> collection(String name) =>
      db.collection('users').doc(uid).collection(name);

  /// Everything in the account. With [server], from the server itself (the merge at
  /// sign-in needs the other devices' latest); otherwise Firestore's default.
  Future<StoreSnapshot> fetch({bool server = true}) async {
    final options = GetOptions(
      source: server ? Source.server : Source.serverAndCache,
    );
    final results = await Future.wait([
      for (final name in collections) collection(name).get(options),
    ]);
    return snapshotOf(
      lists: [for (final doc in results[0].docs) doc.data()],
      tasks: [for (final doc in results[1].docs) doc.data()],
      log: [for (final doc in results[2].docs) doc.data()],
    );
  }

  /// Saves [change] and waits until the server has it: for the merge at sign-in.
  Future<void> write(StoreChange change) async {
    for (final batch in _batches(change)) {
      await batch.commit();
    }
  }

  /// Hands [change] to Firestore, which keeps it on the device at once (so it's there
  /// offline, and after a restart) and sends it to the server when it can, in order.
  /// Doesn't wait for the server. A write the server refuses goes to [onError]; Firestore
  /// then puts the documents back as they were, which the snapshot listener passes on.
  void send(
    StoreChange change, {
    void Function(Object error, StackTrace stack)? onError,
  }) {
    for (final batch in _batches(change)) {
      unawaited(
        batch.commit().catchError((Object error, StackTrace stack) {
          onError?.call(error, stack);
        }),
      );
    }
  }

  List<WriteBatch> _batches(StoreChange change) {
    DocumentReference<Map<String, dynamic>> doc(String name, String id) =>
        collection(name).doc(id);
    final writes = <void Function(WriteBatch)>[
      for (final list in change.putLists)
        (b) => b.set(doc(StoreNames.lists, list.id), list.toJson()),
      for (final task in change.putTasks)
        (b) => b.set(doc(StoreNames.tasks, task.id), task.toJson()),
      for (final entry in change.putLog)
        (b) => b.set(doc(StoreNames.log, entry.id), entry.toJson()),
      for (final id in change.deleteLists)
        (b) => b.delete(doc(StoreNames.lists, id)),
      for (final id in change.deleteTasks)
        (b) => b.delete(doc(StoreNames.tasks, id)),
      for (final id in change.deleteLog) (b) => b.delete(doc(StoreNames.log, id)),
    ];
    return [
      for (var start = 0; start < writes.length; start += maxBatch)
        () {
          final batch = db.batch();
          for (final write in writes.skip(start).take(maxBatch)) {
            write(batch);
          }
          return batch;
        }(),
    ];
  }

  /// Reads documents' data as records, skipping (and logging) any that don't parse.
  static StoreSnapshot snapshotOf({
    required Iterable<Map<String, Object?>> lists,
    required Iterable<Map<String, Object?>> tasks,
    required Iterable<Map<String, Object?>> log,
  }) => StoreSnapshot(
    lists: readRecords(StoreNames.lists, lists, TaskList.fromJson),
    tasks: readRecords(StoreNames.tasks, tasks, Task.fromJson),
    log: readRecords(StoreNames.log, log, Completion.fromJson),
  );
}

/// Follows an account in Firestore: one snapshot listener per collection.
///
/// [first] completes with the account's data as soon as Firestore has it: from its
/// cache on the device when it can (instant, and offline), else from the server. Cached
/// data with no lists isn't believed (an account always has a list); that waits for the
/// server. After that, [follow]'s `onChange` gets every change made elsewhere, gathered
/// for a moment so that a change to several collections (a list deleted with its tasks)
/// comes in one piece. Documents with writes still pending on this device are this
/// device's own changes, which the repository has already, and are left out.
class CloudWatch {
  CloudWatch(this.store, {this.gather = const Duration(milliseconds: 40)});

  final CloudStore store;

  /// How long changes are gathered before they're passed on.
  final Duration gather;

  final _subscriptions = <StreamSubscription<Object?>>[];
  final _first = Completer<StoreSnapshot>();
  final _initial = <String, List<Map<String, Object?>>>{};
  final _metadata = <String, SnapshotMetadata>{};
  final _buffer = _ChangeBuffer();
  Timer? _timer;
  void Function(StoreChange change)? _onChange;
  void Function(SyncHealth health)? _onHealth;
  void Function(Object error)? _onError;
  Object? _error;
  SyncHealth? _health;

  /// The account's data, once Firestore has it.
  Future<StoreSnapshot> get first => _first.future;

  /// The latest health, once every collection has answered.
  SyncHealth get health => _health ?? SyncHealth.connecting;

  /// Starts listening.
  void start() {
    for (final name in CloudStore.collections) {
      _subscriptions.add(
        store
            .collection(name)
            .snapshots(includeMetadataChanges: true)
            .listen(
              (snapshot) => _onSnapshot(name, snapshot),
              onError: _fail,
            ),
      );
    }
  }

  /// Passes on changes made elsewhere from now on (and any gathered since [first]),
  /// whether the account is synced, and an error that stopped the listening (such as
  /// the server refusing access).
  void follow({
    required void Function(StoreChange change) onChange,
    void Function(SyncHealth health)? onHealth,
    void Function(Object error)? onError,
  }) {
    _onChange = onChange;
    _onHealth = onHealth;
    _onError = onError;
    if (_error != null) onError?.call(_error!);
    _schedule();
  }

  /// Stops listening. Nothing is passed on after this, so it doesn't wait for the
  /// listeners to wind down.
  Future<void> close() async {
    _timer?.cancel();
    _onChange = null;
    _onHealth = null;
    _onError = null;
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    _subscriptions.clear();
  }

  void _onSnapshot(String name, QuerySnapshot<Map<String, dynamic>> snapshot) {
    _metadata[name] = snapshot.metadata;
    if (!_first.isCompleted) {
      _initial[name] = [for (final doc in snapshot.docs) doc.data()];
      if (_initial.length == CloudStore.collections.length &&
          (_initial[StoreNames.lists]!.isNotEmpty ||
              _metadata.values.every((m) => !m.isFromCache))) {
        _first.complete(
          CloudStore.snapshotOf(
            lists: _initial[StoreNames.lists]!,
            tasks: _initial[StoreNames.tasks]!,
            log: _initial[StoreNames.log]!,
          ),
        );
        _initial.clear();
      }
    } else {
      for (final change in snapshot.docChanges) {
        final doc = change.doc;
        if (doc.metadata.hasPendingWrites) continue;
        if (change.type == DocumentChangeType.removed) {
          _buffer.delete(name, doc.id);
        } else {
          final data = doc.data();
          if (data != null) _buffer.put(name, doc.id, data);
        }
      }
      _schedule();
    }
    _updateHealth();
  }

  void _schedule() {
    if (_onChange == null || _buffer.isEmpty) return;
    _timer ??= Timer(gather, () {
      _timer = null;
      final change = _buffer.take();
      if (!change.isEmpty) _onChange?.call(change);
    });
  }

  void _updateHealth() {
    if (_metadata.length < CloudStore.collections.length) return;
    final offline = _metadata.values.any((m) => m.isFromCache);
    final pending = _metadata.values.any((m) => m.hasPendingWrites);
    final health = offline
        ? (_health == null || _health == SyncHealth.connecting
              ? SyncHealth.connecting
              : SyncHealth.offline)
        : pending
        ? SyncHealth.saving
        : SyncHealth.synced;
    if (health == _health) return;
    _health = health;
    _onHealth?.call(health);
  }

  void _fail(Object error) {
    _error = error;
    if (!_first.isCompleted) _first.completeError(error);
    _onError?.call(error);
  }
}

/// Changes waiting to be passed on, by collection and id; a later change to a record
/// replaces an earlier one.
class _ChangeBuffer {
  final _puts = <String, Map<String, Map<String, Object?>>>{};
  final _deletes = <String, Set<String>>{};

  bool get isEmpty =>
      _puts.values.every((m) => m.isEmpty) &&
      _deletes.values.every((s) => s.isEmpty);

  void put(String name, String id, Map<String, Object?> data) {
    _deletes[name]?.remove(id);
    (_puts[name] ??= {})[id] = data;
  }

  void delete(String name, String id) {
    _puts[name]?.remove(id);
    (_deletes[name] ??= {}).add(id);
  }

  StoreChange take() {
    final records = CloudStore.snapshotOf(
      lists: _puts[StoreNames.lists]?.values ?? const [],
      tasks: _puts[StoreNames.tasks]?.values ?? const [],
      log: _puts[StoreNames.log]?.values ?? const [],
    );
    final change = StoreChange(
      putLists: records.lists,
      putTasks: records.tasks,
      putLog: records.log,
      deleteLists: [...?_deletes[StoreNames.lists]],
      deleteTasks: [...?_deletes[StoreNames.tasks]],
      deleteLog: [...?_deletes[StoreNames.log]],
    );
    _puts.clear();
    _deletes.clear();
    return change;
  }
}
