import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tada/theme/looks.dart';
import 'package:tada/theme/tada_theme.dart';
import 'package:tada/theme/theme_mode.dart';
import 'package:tada/ui/home_screen.dart';
import 'package:tada/ui/phone_frame.dart';

/// The root widget: the look's light and dark themes, the saved theme mode, and the home
/// screen inside a phone-width frame.
class TadaApp extends ConsumerWidget {
  const TadaApp({super.key, this.navigatorKey});

  /// For scripted screenshots and tests that open sheets from outside.
  final GlobalKey<NavigatorState>? navigatorKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final look = ref.watch(lookProvider);
    return MaterialApp(
      title: 'Tada',
      debugShowCheckedModeBanner: false,
      navigatorKey: navigatorKey,
      theme: buildTadaTheme(look, Brightness.light),
      darkTheme: buildTadaTheme(look, Brightness.dark),
      themeMode: ref.watch(themeModeProvider),
      builder: (context, child) => PhoneFrame(child: child!),
      home: const HomeScreen(),
    );
  }
}
