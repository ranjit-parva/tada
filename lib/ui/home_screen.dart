import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tada/fun/celebrations.dart';
import 'package:tada/fun/combo.dart';
import 'package:tada/fun/fun_settings.dart';
import 'package:tada/state/providers.dart';
import 'package:tada/sync/sync_sheet.dart';
import 'package:tada/theme/tada_theme.dart';
import 'package:tada/ui/actions.dart';
import 'package:tada/ui/header.dart';
import 'package:tada/ui/list_switcher.dart';
import 'package:tada/ui/quick_add_bar.dart';
import 'package:tada/ui/snack.dart';
import 'package:tada/ui/task_list_view.dart';
import 'package:tada/ui/ui_state.dart';
import 'package:tada/update/updates.dart';

/// The one main screen, top to bottom: header, list switcher, tasks (with Completed), and
/// the quick-add bar pinned above the keyboard. The snackbar floats just above the bar.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with SingleTickerProviderStateMixin {
  late final TaskActions _actions = TaskActions(context, ref);

  /// The page's hue sweep (look B's ×5 combo), and the key that keeps the page's state
  /// while the sweep's colour filter wraps it.
  late final AnimationController _sweep = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
  );
  final GlobalKey _pageKey = GlobalKey();

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    // Reading the engine once preloads its sounds.
    ref.read(celebrationsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final tada = context.tada;
    final c = tada.colors;
    final view = ref.watch(currentViewProvider);
    final list = view.isSmart ? null : ref.watch(listProvider(view.listId!));
    final paint = list != null
        ? tada.paint(list.color)
        : view.isWeek
        ? tada.weekPaint
        : tada.todayPaint;

    // The page follows the list: a tint (light) or a glow from the top (dark).
    final glow = view.isToday && c.todayGlow != null
        ? c.todayGlow!
        : [paint.base.withValues(alpha: c.pageGlow)];
    final decoration = BoxDecoration(
      color: tada.page(paint),
      gradient: c.pageGlow <= 0
          ? null
          : LinearGradient(
              begin: Alignment.topCenter,
              end: const Alignment(0, -0.2),
              colors: [for (final g in glow) Color.alphaBlend(g, c.bg), c.bg],
            ),
    );

    // Look B: when quick ticks reach the look's combo step (×5), the page's hue sweeps once
    // around the wheel. Stepping back (an untick) or calm mode never sweeps.
    ref.listen(comboStepProvider, (previous, step) {
      final sweepAt = tada.look.hueSweepAtCombo;
      if (sweepAt != null &&
          step == sweepAt &&
          (previous ?? 0) < step &&
          !ref.read(funSettingsProvider).calmIn(context)) {
        _sweep.forward(from: 0);
      }
    });

    return TaskActionsScope(
      actions: _actions,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: AnimatedBuilder(
          animation: _sweep,
          builder: (context, page) => _sweep.isAnimating
              ? ColorFiltered(
                  colorFilter: ColorFilter.matrix(
                    hueRotation(_sweep.value * 2 * math.pi),
                  ),
                  child: page,
                )
              : page!,
          child: KeyedSubtree(
            key: _pageKey,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeOutCubic,
              decoration: decoration,
              child: SafeArea(
                child: Column(
                  children: [
                    const HomeHeader(),
                    const ListSwitcher(),
                    Expanded(
                      child: Stack(
                        children: [
                          const Positioned.fill(child: TaskListView()),
                          // Android: the daily check for a new release (lib/update/).
                          // Positioned, so its zero size never shrinks the Stack.
                          const Positioned(
                            left: 0,
                            top: 0,
                            child: UpdateWatcher(),
                          ),
                          // The one hint about sync, until it's dismissed (lib/sync/);
                          // at the bottom, so the first task stays in view, and under
                          // the snackbar.
                          Positioned(
                            left: tada.shape.barMargin,
                            right: tada.shape.barMargin,
                            bottom: 6,
                            child: const SyncHint(),
                          ),
                          Positioned(
                            left: tada.shape.barMargin,
                            right: tada.shape.barMargin,
                            bottom: 6,
                            child: const SnackHost(),
                          ),
                        ],
                      ),
                    ),
                    const QuickAddBar(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A colour matrix that turns hues by [radians] and keeps luminance.
List<double> hueRotation(double radians) {
  final cos = math.cos(radians);
  final sin = math.sin(radians);
  const r = 0.213, g = 0.715, b = 0.072;
  return [
    r + cos * (1 - r) - sin * r,
    g - cos * g - sin * g,
    b - cos * b + sin * (1 - b),
    0,
    0,
    r - cos * r + sin * 0.143,
    g + cos * (1 - g) + sin * 0.140,
    b - cos * b - sin * 0.283,
    0,
    0,
    r - cos * r - sin * (1 - r),
    g - cos * g + sin * g,
    b + cos * (1 - b) + sin * b,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
  ];
}
