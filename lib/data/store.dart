import 'dart:convert';
import 'dart:developer' as developer;

import 'models.dart';

/// Where Tada keeps its data. [SembastStore] keeps it on the device (IndexedDB in a
/// browser, a file on Android); [MemoryStore] keeps it in memory for tests.
///
/// The repository holds everything in memory and only talks to the store to load once
/// and to save each change, so a store is small: load, apply, close.
abstract class TadaStore {
  /// Everything saved so far. Records that can't be read are skipped (and logged), so
  /// one bad record never stops the app from opening.
  Future<StoreSnapshot> load();

  /// Saves one change, all or nothing.
  Future<void> apply(StoreChange change);

  Future<void> close();

  /// True when data outlives the app (a real device store).
  bool get persistent;
}

/// What a store holds.
class StoreSnapshot {
  const StoreSnapshot({
    this.lists = const [],
    this.tasks = const [],
    this.log = const [],
    this.meta = const StoreMeta(),
  });

  final List<TaskList> lists;
  final List<Task> tasks;
  final List<Completion> log;
  final StoreMeta meta;
}

/// Facts about the data as a whole.
class StoreMeta {
  const StoreMeta({this.schema, this.seededAt});

  factory StoreMeta.fromJson(Map<String, Object?> json) => StoreMeta(
    schema: (json['schema'] as num?)?.toInt(),
    seededAt: json['seededAt'] is String
        ? DateTime.tryParse(json['seededAt']! as String)?.toLocal()
        : null,
  );

  /// The [schemaVersion] that last wrote the data; null before the first write.
  final int? schema;

  /// When the starter lists were added; null until then, so they're added only once.
  final DateTime? seededAt;

  Map<String, Object?> toJson() => {
    'schema': schema,
    'seededAt': seededAt?.toUtc().toIso8601String(),
  };
}

/// One change to save: records to write and ids to delete.
class StoreChange {
  const StoreChange({
    this.putLists = const [],
    this.deleteLists = const [],
    this.putTasks = const [],
    this.deleteTasks = const [],
    this.putLog = const [],
    this.deleteLog = const [],
    this.meta,
  });

  final List<TaskList> putLists;
  final List<String> deleteLists;
  final List<Task> putTasks;
  final List<String> deleteTasks;
  final List<Completion> putLog;
  final List<String> deleteLog;
  final StoreMeta? meta;

  bool get isEmpty =>
      putLists.isEmpty &&
      deleteLists.isEmpty &&
      putTasks.isEmpty &&
      deleteTasks.isEmpty &&
      putLog.isEmpty &&
      deleteLog.isEmpty &&
      meta == null;
}

/// Names of the record collections, shared by the stores.
abstract final class StoreNames {
  static const lists = 'lists';
  static const tasks = 'tasks';
  static const log = 'log';
  static const meta = 'meta';

  /// The key of the one record in [meta].
  static const metaKey = 'app';
}

/// Reads records, skipping (and logging) the ones that don't parse.
List<T> readRecords<T>(
  String store,
  Iterable<Map<String, Object?>> records,
  T Function(Map<String, Object?>) fromJson,
) {
  final result = <T>[];
  for (final record in records) {
    try {
      result.add(fromJson(record));
    } catch (error, stack) {
      developer.log(
        'Skipped an unreadable $store record: $record',
        name: 'tada.store',
        error: error,
        stackTrace: stack,
      );
    }
  }
  return result;
}

/// Keeps data in memory, as JSON text, so tests exercise the same encoding as the device.
///
/// Open a second repository on the same store to simulate an app restart.
class MemoryStore implements TadaStore {
  final Map<String, Map<String, String>> _records = {
    StoreNames.lists: {},
    StoreNames.tasks: {},
    StoreNames.log: {},
    StoreNames.meta: {},
  };

  /// How many changes were applied: handy in tests.
  int writes = 0;

  @override
  bool get persistent => false;

  @override
  Future<StoreSnapshot> load() async {
    Iterable<Map<String, Object?>> read(String store) => _records[store]!.values
        .map((text) => jsonDecode(text) as Map<String, Object?>);
    final meta = _records[StoreNames.meta]![StoreNames.metaKey];
    return StoreSnapshot(
      lists: readRecords(StoreNames.lists, read(StoreNames.lists), TaskList.fromJson),
      tasks: readRecords(StoreNames.tasks, read(StoreNames.tasks), Task.fromJson),
      log: readRecords(StoreNames.log, read(StoreNames.log), Completion.fromJson),
      meta: meta == null
          ? const StoreMeta()
          : StoreMeta.fromJson(jsonDecode(meta) as Map<String, Object?>),
    );
  }

  @override
  Future<void> apply(StoreChange change) async {
    void put(String store, String id, Map<String, Object?> json) =>
        _records[store]![id] = jsonEncode(json);
    for (final list in change.putLists) {
      put(StoreNames.lists, list.id, list.toJson());
    }
    for (final task in change.putTasks) {
      put(StoreNames.tasks, task.id, task.toJson());
    }
    for (final entry in change.putLog) {
      put(StoreNames.log, entry.id, entry.toJson());
    }
    change.deleteLists.forEach(_records[StoreNames.lists]!.remove);
    change.deleteTasks.forEach(_records[StoreNames.tasks]!.remove);
    change.deleteLog.forEach(_records[StoreNames.log]!.remove);
    if (change.meta != null) {
      put(StoreNames.meta, StoreNames.metaKey, change.meta!.toJson());
    }
    writes++;
  }

  @override
  Future<void> close() async {}
}
