import '../data/store.dart';
import 'cloud_store.dart';

/// The store behind Tada's repository when the build can sync: this device's own store
/// while signed out, exactly as before sync, and the account in Firestore while signed in.
///
/// Signed in, the device's store keeps what it had at sign-in as a backup (sign-out
/// replaces it with the account's latest) and goes on holding Tada's meta (schema, first
/// run), which belongs to the device.
class SyncingStore implements TadaStore {
  SyncingStore(this.local);

  /// This device's store (sembast).
  final TadaStore local;

  CloudStore? _cloud;
  StoreSnapshot? _opening;

  /// Gets a write the server refused (see [CloudStore.send]).
  void Function(Object error, StackTrace stack)? onCloudError;

  /// The account changes are sent to, or null while signed out.
  CloudStore? get cloud => _cloud;

  /// Sends changes to [cloud] from now on. With [opening], the next [load] returns the
  /// account's data (for opening the repository already signed in) instead of the
  /// device's.
  void attach(CloudStore cloud, {StoreSnapshot? opening}) {
    _cloud = cloud;
    _opening = opening;
  }

  /// Saves changes on this device again.
  void detach() {
    _cloud = null;
    _opening = null;
  }

  @override
  bool get persistent => local.persistent;

  @override
  Future<StoreSnapshot> load() async {
    final device = await local.load();
    final account = _opening;
    if (account == null) return device;
    _opening = null;
    return StoreSnapshot(
      lists: account.lists,
      tasks: account.tasks,
      log: account.log,
      // The account's data is never a first run: no starter lists for it.
      meta: StoreMeta(
        schema: device.meta.schema,
        seededAt: device.meta.seededAt ?? DateTime.now(),
      ),
    );
  }

  @override
  Future<void> apply(StoreChange change) async {
    final cloud = _cloud;
    if (cloud == null) return local.apply(change);
    final records = StoreChange(
      putLists: change.putLists,
      deleteLists: change.deleteLists,
      putTasks: change.putTasks,
      deleteTasks: change.deleteTasks,
      putLog: change.putLog,
      deleteLog: change.deleteLog,
    );
    if (!records.isEmpty) cloud.send(records, onError: onCloudError);
    if (change.meta != null) await local.apply(StoreChange(meta: change.meta));
  }

  @override
  Future<void> close() => local.close();
}
