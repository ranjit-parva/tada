import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'combo.dart';
import 'fun_engine.dart';
import 'fun_haptics.dart';
import 'fun_settings.dart';
import 'fun_sounds.dart';
import 'fun_style.dart';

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

  /// [taskCompleted] with the list's [emoji] ('' for none), which look B mixes into its
  /// fountain. The default ignores the emoji and calls [taskCompleted], so fakes that only
  /// override that keep working.
  void taskCompletedWithEmoji(
    BuildContext context, {
    required Offset origin,
    required Color color,
    required String emoji,
    required int doneToday,
    required int streakDays,
  }) => taskCompleted(
    context,
    origin: origin,
    color: color,
    doneToday: doneToday,
    streakDays: streakDays,
  );

  /// The finger went down on a task's check box: the bubble's squish sound and a light
  /// buzz before the real thing. `TadaCheck(onPressDown: ...)` reports it.
  void checkPressed(BuildContext context, {required Offset origin}) {}

  /// The line chosen for the last [taskCompleted] or [listCleared], such as "Yay! 🎉" or
  /// "Triple! 🔥"; null before the first. Read it right after the call. (In look B the
  /// sticker shows it; the screens don't need it.)
  String? get lastMessage => null;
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

/// The app's celebration engine ([FunEngine]); widgets call
/// `ref.read(celebrationsProvider).taskCompleted(...)`. Reading it once at startup preloads
/// the sounds. Tests can swap it with `celebrationsProvider.overrideWithValue(...)` in a
/// `ProviderScope`.
final celebrationsProvider = Provider<Celebrations>((ref) {
  // Keep the settings alive and loading from storage from the start.
  ref.listen(funSettingsProvider, (_, _) {});
  return FunEngine(
    settings: () => ref.read(funSettingsProvider),
    style: () => ref.read(celebrationStyleProvider),
    sounds: ref.watch(funSoundsProvider),
    haptics: ref.watch(funHapticsProvider),
    onComboStep: (step) => ref.read(comboStepProvider.notifier).set(step),
  );
});
