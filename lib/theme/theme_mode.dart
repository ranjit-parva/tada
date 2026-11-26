import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Light, dark or follow the system; kept in `shared_preferences` under `ui.themeMode`.
///
/// Starts with [ThemeMode.system] and swaps in the saved choice a moment later; a choice
/// made before it arrives wins.
class ThemeModeNotifier extends Notifier<ThemeMode> {
  static const key = 'ui.themeMode';

  bool _touched = false;

  @override
  ThemeMode build() {
    _load();
    return ThemeMode.system;
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!ref.mounted || _touched) return;
      final saved = prefs.getString(key);
      state = ThemeMode.values.firstWhere(
        (mode) => mode.name == saved,
        orElse: () => ThemeMode.system,
      );
    } catch (_) {
      // No storage (tests, private windows): follow the system.
    }
  }

  /// Sets and saves the theme mode.
  Future<void> set(ThemeMode mode) async {
    _touched = true;
    state = mode;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, mode.name);
    } catch (_) {
      // Not saved; the choice still holds for this session.
    }
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);
