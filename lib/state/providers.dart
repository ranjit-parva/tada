import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/clock.dart';
import '../data/local_date.dart';
import '../data/models.dart';
import '../data/quick_add.dart';
import '../data/repository.dart';
import '../data/stats.dart';
import '../data/views.dart';
import '../data/week.dart';

/// The clock behind due dates, Today and stats. Tests override it with a [FakeClock].
final clockProvider = Provider<Clock>((ref) => const SystemClock());

/// Tada's data and every change to it: call its methods to change things
/// (`ref.read(repositoryProvider).complete(task.id)`), and watch the providers below to
/// show things.
///
/// `main.dart` overrides it with the device-backed repository. Without an override (in
/// widget tests and previews) it's an in-memory repository with the starter lists, using
/// [clockProvider].
final repositoryProvider = Provider<TadaRepository>((ref) {
  final repository = TadaRepository.inMemory(clock: ref.watch(clockProvider));
  ref.onDispose(repository.close);
  return repository;
});

/// Everything (lists, tasks, completion log) as one immutable snapshot, replaced after
/// every change. The providers below are slices of it; watch those instead when you can.
final tadaDataProvider = NotifierProvider<TadaDataNotifier, TadaData>(
  TadaDataNotifier.new,
);

/// Follows [TadaRepository.changes].
class TadaDataNotifier extends Notifier<TadaData> {
  @override
  TadaData build() {
    final repository = ref.watch(repositoryProvider);
    final subscription = repository.changes.listen((data) => state = data);
    ref.onDispose(subscription.cancel);
    return repository.data;
  }
}

/// Today's date. It moves on at local midnight, so Today, due chips and stats roll over
/// while the app stays open.
final todayDateProvider = NotifierProvider<TodayDateNotifier, LocalDate>(
  TodayDateNotifier.new,
);

/// Checks the date at the next midnight, and at least hourly (time zones change too).
class TodayDateNotifier extends Notifier<LocalDate> {
  Timer? _timer;

  @override
  LocalDate build() {
    final clock = ref.watch(clockProvider);
    ref.onDispose(() => _timer?.cancel());
    _schedule(clock);
    return clock.today();
  }

  void _schedule(Clock clock) {
    _timer?.cancel();
    final now = clock.now();
    final midnight = DateTime(now.year, now.month, now.day + 1);
    var wait = midnight.difference(now) + const Duration(seconds: 1);
    if (wait > const Duration(hours: 1)) wait = const Duration(hours: 1);
    _timer = Timer(wait, () {
      final today = clock.today();
      if (today != state) state = today;
      _schedule(clock);
    });
  }
}

/// Every list with its open and done counts, in display order. Never empty.
final listsProvider = Provider<List<ListSummary>>(
  (ref) => ref.watch(tadaDataProvider).summaries,
);

/// One list, or null once it's deleted.
final listProvider = Provider.autoDispose.family<TaskList?, String>(
  (ref, listId) => ref.watch(tadaDataProvider).list(listId),
);

/// One list's tasks: `open` in the user's order (new on top), `completed` newest first.
final listTasksProvider = Provider.autoDispose.family<ListTasks, String>(
  (ref, listId) => ref.watch(tadaDataProvider).tasksIn(listId),
);

/// One task, or null once it's deleted (for a details sheet).
final taskProvider = Provider.autoDispose.family<Task?, String>(
  (ref, taskId) => ref.watch(tadaDataProvider).task(taskId),
);

/// The Today view: open tasks due today or overdue from every list, overdue first, then
/// by time.
final todayProvider = Provider<TodayView>(
  (ref) => ref.watch(tadaDataProvider).today(ref.watch(todayDateProvider)),
);

/// The This week view: open tasks overdue or due from today through the next six days,
/// from every list, grouped by day (Overdue, then each day that has tasks). Like Today, it
/// moves on at midnight.
final weekProvider = Provider<WeekView>(
  (ref) => ref.watch(tadaDataProvider).week(ref.watch(todayDateProvider)),
);

/// Done today, streak, best streak and total done.
final statsProvider = Provider<Stats>(
  (ref) => ref.watch(tadaDataProvider).stats(ref.watch(todayDateProvider)),
);

/// The quick-add parser, knowing today and the current lists (for `#name`):
/// `ref.read(quickAddParserProvider).parse(text)`, then
/// `ref.read(repositoryProvider).addQuickAdd(parsed, listId: currentListId)`.
final quickAddParserProvider = Provider<QuickAddParser>(
  (ref) => QuickAddParser(
    clock: ref.watch(clockProvider),
    lists: ref.watch(tadaDataProvider.select((data) => data.lists)),
  ),
);
