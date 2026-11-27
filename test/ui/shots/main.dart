// The page behind test/ui/shots/run.sh: the real app on sample data, put into one state
// by `?shot=` so tool/shot.sh can capture it. Not a unit test.
//
//   home       first run: the starter lists, as a new user sees them
//   today      the Today view of the sample data
//   quickadd   typing "Oat milk tomorrow 9am weekly #groceries" into quick add
//   details    the details sheet of an overdue task with notes
//   editor     the list editor for Groceries
//   completed  a list with Completed expanded
//   menu       the ⋮ menu
//   empty      Today with nothing due (a fresh install without the starter lists)
//   week       This week: the sample data plus a few tasks later in the week
//   weekempty  This week with nothing due
//   lists      the Lists sheet (reorder, edit, new)
//   datepicker the details sheet's "Pick a date…" calendar
//   finish     ticks "Pay electricity bill" off `tick` ms after start (default 2300), so a
//              shot taken 2500 ms after the first frame catches the hold, burst and snackbar
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:tada/app.dart';
import 'package:tada/data/data.dart';
import 'package:tada/fun/check_circle.dart';
import 'package:tada/state/providers.dart';
import 'package:tada/ui/actions.dart';
import 'package:tada/ui/list_editor_sheet.dart';
import 'package:tada/ui/quick_add_bar.dart';
import 'package:tada/ui/task_details_sheet.dart';
import 'package:tada/ui/ui_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});
  final shot = Uri.base.queryParameters['shot'] ?? 'home';
  final clock = FakeClock(DateTime(2026, 11, 26, 10, 30));
  final repository = switch (shot) {
    'home' => TadaRepository.inMemory(clock: clock),
    'empty' ||
    'weekempty' => TadaRepository.inMemory(clock: clock, seed: false),
    _ => sampleRepository(clock),
  };
  final container = ProviderContainer(
    overrides: [
      clockProvider.overrideWithValue(clock),
      repositoryProvider.overrideWithValue(repository),
    ],
  );
  final navigator = GlobalKey<NavigatorState>();
  runApp(
    UncontrolledProviderScope(
      container: container,
      child: TadaApp(navigatorKey: navigator),
    ),
  );
  await Future<void>.delayed(const Duration(milliseconds: 200));
  final data = repository.data;
  TaskList list(String name) => data.lists.firstWhere((l) => l.name == name);
  Task task(String title) => data.tasks.firstWhere((t) => t.title == title);
  final actions = _find<TaskActionsScope>()!.actions;
  final context = navigator.currentContext!;

  switch (shot) {
    case 'today' || 'empty':
      actions.showView(const HomeView.today());
    case 'week':
      // Later in the week too, so several days show (and one a week out, which doesn't).
      final today = clock.today();
      repository
        ..addTask(
          listId: list('Work').id,
          title: 'Team offsite 🎉',
          dueDate: today.addDays(4),
          dueTime: 10 * 60,
        )
        ..addTask(
          listId: list('Health').id,
          title: 'Dentist checkup',
          dueDate: today.addDays(5),
        )
        ..addTask(
          listId: list('Personal').id,
          title: "Mom's birthday 🎂",
          dueDate: today.addDays(6),
        )
        ..addTask(
          listId: list('Personal').id,
          title: 'Book flights',
          dueDate: today.addDays(8),
        );
      actions.showView(const HomeView.week());
    case 'weekempty':
      actions.showView(const HomeView.week());
    case 'quickadd':
      final bar = _findState<QuickAddBarState>()!;
      bar.focusNode.requestFocus();
      const text = 'Oat milk tomorrow 9am weekly #groceries';
      bar.controller.value = const TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    case 'details':
      unawaited(showTaskDetails(context, actions, task('Renew passport').id));
    case 'editor':
      unawaited(showListEditor(context, actions, list: list('Groceries')));
    case 'completed':
      container.read(completedOpenProvider.notifier).set(true);
    case 'finish':
      final wait = int.tryParse(Uri.base.queryParameters['tick'] ?? '') ?? 2300;
      await Future<void>.delayed(Duration(milliseconds: wait - 200));
      final done = task('Pay electricity bill');
      final check = _findElement(
        (w) => w is TadaCheck && w.semanticLabel == done.title,
      );
      final box = check!.renderObject! as RenderBox;
      actions.complete(done, box.localToGlobal(box.size.center(Offset.zero)));
    case 'lists':
      unawaited(showManageLists(context, actions));
    case 'datepicker':
      unawaited(showTaskDetails(context, actions, task('Call mom').id));
      await Future<void>.delayed(const Duration(milliseconds: 500));
      final chip = _findElement(
        (w) => w.key == const ValueKey('details-pick-date'),
      );
      InkWell? ink;
      void visit(Element element) {
        if (ink != null) return;
        if (element.widget is InkWell) {
          ink = element.widget as InkWell;
          return;
        }
        element.visitChildren(visit);
      }

      chip?.visitChildren(visit);
      ink?.onTap?.call();
    case 'menu':
      final menu = _findElement((w) => w.key == const ValueKey('home-menu'));
      final state = (menu as StatefulElement?)?.state;
      if (state is PopupMenuButtonState) state.showButtonMenu();
  }
}

