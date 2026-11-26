import 'package:sembast/sembast.dart';

import 'models.dart';
import 'store.dart';

/// Keeps Tada's data in a sembast database: IndexedDB in a browser (`sembast_web`), one
/// file on Android (`sembast` io). Each record is the model's JSON, keyed by its id.
class SembastStore implements TadaStore {
  SembastStore(this._db);

  final Database _db;

  static final _lists = stringMapStoreFactory.store(StoreNames.lists);
  static final _tasks = stringMapStoreFactory.store(StoreNames.tasks);
  static final _log = stringMapStoreFactory.store(StoreNames.log);
  static final _meta = stringMapStoreFactory.store(StoreNames.meta);

  @override
  bool get persistent => true;

  @override
  Future<StoreSnapshot> load() async {
    Future<List<Map<String, Object?>>> read(
      StoreRef<String, Map<String, Object?>> store,
    ) async => [for (final record in await store.find(_db)) record.value];

    final meta = await _meta.record(StoreNames.metaKey).get(_db);
    return StoreSnapshot(
      lists: readRecords(StoreNames.lists, await read(_lists), TaskList.fromJson),
      tasks: readRecords(StoreNames.tasks, await read(_tasks), Task.fromJson),
      log: readRecords(StoreNames.log, await read(_log), Completion.fromJson),
      meta: meta == null ? const StoreMeta() : StoreMeta.fromJson(meta),
    );
  }

  /// One transaction per change. Puts and deletes only, so it's safe for sembast_web to
  /// run it again when another tab wrote at the same time.
  @override
  Future<void> apply(StoreChange change) async {
    if (change.isEmpty) return;
    await _db.transaction((txn) async {
      for (final list in change.putLists) {
        await _lists.record(list.id).put(txn, list.toJson());
      }
      for (final task in change.putTasks) {
        await _tasks.record(task.id).put(txn, task.toJson());
      }
      for (final entry in change.putLog) {
        await _log.record(entry.id).put(txn, entry.toJson());
      }
      if (change.deleteLists.isNotEmpty) {
        await _lists.records(change.deleteLists).delete(txn);
      }
      if (change.deleteTasks.isNotEmpty) {
        await _tasks.records(change.deleteTasks).delete(txn);
      }
      if (change.deleteLog.isNotEmpty) {
        await _log.records(change.deleteLog).delete(txn);
      }
      if (change.meta != null) {
        await _meta.record(StoreNames.metaKey).put(txn, change.meta!.toJson());
      }
    });
  }

  @override
  Future<void> close() => _db.close();
}
