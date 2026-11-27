import 'dart:ui' show lerpDouble;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tada/data/data.dart';
import 'package:tada/state/providers.dart';
import 'package:tada/theme/tada_look.dart';
import 'package:tada/theme/tada_theme.dart';
import 'package:tada/ui/task_tile.dart';
import 'package:tada/ui/ui_state.dart';
import 'package:tada/ui/week_list.dart';

/// The tasks of the current view: open ones (drag to reorder in a list), an empty state,
/// and "Completed (n)", collapsed until tapped.
class TaskListView extends ConsumerWidget {
  const TaskListView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(currentViewProvider);
    final rows = ref.watch(viewTasksProvider(view));
    final held = ref.watch(heldTasksProvider);
    final data = ref.watch(tadaDataProvider);
    final completedOpen = ref.watch(completedOpenProvider);
    final tada = context.tada;
    final c = tada.colors;
    final open = rows.open;
    final completed = rows.completed;

    TaskTile tile(Task task, {int? reorderIndex, bool divider = true}) =>
        TaskTile(
          key: ValueKey(task.id),
          task: task,
          list: data.list(task.listId),
          inToday: view.isSmart,
          leaving: held[task.id]?.leaving ?? false,
          reorderIndex: reorderIndex,
          divider: divider,
        );

    return CustomScrollView(
      key: PageStorageKey(
        'tasks-${view.listId ?? (view.isWeek ? 'week' : 'today')}',
      ),
      slivers: [
        SliverToBoxAdapter(
          child: SizedBox(height: tada.look.rows == RowStyle.card ? 8 : 4),
        ),
        if (open.isEmpty)
          SliverToBoxAdapter(
            child: EmptyState(view: view, allDone: completed.isNotEmpty),
          )
        else if (view.isWeek)
          WeekSliver(tasks: open, tile: tile)
        else if (view.isToday)
          SliverList.builder(
            itemCount: open.length,
            itemBuilder: (context, i) =>
                tile(open[i], divider: i < open.length - 1),
          )
        else
          SliverReorderableList(
            itemCount: open.length,
            itemBuilder: (context, i) =>
                tile(open[i], reorderIndex: i, divider: i < open.length - 1),
            onReorderItem: (from, to) {
              final ids = [for (final task in open) task.id];
              ids.insert(to, ids.removeAt(from));
              ref.read(repositoryProvider).reorderTasks(view.listId!, [
                for (final id in ids)
                  if (data.task(id)?.done == false) id,
              ]);
            },
            proxyDecorator: (child, index, animation) => AnimatedBuilder(
              animation: animation,
              builder: (context, child) {
                final t = Curves.easeInOut.transform(animation.value);
                if (tada.look.rows == RowStyle.card) {
                  // A card is raised already: lift it a little more rather than
                  // boxing it in a full-width sheet.
                  return Transform.scale(
                    scale: lerpDouble(1, 1.03, t)!,
                    child: Material(
                      type: MaterialType.transparency,
                      child: child,
                    ),
                  );
                }
                return Material(
                  color: c.surface,
                  elevation: lerpDouble(0, 8, t)!,
                  shadowColor: Colors.black.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(12),
                  child: child,
                );
              },
              child: child,
            ),
          ),
        if (completed.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: CompletedHeader(
              count: completed.length,
              open: completedOpen,
              onTap: () => ref.read(completedOpenProvider.notifier).toggle(),
            ),
          ),
          if (completedOpen)
            SliverList.builder(
              itemCount: completed.length,
              itemBuilder: (context, i) => tada.look.compactDone
                  ? DoneTile(
                      key: ValueKey(completed[i].id),
                      task: completed[i],
                      list: data.list(completed[i].listId),
                      inToday: view.isSmart,
                    )
                  : tile(completed[i], divider: i < completed.length - 1),
            ),
        ],
        // Room for the snackbar above the quick-add bar.
        const SliverToBoxAdapter(child: SizedBox(height: 88)),
      ],
    );
  }
}

