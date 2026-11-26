import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tada/fun/celebrations.dart';
import 'package:tada/state/providers.dart';
import 'package:tada/theme/tada_theme.dart';
import 'package:tada/ui/actions.dart';
import 'package:tada/ui/header.dart';
import 'package:tada/ui/list_switcher.dart';
import 'package:tada/ui/quick_add_bar.dart';
import 'package:tada/ui/snack.dart';
import 'package:tada/ui/task_list_view.dart';
import 'package:tada/ui/ui_state.dart';

/// The one main screen, top to bottom: header, list switcher, tasks (with Completed), and
/// the quick-add bar pinned above the keyboard. The snackbar floats just above the bar.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  late final TaskActions _actions = TaskActions(context, ref);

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
    var background = c.bg;
    if (tada.look.pageFollowsList) {
      final view = ref.watch(currentViewProvider);
      final list = view.isToday ? null : ref.watch(listProvider(view.listId!));
      if (list != null) {
        background = Color.alphaBlend(
          tada.paint(list.color).base.withValues(alpha: c.isDark ? 0.12 : 0.10),
          c.bg,
        );
      }
    }

    return TaskActionsScope(
      actions: _actions,
      child: Scaffold(
        backgroundColor: background,
        body: SafeArea(
          child: Column(
            children: [
              const HomeHeader(),
              const ListSwitcher(),
              Expanded(
                child: Stack(
                  children: [
                    const Positioned.fill(child: TaskListView()),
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
    );
  }
}
