import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tada/data/models.dart';
import 'package:tada/data/repository.dart';
import 'package:tada/data/store.dart';
import 'package:tada/sync/cloud_store.dart';
import 'package:tada/sync/sync_controller.dart';

import 'fakes.dart';

/// Lets the fake server's snapshots and the watch's gathering timer run.
Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 120));

List<String> titlesIn(TadaRepository repo, String listName) {
  final list = repo.data.lists.firstWhere((l) => l.name == listName);
  final tasks = repo.data.tasksIn(list.id);
  return [for (final t in [...tasks.open, ...tasks.completed]) t.title]..sort();
}

Future<StoreSnapshot> accountOf(FakeFirebaseFirestore server) =>
    CloudStore(server, ranjit.uid).fetch();

void main() {
  late FakeFirebaseFirestore server;
  late Device phone;
  late Device mac;

  setUp(() async {
    server = FakeFirebaseFirestore();
    phone = Device(server, now: DateTime(2026, 11, 20, 8));
    mac = Device(server, now: DateTime(2026, 11, 28, 19));
    await phone.firstRun();
    await mac.firstRun();
  });

  tearDown(() async {
    await phone.close();
    await mac.close();
  });

  test('signed out, nothing touches Firebase and the device store is used as before', () async {
    final repo = await phone.start();
    expect(phone.phase, SyncPhase.off);
    repo.addTask(listId: repo.data.lists.first.id, title: 'Local only');
    await repo.whenSaved();
    expect((await phone.store.load()).tasks.map((t) => t.title), contains('Local only'));
    expect((phone.backend as FakeBackend).inits, 0);
    expect((await accountOf(server)).lists, isEmpty);
  });

  test('two devices sign in: one copy of the starter lists, both devices tasks', () async {
    final phoneRepo = await phone.start();
    phoneRepo.addTask(
      listId: phoneRepo.data.lists.firstWhere((l) => l.name == 'Groceries').id,
      title: 'Oat milk',
    );
    await phone.sync.signIn();
    expect(phone.phase, SyncPhase.on);
    expect(phone.sync.state.value.account?.email, 'ranjit@example.com');

    final macRepo = await mac.start();
    macRepo.addTask(
      listId: macRepo.data.lists.firstWhere((l) => l.name == 'Groceries').id,
      title: 'Bread',
    );
    await mac.sync.signIn();
    expect(mac.phase, SyncPhase.on);
    await settle();

    for (final repo in [phoneRepo, macRepo]) {
      expect([for (final l in repo.data.lists) l.name], ['My Tasks', 'Groceries']);
      expect(titlesIn(repo, 'Groceries'), ['Avocados 🥑', 'Bread', 'Coffee ☕', 'Oat milk']);
      expect(titlesIn(repo, 'My Tasks'), hasLength(3));
    }
    final account = await accountOf(server);
    expect(account.lists, hasLength(2));
    expect(account.tasks, hasLength(7)); // 5 starter tasks, Oat milk, Bread
  });

  test("a change on one device shows on the other, and ticks count in both streaks", () async {
    final phoneRepo = await phone.start();
    await phone.sync.signIn();
    final macRepo = await mac.start();
    await mac.sync.signIn();
    await settle();

    final added = macRepo.addTask(listId: macRepo.data.lists.first.id, title: 'From the Mac');
    await settle();
    expect(phoneRepo.data.task(added.id)?.title, 'From the Mac');

    phoneRepo.updateTask(phoneRepo.data.task(added.id)!.copyWith(title: 'Edited on the phone'));
    await settle();
    expect(macRepo.data.task(added.id)?.title, 'Edited on the phone');

    final result = phoneRepo.complete(added.id)!;
    expect(result.doneToday, 1);
    await settle();
    expect(macRepo.data.task(added.id)?.done, isTrue);
    expect(macRepo.data.log, hasLength(1));

    phoneRepo.deleteTask(added.id);
    await settle();
    expect(macRepo.data.task(added.id), isNull);
  });

  test('restarting a signed-in device opens on the account, without touching its store', () async {
    final phoneRepo = await phone.start();
    await phone.sync.signIn();
    phoneRepo.addTask(listId: phoneRepo.data.lists.first.id, title: 'Synced');
    await settle();
    final before = (await phone.store.load()).tasks.length;
    await phone.sync.close();

    final again = await phone.start();
    expect(phone.phase, SyncPhase.on);
    expect(again.data.tasks.map((t) => t.title), contains('Synced'));
    // The device's own store still holds what it had at sign-in: the backup.
    expect((await phone.store.load()).tasks, hasLength(before));
    expect((await phone.store.load()).tasks.map((t) => t.title), isNot(contains('Synced')));
  });

  test('signing out copies the latest to the device, which then carries on alone', () async {
    final phoneRepo = await phone.start();
    await phone.sync.signIn();
    final macRepo = await mac.start();
    await mac.sync.signIn();
    macRepo.addTask(listId: macRepo.data.lists.first.id, title: 'Made on the Mac');
    await settle();

    await phone.sync.signOut();
    expect(phone.phase, SyncPhase.off);
    final stored = await phone.store.load();
    expect(stored.tasks.map((t) => t.title), contains('Made on the Mac'));
    expect(stored.tasks, hasLength(phoneRepo.data.tasks.length));

    phoneRepo.addTask(listId: phoneRepo.data.lists.first.id, title: 'Phone, signed out');
    await phoneRepo.whenSaved();
    await settle();
    expect(macRepo.data.tasks.map((t) => t.title), isNot(contains('Phone, signed out')));
    expect((await phone.store.load()).tasks.map((t) => t.title), contains('Phone, signed out'));
  });

  test("signing in again doesn't bring back what the other device deleted meanwhile", () async {
    final phoneRepo = await phone.start();
    await phone.sync.signIn();
    final macRepo = await mac.start();
    await mac.sync.signIn();
    await settle();
    await phone.sync.signOut();

    final coffee = macRepo.data.tasks.firstWhere((t) => t.title == 'Coffee ☕');
    macRepo.deleteTask(coffee.id);
    await settle();
    phoneRepo.addTask(listId: phoneRepo.data.lists.first.id, title: 'While signed out');
    await phoneRepo.whenSaved();

    await phone.sync.signIn();
    await settle();
    for (final repo in [phoneRepo, macRepo]) {
      final titles = repo.data.tasks.map((t) => t.title);
      expect(titles, isNot(contains('Coffee ☕')));
      expect(titles, contains('While signed out'));
    }
  });

  test('a cancelled sign-in changes nothing', () async {
    final repo = await phone.start();
    final before = repo.data.tasks.length;
    (phone.backend as FakeBackend).cancelNext = true;
    await phone.sync.signIn();
    expect(phone.phase, SyncPhase.off);
    expect(phone.sync.state.value.problem, isNull);
    expect(repo.data.tasks, hasLength(before));
    expect((await accountOf(server)).lists, isEmpty);
  });

  test("an account it can't reach at start pauses sync on the device's copy", () async {
    final repo = await phone.start();
    await phone.sync.signIn();
    repo.addTask(listId: repo.data.lists.first.id, title: 'Synced before');
    await settle();
    await phone.sync.close();

    (phone.backend as FakeBackend).initError = Exception('offline');
    final paused = await phone.start();
    expect(phone.phase, SyncPhase.paused);
    expect(phone.sync.state.value.problem, isNotNull);
    expect(phone.sync.state.value.account?.email, 'ranjit@example.com');
    // The device's copy (from sign-in), editable.
    final added = paused.addTask(listId: paused.data.lists.first.id, title: 'While paused');
    await paused.whenSaved();

    (phone.backend as FakeBackend).initError = null;
    await phone.sync.signIn(); // Try again
    expect(phone.phase, SyncPhase.on);
    await settle();
    final titles = phone.repo.data.tasks.map((t) => t.title);
    expect(titles, containsAll(['Synced before', 'While paused']));
    expect((await accountOf(server)).tasks.map((t) => t.id), contains(added.id));
  });

  test('a list deleted elsewhere takes its tasks with it, and one list always stays', () async {
    final phoneRepo = await phone.start();
    await phone.sync.signIn();
    final macRepo = await mac.start();
    await mac.sync.signIn();
    await settle();

    final groceries = macRepo.data.lists.firstWhere((l) => l.name == 'Groceries');
    macRepo.deleteList(groceries.id);
    await settle();
    expect(phoneRepo.data.lists.map((l) => l.name), ['My Tasks']);
    expect(phoneRepo.data.tasks.where((t) => t.listId == groceries.id), isEmpty);
    expect(phoneRepo.canDeleteList, isFalse);
  });

  test('without a backend there is no sync at all', () async {
    final controller = SyncController(local: MemoryStore(), backend: null);
    final repo = await controller.open();
    expect(controller.state.value.phase, SyncPhase.unavailable);
    await controller.signIn();
    expect(controller.state.value.phase, SyncPhase.unavailable);
    expect(repo.data.lists, isNotEmpty);
    expect(repo.data.lists.first, isA<TaskList>());
  });
}