/// One friendly line when there's nothing to show. Right after the last task goes, it waits
/// for the celebration's own "All done!" to finish, then fades in.
class EmptyState extends ConsumerWidget {
  const EmptyState({super.key, required this.view, required this.allDone});

  final HomeView view;

  /// The list has finished tasks, just no open ones.
  final bool allDone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final quiet = ref.watch(justClearedProvider) == view;
    return AnimatedOpacity(
      opacity: quiet ? 0 : 1,
      duration: const Duration(milliseconds: 500),
      curve: Curves.easeOut,
      child: _content(context),
    );
  }

  Widget _content(BuildContext context) {
    final tada = context.tada;
    final c = tada.colors;
    final titleStyle = tada.text.emptyTitleStyle;
    // A look with a big title says it in two lines; otherwise one.
    final (emoji, title, line) = view.isWeek
        ? ('🏝️', 'Nothing due this week', 'Enjoy the quiet.')
        : switch ((view.isToday, allDone)) {
            (true, _) => ('☀️', 'Nothing due today', 'Enjoy it.'),
            (false, true) => ('🎉', 'All done! 🎈', 'Treat yourself.'),
            (false, false) => ('🌱', 'Nothing here yet', 'Add a task below.'),
          };
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 72, 32, 48),
      child: Column(
        children: [
          Text(
            emoji,
            style: TextStyle(
              fontSize: titleStyle == null ? 44 : 56,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 14),
          if (titleStyle != null) ...[
            Text(
              title,
              key: const ValueKey('empty-state'),
              textAlign: TextAlign.center,
              style: titleStyle.copyWith(color: c.ink),
            ),
            const SizedBox(height: 6),
            Text(
              line,
              textAlign: TextAlign.center,
              style: tada.text.emptyStyle.copyWith(color: c.ink2),
            ),
          ] else
            Text(
              '$title. $line',
              key: const ValueKey('empty-state'),
              textAlign: TextAlign.center,
              style: tada.text.emptyStyle.copyWith(color: c.ink2),
            ),
        ],
      ),
    );
  }
}

/// "Completed (n)" with a chevron; the count bumps when it goes up.
class CompletedHeader extends StatefulWidget {
  const CompletedHeader({
    super.key,
    required this.count,
    required this.open,
    required this.onTap,
  });

  final int count;
  final bool open;
  final VoidCallback onTap;

  @override
  State<CompletedHeader> createState() => _CompletedHeaderState();
}

class _CompletedHeaderState extends State<CompletedHeader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _bump = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
  );
  static final Animatable<double> _scale = TweenSequence([
    TweenSequenceItem(
      tween: Tween(
        begin: 1.0,
        end: 1.2,
      ).chain(CurveTween(curve: Curves.easeOut)),
      weight: 40,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: 1.2,
        end: 1.0,
      ).chain(CurveTween(curve: Curves.easeInOutCubic)),
      weight: 60,
    ),
  ]);

  @override
  void didUpdateWidget(CompletedHeader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.count > oldWidget.count) _bump.forward(from: 0);
  }

  @override
  void dispose() {
    _bump.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tada = context.tada;
    final c = tada.colors;
    final style = tada.text.sectionStyle.copyWith(color: c.ink2);
    return Semantics(
      button: true,
      expanded: widget.open,
      child: InkWell(
        onTap: widget.onTap,
        child: Padding(
          padding: tada.look.rows == RowStyle.card
              ? EdgeInsets.fromLTRB(tada.shape.rowInset + 8, 12, 16, 10)
              : EdgeInsets.fromLTRB(tada.shape.pagePadding, 18, 16, 14),
          child: Align(
            alignment: Alignment.centerLeft,
            child: ScaleTransition(
              scale: _bump.drive(_scale),
              alignment: Alignment.centerLeft,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Completed (${widget.count})', style: style),
                  const SizedBox(width: 4),
                  AnimatedRotation(
                    turns: widget.open ? 0.5 : 0,
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    child: Icon(
                      Icons.expand_more_rounded,
                      size: 20,
                      color: c.ink2,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
