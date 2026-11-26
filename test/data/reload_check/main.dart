// The page behind test/data/reload_check/run.sh. Not a unit test: run.sh builds it for the
// web and check.mjs loads it several times in one Chrome profile.
// ignore_for_file: avoid_print
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:tada/data/device_store.dart';
import 'package:tada/data/repository.dart';

/// Opens Tada's device storage the way lib/main.dart does, prints what it found, adds a
/// task and finishes one, waits until both are saved, and prints again. Each load leaves
/// a mark the next load must see.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final repository = await openDeviceRepository();
  final before = _summary(repository);

  final data = repository.data;
  final load =
      data.tasks.where((t) => t.title.startsWith('reload check ')).length + 1;
  final list = data.lists.first;
  final added = repository.addTask(listId: list.id, title: 'reload check $load');
  final open = repository.data
      .tasksIn(list.id)
      .open
      .where((t) => t.id != added.id)
      .toList();
  if (open.isNotEmpty) repository.complete(open.last.id);
  await repository.whenSaved();

  final report = {
    'load': load,
    'savesToDevice': repository.savesToDevice,
    'before': before,
    'after': _summary(repository),
  };
  print('RELOAD_CHECK ${jsonEncode(report)}');
  runApp(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: Text('Reload check, load $load: ${repository.data.tasks.length} tasks'),
      ),
    ),
  );
}

Map<String, Object?> _summary(TadaRepository repository) {
  final data = repository.data;
  final tasks = data.tasks.toList()..sort((a, b) => a.id.compareTo(b.id));
  return {
    'lists': [for (final l in data.lists) '${l.emoji} ${l.name}'],
    'tasks': [
      for (final t in tasks)
        {'id': t.id, 'title': t.title, 'done': t.done, 'due': t.dueDate?.toJson()},
    ],
    'totalDone': data.stats(repository.clock.today()).totalDone,
  };
}
