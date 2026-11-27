import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:tada/data/data.dart';
import 'package:tada/state/providers.dart';

/// What the home screen shows: the Today view, the This week view, or one list.
@immutable
class HomeView {
  const HomeView.today() : listId = null, isWeek = false;
  const HomeView.week() : listId = null, isWeek = true;
  const HomeView.list(String this.listId) : isWeek = false;

  /// The list shown, or null for Today and This week.
  final String? listId;

  /// This week: what's overdue or due in the next seven days, from every list.
  final bool isWeek;

  bool get isToday => listId == null && !isWeek;

  /// Today or This week: tasks from every list, by due date.
  bool get isSmart => listId == null;

  @override
  bool operator ==(Object other) =>
      other is HomeView && other.listId == listId && other.isWeek == isWeek;

  @override
  int get hashCode => Object.hash(listId, isWeek);

  @override
  String toString() => isToday
      ? 'HomeView.today'
      : isWeek
      ? 'HomeView.week'
      : 'HomeView.list($listId)';
}

/// The view the user picked in the switcher; null until they pick (the first list).
class SelectedViewNotifier extends Notifier<HomeView?> {
  @override
  HomeView? build() => null;

  void show(HomeView view) => state = view;
}

final selectedViewProvider = NotifierProvider<SelectedViewNotifier, HomeView?>(
  SelectedViewNotifier.new,
);

/// The view on screen: the picked one, or the first list when nothing is picked yet or
/// the picked list was deleted.
final currentViewProvider = Provider<HomeView>((ref) {
  final picked = ref.watch(selectedViewProvider);
  final lists = ref.watch(listsProvider);
  if (picked != null &&
      (picked.isSmart || lists.any((s) => s.list.id == picked.listId))) {
    return picked;
  }
  return HomeView.list(lists.first.list.id);
});

/// A task that was just ticked off and stays in place a moment, so its check and strike
/// can play, before it moves to Completed.
@immutable
class HeldTask {
  const HeldTask(this.task, {this.leaving = false});

  /// The task as it was when ticked (done).
  final Task task;

  /// Its row is collapsing out of the open list.
  final bool leaving;
}

/// The tasks being held, by id. Holding never blocks anything: a held row stays
/// interactive, and ticking it again (undo) releases it.
class HeldTasksNotifier extends Notifier<Map<String, HeldTask>> {
  final Map<String, List<Timer>> _timers = {};

  @override
  Map<String, HeldTask> build() {
    ref.onDispose(() {
      for (final timers in _timers.values) {
        for (final timer in timers) {
          timer.cancel();
        }
      }
      _timers.clear();
    });
    return const {};
  }

  /// Holds [task] for [hold], then lets its row collapse for [exit], then releases it.
  void hold(Task task, {required Duration hold, required Duration exit}) {
    _cancel(task.id);
    state = {...state, task.id: HeldTask(task)};
    _timers[task.id] = [
      Timer(hold, () {
        final held = state[task.id];
        if (held != null) {
          state = {...state, task.id: HeldTask(held.task, leaving: true)};
        }
      }),
      Timer(hold + exit, () => release(task.id)),
    ];
  }

  /// Stops holding [taskId]: it shows wherever its state says (open, or Completed).
  void release(String taskId) {
    _cancel(taskId);
    if (state.containsKey(taskId)) state = {...state}..remove(taskId);
  }

  void _cancel(String taskId) {
    for (final timer in _timers.remove(taskId) ?? const <Timer>[]) {
      timer.cancel();
    }
  }
}

final heldTasksProvider =
    NotifierProvider<HeldTasksNotifier, Map<String, HeldTask>>(
      HeldTasksNotifier.new,
    );

/// Whether "Completed (n)" is expanded.
class CompletedOpenNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void toggle() => state = !state;

  void set(bool open) => state = open;
}

final completedOpenProvider = NotifierProvider<CompletedOpenNotifier, bool>(
  CompletedOpenNotifier.new,
);

/// What the current view shows, with held tasks still in place.
@immutable
class ViewTasks {
  const ViewTasks({required this.open, required this.completed});

  /// Open tasks plus held ones, in display order.
  final List<Task> open;

  /// Finished tasks (minus held ones), most recent first. In Today and This week:
  /// finished today.
  final List<Task> completed;
}

/// The rows of [view]: open tasks with the held ones merged back where they were, and the
/// completed ones without them.
final viewTasksProvider = Provider.family<ViewTasks, HomeView>((ref, view) {
  final data = ref.watch(tadaDataProvider);
  final held = ref.watch(heldTasksProvider);
  final today = ref.watch(todayDateProvider);

  // A held task shows as it is now (it may have been edited), while it's still done.
  final holding = <Task>[
    for (final entry in held.values)
      if (data.task(entry.task.id) case final task? when task.done) task,
  ];
  final heldIds = {for (final task in holding) task.id};

  if (view.isSmart) {
    // Today: due today or before. This week: up to six days later.
    final week = view.isWeek ? ref.watch(weekProvider) : null;
    final last = week?.end ?? today;
    final open = [
      ...week?.all ?? data.today(today).all,
      for (final task in holding)
        if (task.dueDate != null && !task.dueDate!.isAfter(last)) task,
    ]..sort(data.compareByDue);
    final completed = [
      for (final task in data.tasks)
        if (task.done &&
            !heldIds.contains(task.id) &&
            task.doneAt != null &&
            LocalDate.fromDateTime(task.doneAt!) == today)
          task,
    ]..sort(compareByDoneAt);
    return ViewTasks(open: open, completed: completed);
  }

  final tasks = data.tasksIn(view.listId!);
  final open = [
    ...tasks.open,
    for (final task in holding)
      if (task.listId == view.listId) task,
  ]..sort(compareByOrder);
  return ViewTasks(
    open: open,
    completed: [
      for (final task in tasks.completed)
        if (!heldIds.contains(task.id)) task,
    ],
  );
});

/// The view whose last task was just finished, while the engine's "All done!" and balloons
/// play over it. Its empty state stays quiet until then, rather than saying it twice.
class JustClearedNotifier extends Notifier<HomeView?> {
  Timer? _timer;

  @override
  HomeView? build() {
    ref.onDispose(() => _timer?.cancel());
    return null;
  }

  /// [view] was just cleared; its empty state waits [quiet].
  void cleared(HomeView view, Duration quiet) {
    _timer?.cancel();
    state = view;
    _timer = Timer(quiet, () => state = null);
  }

  /// A task came back (an untick or Undo): nothing to wait for.
  void reset() {
    _timer?.cancel();
    if (state != null) state = null;
  }
}

final justClearedProvider = NotifierProvider<JustClearedNotifier, HomeView?>(
  JustClearedNotifier.new,
);
