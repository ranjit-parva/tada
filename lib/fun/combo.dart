import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Counts completions that come in quick succession: a combo.
///
/// Each [hit] within [window] of the previous one raises the step by one, up to [maxStep];
/// a slower one starts again at step 1 (no combo). [undo] takes the last hit back, so an
/// untick followed by a quick re-tick keeps the combo where it was.
class ComboTracker {
  /// [clock] returns a monotonic time; tests pass a fake one.
  ComboTracker({
    this.window = const Duration(seconds: 3),
    this.maxStep = 8,
    Duration Function()? clock,
  }) : _clock = clock ?? _monotonic;

  /// How soon the next completion must come to raise the step.
  Duration window;

  /// The highest step; further quick completions stay there.
  int maxStep;

  final Duration Function() _clock;
  int _step = 0;
  Duration? _last;

  static final Stopwatch _watch = Stopwatch()..start();
  static Duration _monotonic() => _watch.elapsed;

  /// The step of the last hit: 0 before any, 1 for a lone completion, 2 for x2, and so on.
  int get step => _step;

  /// Whether a completion now would raise the step.
  bool get isLive {
    final last = _last;
    return last != null && _step > 0 && _clock() - last <= window;
  }

  /// What is left of the window for the next hit, for a draining timer bar.
  Duration get remaining {
    final last = _last;
    if (last == null || _step == 0) return Duration.zero;
    final left = window - (_clock() - last);
    return left.isNegative ? Duration.zero : left;
  }

  /// Records a completion and returns its step.
  int hit() {
    final now = _clock();
    final last = _last;
    final quick = last != null && now - last <= window;
    _step = quick ? math.min(_step + 1, maxStep) : 1;
    _last = now;
    return _step;
  }

  /// Takes the last completion back (the task was unticked).
  void undo() {
    if (_step > 0) _step--;
  }

  /// Forgets everything.
  void reset() {
    _step = 0;
    _last = null;
  }
}

/// The combo step of the latest tick: 0 before any, 1 for a lone tick, 2 for x2, up to 8;
/// an untick steps it back. The engine sets it; the screens may listen, for example to
/// sweep the page's hue when it reaches 5:
///
/// ```dart
/// ref.listen(comboStepProvider, (_, step) { if (step == 5) sweepHue(); });
/// ```
final comboStepProvider = NotifierProvider<ComboStepNotifier, int>(
  ComboStepNotifier.new,
);

/// Holds [comboStepProvider].
class ComboStepNotifier extends Notifier<int> {
  @override
  int build() => 0;

  /// Sets the step (the engine calls it).
  void set(int step) => state = step;
}
