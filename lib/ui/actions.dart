import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:tada/data/data.dart';
import 'package:tada/fun/celebrations.dart';
import 'package:tada/fun/fun_settings.dart';
import 'package:tada/fun/fun_style.dart';
import 'package:tada/state/providers.dart';
import 'package:tada/theme/tada_theme.dart';
import 'package:tada/ui/snack.dart';
import 'package:tada/ui/ui_state.dart';

/// What the screens do to tasks and lists, with their celebrations and Undo snackbars.
///
/// The home screen makes one with its own context and ref, which live as long as the app,
/// so a celebration or an Undo still works after the row or sheet that started it is gone.
/// Rows find it with [TaskActions.of]; sheets get it passed in.
class TaskActions {
  TaskActions(this._context, this._ref);

  final BuildContext _context;
  final WidgetRef _ref;

  /// The snackbar offering Undo for each task's completion, to hide it on an untick.
  final Map<String, int> _completionSnacks = {};

  static TaskActions of(BuildContext context) => maybeOf(context)!;

  /// Null outside the home screen, for example in the copy of a row being dragged, which
  /// lives in the overlay.
  static TaskActions? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TaskActionsScope>()?.actions;

  TadaRepository get _repo => _ref.read(repositoryProvider);
  Celebrations get _celebrations => _ref.read(celebrationsProvider);
  SnackNotifier get _snack => _ref.read(snackProvider.notifier);

  /// The view on screen.
  HomeView get view => _ref.read(currentViewProvider);

  void showView(HomeView view) =>
      _ref.read(selectedViewProvider.notifier).show(view);

  /// Shows a snackbar.
  void snack(String text, {String? action, VoidCallback? onAction}) =>
      _snack.show(text, action: action, onAction: onAction);

  /// Ticks [task] off from a check at [origin] (global): the row holds a moment, the
  /// celebration plays, and a snackbar offers Undo.
  void complete(Task task, Offset origin) {
    final result = _repo.complete(task.id);
    if (result == null) return;
    final tada = _context.tada;
    final calm = _ref.read(funSettingsProvider).calmIn(_context);
    final color = tada.paint(result.list.color).base;
    final motion = tada.motion;
    _ref
        .read(heldTasksProvider.notifier)
        .hold(
          result.task,
          hold: calm ? motion.calmHold : motion.hold,
          exit: calm ? motion.exit : motion.exitAway + motion.exit,
        );

    // The list's own emoji joins the fountain. (The page's hue sweep at a big combo
    // follows comboStepProvider, which the engine sets here: see HomeScreen.)
    final celebrations = _celebrations;
    celebrations.taskCompletedWithEmoji(
      _context,
      origin: origin,
      color: color,
      emoji: result.list.emoji,
      doneToday: result.doneToday,
      streakDays: result.streakDays,
    );
    final message = celebrations.lastMessage;
    // In Today the moment is an empty Today, in This week an empty week; in a list, an
    // empty list.
    final view = this.view;
    final inToday = view.isToday;
    final cleared = inToday
        ? _ref.read(todayProvider).isEmpty
        : view.isWeek
        ? _ref.read(weekProvider).isEmpty
        : result.listCleared;
    if (cleared) {
      celebrations.listCleared(
        _context,
        listName: inToday
            ? 'Today'
            : view.isWeek
            ? 'This week'
            : result.list.name,
        color: color,
      );
      // The engine says "All done!" over the page for a while (its cleared words: 3.4 s
      // after the balloons' delay; calm mode too); the empty state fades in once they're
      // gone instead of saying it at the same time.
      _ref
          .read(justClearedProvider.notifier)
          .cleared(
            view.isSmart ? view : HomeView.list(result.list.id),
            _ref.read(celebrationStyleProvider).listClearedDelay +
                const Duration(milliseconds: 3400),
          );
    }
    // Where the fun line is a sticker by the row, the snackbar names the task instead.
    _completionSnacks[task.id] = _snack.show(
      tada.look.snackNamesTask ? 'Done: ${task.title}' : message ?? 'Done.',
      action: 'Undo',
      onAction: () => uncomplete(result.task, origin),
    );
  }

  /// Unticks [task] (from its check, Completed, or Undo).
  void uncomplete(Task task, Offset origin) {
    _ref.read(heldTasksProvider.notifier).release(task.id);
    _ref.read(justClearedProvider.notifier).reset();
    final snackId = _completionSnacks.remove(task.id);
    if (snackId != null) _snack.hide(snackId);
    if (_repo.uncomplete(task.id) == null) return;
    _celebrations.taskUncompleted(_context, origin: origin);
  }

  /// Deletes [task], with Undo.
  void delete(Task task) {
    _ref.read(heldTasksProvider.notifier).release(task.id);
    final removed = _repo.deleteTask(task.id);
    if (removed.tasks.isEmpty) return;
    _snack.show(
      'Task deleted',
      action: 'Undo',
      onAction: () => _repo.restore(removed),
    );
  }

  /// Adds what [text] says to the current list (from Today or This week: the first list,
  /// due today unless a date was typed). Returns false when there's no title to add.
  bool quickAdd(String text) {
    final parsed = _ref.read(quickAddParserProvider).parse(text);
    if (parsed.title.trim().isEmpty) return false;
    final view = this.view;
    final today = _ref.read(todayDateProvider);
    final Task task;
    if (view.isSmart) {
      task = _repo.addTask(
        listId: parsed.list?.id ?? _ref.read(listsProvider).first.list.id,
        title: parsed.title,
        dueDate: parsed.dueDate ?? today,
        dueTime: parsed.dueTime,
        repeat: parsed.repeat,
      );
    } else {
      task = _repo.addQuickAdd(parsed, listId: view.listId!);
    }

    // Say where it went when it lands out of sight.
    final visible = view.isToday
        ? !task.dueDate!.isAfter(today)
        : view.isWeek
        ? _ref.read(weekProvider).covers(task.dueDate!)
        : task.listId == view.listId;
    final list = _repo.data.list(task.listId);
    if (!visible && list != null) {
      _snack.show(
        'Added to ${listLabel(list)}',
        action: 'Show',
        onAction: () => showView(HomeView.list(list.id)),
      );
    }
    return true;
  }

  /// Moves [task] to list [listId].
  void move(Task task, String listId) {
    if (task.listId == listId) return;
    _repo.moveTask(task.id, listId);
  }

  /// Deletes [list] and its tasks, with Undo.
  void deleteList(TaskList list) {
    if (!_repo.canDeleteList) return;
    final removed = _repo.deleteList(list.id);
    _snack.show(
      'Deleted ${listLabel(list)}',
      action: 'Undo',
      onAction: () {
        _repo.restore(removed);
        showView(HomeView.list(list.id));
      },
    );
  }
}

/// "🛒 Groceries".
String listLabel(TaskList list) =>
    list.emoji.isEmpty ? list.name : '${list.emoji} ${list.name}';

/// Hands [TaskActions] down to the rows.
class TaskActionsScope extends InheritedWidget {
  const TaskActionsScope({
    super.key,
    required this.actions,
    required super.child,
  });

  final TaskActions actions;

  @override
  bool updateShouldNotify(TaskActionsScope oldWidget) =>
      oldWidget.actions != actions;
}
