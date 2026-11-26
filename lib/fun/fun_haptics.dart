import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// How strong a buzz.
enum FunHaptic {
  /// The faintest click, for touching a check box or unticking.
  selection,

  /// A light tap, for an ordinary completion.
  light,

  /// A firmer tap, for combos.
  medium,

  /// The strongest, for the jackpot.
  heavy,
}

/// Buzzes the phone. Fire and forget: never throws, never waits.
abstract class FunHaptics {
  const FunHaptics();

  /// Plays [haptic].
  void play(FunHaptic haptic);
}

/// Flutter's [HapticFeedback] on phones; nothing on the web (Chrome on a Mac cannot buzz,
/// and asking before a tap only logs warnings).
class PlatformFunHaptics extends FunHaptics {
  const PlatformFunHaptics();

  @override
  void play(FunHaptic haptic) {
    if (kIsWeb) return;
    final Future<void> buzz = switch (haptic) {
      FunHaptic.selection => HapticFeedback.selectionClick(),
      FunHaptic.light => HapticFeedback.lightImpact(),
      FunHaptic.medium => HapticFeedback.mediumImpact(),
      FunHaptic.heavy => HapticFeedback.heavyImpact(),
    };
    buzz.catchError((Object _) {});
  }
}

/// The haptics player. Tests override it with a recording one.
final funHapticsProvider = Provider<FunHaptics>(
  (ref) => const PlatformFunHaptics(),
);
