import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'calm.dart';

/// The celebration settings: sound, haptics and calm mode.
@immutable
class FunSettings {
  const FunSettings({this.sound = true, this.haptics = true, this.calm});

  /// Play sounds.
  final bool sound;

  /// Buzz on Android (nothing on the web).
  final bool haptics;

  /// Calm mode: no particles or overlays, short motion, soft sounds. Null follows the
  /// platform's reduce-motion setting; true or false is the user's explicit choice.
  final bool? calm;

  /// Whether calm mode is on here: the user's choice, or else the platform's setting.
  bool calmIn(BuildContext context) => resolveCalm(context, calm);

  /// A copy with some fields replaced. Pass `calm: () => null` to follow the platform again.
  FunSettings copyWith({bool? sound, bool? haptics, bool? Function()? calm}) =>
      FunSettings(
        sound: sound ?? this.sound,
        haptics: haptics ?? this.haptics,
        calm: calm == null ? this.calm : calm(),
      );

  @override
  bool operator ==(Object other) =>
      other is FunSettings &&
      other.sound == sound &&
      other.haptics == haptics &&
      other.calm == calm;

  @override
  int get hashCode => Object.hash(sound, haptics, calm);

  @override
  String toString() =>
      'FunSettings(sound: $sound, haptics: $haptics, calm: $calm)';
}

/// Holds [FunSettings] and keeps them in `shared_preferences` (browser storage on the web).
///
/// Starts with the defaults and swaps in the saved values a moment later; a change made
/// before they arrive wins over them.
class FunSettingsNotifier extends Notifier<FunSettings> {
  static const _soundKey = 'fun.sound';
  static const _hapticsKey = 'fun.haptics';
  static const _calmKey = 'fun.calm';

  final Set<String> _touched = {};

  @override
  FunSettings build() {
    _load();
    return const FunSettings();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!ref.mounted) return;
      state = FunSettings(
        sound: _touched.contains(_soundKey)
            ? state.sound
            : prefs.getBool(_soundKey) ?? true,
        haptics: _touched.contains(_hapticsKey)
            ? state.haptics
            : prefs.getBool(_hapticsKey) ?? true,
        calm: _touched.contains(_calmKey)
            ? state.calm
            : prefs.getBool(_calmKey),
      );
    } catch (_) {
      // No storage (tests, private windows): keep the defaults.
    }
  }

  Future<void> _save(String key, bool? value) async {
    _touched.add(key);
    try {
      final prefs = await SharedPreferences.getInstance();
      value == null ? await prefs.remove(key) : await prefs.setBool(key, value);
    } catch (_) {
      // Not saved; the setting still holds for this session.
    }
  }

  /// Turns sounds on or off.
  Future<void> setSound(bool on) {
    state = state.copyWith(sound: on);
    return _save(_soundKey, on);
  }

  /// Turns haptics on or off.
  Future<void> setHaptics(bool on) {
    state = state.copyWith(haptics: on);
    return _save(_hapticsKey, on);
  }

  /// Sets calm mode: true or false, or null to follow the platform's reduce-motion setting.
  Future<void> setCalm(bool? on) {
    state = state.copyWith(calm: () => on);
    return _save(_calmKey, on);
  }
}

/// The celebration settings. Watch it for the toggles; `ref.read(funSettingsProvider.notifier)`
/// changes them.
final funSettingsProvider = NotifierProvider<FunSettingsNotifier, FunSettings>(
  FunSettingsNotifier.new,
);
