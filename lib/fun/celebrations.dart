import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The contract between the screens (T4, `lib/ui/`), which call it, and the fun engine
/// (T5, `lib/fun/`), which implements it.
///
/// Calls are fire-and-forget: they return at once and must never throw. Read what you need
/// from `context` synchronously (for example `Overlay.of(context)`): the task's row may be
/// gone a frame later.
///
/// Extend this class rather than implement it. T4 and T5 may add members, additively, with
/// a default body here so existing implementations keep compiling.
abstract class Celebrations {
  const Celebrations();

  /// A task was ticked off.
  ///
  /// [origin] is where effects start, in global coordinates: usually the centre of the
  /// task's check box, `box.localToGlobal(box.size.center(Offset.zero))`. [color] is the
  /// list's colour, [doneToday] counts tasks finished today including this one, and
  /// [streakDays] counts days in a row with at least one finished task, including today.
  void taskCompleted(
    BuildContext context, {
    required Offset origin,
    required Color color,
    required int doneToday,
    required int streakDays,
  });

  /// A finished task was unticked again (or its completion undone). Keep it small.
  void taskUncompleted(BuildContext context, {required Offset origin});

  /// The last open task in a list was finished. Called right after [taskCompleted] for
  /// that task.
  void listCleared(
    BuildContext context, {
    required String listName,
    required Color color,
  });
}

/// Celebrates nothing: the default until T5's engine lands, and handy in tests.
class NoopCelebrations extends Celebrations {
  const NoopCelebrations();

  @override
  void taskCompleted(
    BuildContext context, {
    required Offset origin,
    required Color color,
    required int doneToday,
    required int streakDays,
  }) {}

  @override
  void taskUncompleted(BuildContext context, {required Offset origin}) {}

  @override
  void listCleared(
    BuildContext context, {
    required String listName,
    required Color color,
  }) {}
}

/// The app's celebration engine. T5 makes it return the real one; widgets call
/// `ref.read(celebrationsProvider).taskCompleted(...)`. Tests can swap it with
/// `celebrationsProvider.overrideWithValue(...)` in a `ProviderScope`.
final celebrationsProvider = Provider<Celebrations>(
  (ref) => const NoopCelebrations(),
);
