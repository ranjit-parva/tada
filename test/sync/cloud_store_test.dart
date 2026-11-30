import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tada/data/clock.dart';
import 'package:tada/data/local_date.dart';
import 'package:tada/data/models.dart';
import 'package:tada/data/repository.dart';
import 'package:tada/data/store.dart';
import 'package:tada/sync/cloud_store.dart';
import 'package:tada/sync/sync_store.dart';

void main() {
  final now = DateTime(2026, 11, 30, 9);
  late FakeFirebaseFirestore db;
  late CloudStore cloud;

  setUp(() {
    db = FakeFirebaseFirestore();
    cloud = CloudStore(db, 'u1');
  });

  Task task(int i, String listId) => Task(
    id: 'task$i',
    listId: listId,
    title: 'Task $i',
    createdAt: now,
    updatedAt: now,
  );

  test('records are documents under users/{uid}, the model JSON by id', () async {
    final list = TaskList(id: 'list1', name: 'Groceries', emoji: '🛒', createdAt: now);
    final t = task(1, 'list1').copyWith(dueDate: LocalDate(2026, 12, 1), dueTime: 1050);
    await cloud.write(StoreChange(putLists: [list], putTasks: [t]));

    final doc = await db.doc('users/u1/tasks/task1').get();
    expect(doc.data(), t.toJson());
    expect((await db.doc('users/u1/lists/list1').get()).data()?['emoji'], '🛒');

    final back = await cloud.fetch();
    expect(back.lists.single, list);
    expect(back.tasks.single, t);
  });

  test('a change over 500 writes goes in several batches', () async {
    final list = TaskList(id: 'big', name: 'Big', createdAt: now);
    await cloud.write(
      StoreChange(putLists: [list], putTasks: [for (var i = 0; i < 1203; i++) task(i, 'big')]),
    );
    expect((await cloud.fetch()).tasks, hasLength(1203));
    await cloud.write(
      StoreChange(deleteTasks: [for (var i = 0; i < 1203; i++) 'task$i']),
    );
    expect((await cloud.fetch()).tasks, isEmpty);
  });

  test("a record that doesn't parse is skipped, not fatal", () async {
    await db.doc('users/u1/tasks/bad').set({'title': 'no id or list'});
    await cloud.write(StoreChange(putTasks: [task(1, 'l')]));
    expect((await cloud.fetch()).tasks.map((t) => t.id), ['task1']);
  });

  test('the watch passes on changes made elsewhere, gathered', () async {
    await cloud.write(
      StoreChange(putLists: [TaskList(id: 'l', name: 'L', createdAt: now)]),
    );
    final watch = CloudWatch(cloud)..start();
    final first = await watch.first;
    expect(first.lists.single.name, 'L');
    final changes = <StoreChange>[];
    watch.follow(onChange: changes.add);

    // Another device deletes the list with its task in one batch.
    await CloudStore(db, 'u1').write(StoreChange(putTasks: [task(1, 'l')]));
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(changes.last.putTasks.single.id, 'task1');
    await CloudStore(db, 'u1').write(
      const StoreChange(deleteLists: ['l'], deleteTasks: ['task1']),
    );
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(changes.last.deleteLists, ['l']);
    expect(changes.last.deleteTasks, ['task1']);
    await watch.close();
  });

  test('a repository on a synced store: changes go to the account, echoes change nothing', () async {
    final local = MemoryStore();
    final store = SyncingStore(local)..attach(cloud);
    final repo = await TadaRepository.open(store, clock: FakeClock(now));
    final watch = CloudWatch(cloud)..start();
    await watch.first;
    var emitted = 0;
    repo.changes.listen((_) => emitted++);
    watch.follow(onChange: repo.receive);

    final added = repo.addTask(listId: repo.data.lists.first.id, title: 'Hello');
    expect(emitted, 1);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    // The fake server echoes the write back; the repository has it already.
    expect(emitted, 1);
    expect((await cloud.fetch()).tasks.map((t) => t.id), contains(added.id));
    // The device's store got only Tada's meta, not the records.
    expect((await local.load()).tasks, isEmpty);
    await watch.close();
  });
}