/// The design's sample data on [clock]'s day (Thursday 26 November 2026): four lists, a
/// four-day streak, two tasks done today and a mix of due dates, times and repeats.
TadaRepository sampleRepository(FakeClock clock) {
  final today = clock.today();
  final repo = TadaRepository.inMemory(clock: clock, seed: false);
  final personal = repo.data.lists.first;
  repo.updateList(
    personal.id,
    name: 'Personal',
    emoji: '🏡',
    color: ListColor.violet,
  );
  final work = repo.createList('Work', emoji: '💼', color: ListColor.blue);
  final groceries = repo.createList(
    'Groceries',
    emoji: '🛒',
    color: ListColor.orange,
  );
  final health = repo.createList('Health', emoji: '💪', color: ListColor.teal);

  final now = clock.time;
  for (var days = 4; days >= 1; days--) {
    clock.time = now.subtract(Duration(days: days));
    repo.complete(repo.addTask(listId: health.id, title: 'Morning walk').id);
  }
  clock.time = now.subtract(const Duration(hours: 2));
  repo.complete(
    repo.addTask(listId: personal.id, title: 'Reply to Sam about Saturday').id,
  );
  repo.complete(
    repo
        .addTask(
          listId: work.id,
          title: 'Send the weekly update',
          dueDate: today,
        )
        .id,
  );
  clock.time = now;

  repo
    ..addTask(listId: personal.id, title: 'Pick up dry cleaning')
    ..addTask(
      listId: personal.id,
      title: 'Call mom',
      dueDate: today.addDays(2),
      dueTime: 17 * 60,
    )
    ..addTask(
      listId: personal.id,
      title: 'Book dentist appointment',
      dueDate: today.addDays(1),
    )
    ..addTask(
      listId: personal.id,
      title: 'Water the plants',
      dueDate: today,
      repeat: Repeat.weekly,
    )
    ..addTask(
      listId: personal.id,
      title: 'Pay electricity bill',
      dueDate: today,
    )
    ..addTask(
      listId: personal.id,
      title: 'Renew passport',
      notes: 'Photos are in the desk drawer; the form is online',
      dueDate: today.addDays(-3),
    )
    ..addTask(
      listId: work.id,
      title: 'Prepare slides for Monday',
      dueDate: today.addDays(1),
    )
    ..addTask(
      listId: work.id,
      title: 'Review the Q4 roadmap',
      dueDate: today,
      dueTime: 14 * 60,
    )
    ..addTask(listId: groceries.id, title: 'Coffee ☕')
    ..addTask(listId: groceries.id, title: 'Avocados 🥑')
    ..addTask(
      listId: health.id,
      title: 'Yoga class',
      dueDate: today.addDays(2),
      dueTime: 9 * 60,
      repeat: Repeat.weekly,
    );
  return repo;
}

T? _find<T extends Widget>() => _findElement((w) => w is T)?.widget as T?;

T? _findState<T extends State>() {
  T? found;
  void visit(Element element) {
    if (found != null) return;
    if (element is StatefulElement && element.state is T) {
      found = element.state as T;
      return;
    }
    element.visitChildren(visit);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(visit);
  return found;
}

Element? _findElement(bool Function(Widget widget) test) {
  Element? found;
  void visit(Element element) {
    if (found != null) return;
    if (test(element.widget)) {
      found = element;
      return;
    }
    element.visitChildren(visit);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(visit);
  return found;
}
