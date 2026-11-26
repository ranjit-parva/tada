import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tada/data/data.dart';
import 'package:tada/fun/celebrations.dart';
import 'package:tada/fun/check_circle.dart';
import 'package:tada/fun/fun_settings.dart';
import 'package:tada/fun/strike_text.dart';
import 'package:tada/state/providers.dart';
import 'package:tada/theme/tada_look.dart';
import 'package:tada/theme/tada_theme.dart';
import 'package:tada/ui/actions.dart';
import 'package:tada/ui/chips.dart';
import 'package:tada/ui/task_details_sheet.dart';

/// One task: its check, its title (struck through when done), one line of notes and its
/// chips. Tap opens the details; swipe either way deletes (with Undo); a long press drags
/// it when [reorderIndex] is set.
class TaskTile extends ConsumerStatefulWidget {
  const TaskTile({
    super.key,
    required this.task,
    required this.list,
    this.showList = false,
    this.leaving = false,
    this.reorderIndex,
    this.divider = true,
  });

  final Task task;

  /// The task's list (its paint, and the chip in Today).
  final TaskList? list;

  /// Show the list as a chip (in Today).
  final bool showList;

  /// The row is collapsing out (a finished task moving to Completed).
  final bool leaving;

  /// The row's index in a reorderable list, or null when it can't be dragged.
  final int? reorderIndex;

  /// Draw the hairline under a flat row.
  final bool divider;

  @override
  ConsumerState<TaskTile> createState() => _TaskTileState();
}

class _TaskTileState extends ConsumerState<TaskTile>
    with SingleTickerProviderStateMixin {
  late final AnimationController _exit = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
  );
  late final Animation<double> _remaining = ReverseAnimation(
    CurvedAnimation(parent: _exit, curve: Curves.easeInOutCubic),
  );

  @override
  void initState() {
    super.initState();
    if (widget.leaving) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _leave());
    }
  }

  @override
  void didUpdateWidget(TaskTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.leaving && !oldWidget.leaving) _leave();
    if (!widget.leaving && oldWidget.leaving) _exit.value = 0;
  }

  void _leave() {
    if (!mounted) return;
    _exit.duration = context.tada.motion.exit;
    _exit.forward();
  }

  @override
  void dispose() {
    _exit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tada = context.tada;
    final c = tada.colors;
    final shape = tada.shape;
    final task = widget.task;
    final list = widget.list;
    final paint = tada.paint(list?.color ?? ListColor.violet);
    final calm = ref.watch(funSettingsProvider.select((s) => s.calm));
    final today = ref.watch(todayDateProvider);
    // Null in the dragged copy of the row, which lives in the overlay.
    final actions = TaskActions.maybeOf(context);
    final card = tada.look.rows == RowStyle.card;

    final chips = taskChips(
      context,
      task,
      today: today,
      showList: widget.showList ? list : null,
    );
    final titleTop = (shape.rowMinHeight - 22) / 2;

    Widget content = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: shape.hairlineInset,
          height: shape.rowMinHeight,
          child: Center(
            child: TadaCheck(
              value: task.done,
              color: paint.base,
              idleColor: c.checkIdle,
              checkColor: paint.onBase,
              size: shape.checkSize,
              strokeWidth: shape.checkStroke,
              cornerRadius: shape.checkCornerRadius,
              calm: calm,
              semanticLabel: task.title,
              onPressDown: (origin) => ref
                  .read(celebrationsProvider)
                  .checkPressed(context, origin: origin),
              onChanged: (done, origin) {
                if (actions == null) return;
                done
                    ? actions.complete(task, origin)
                    : actions.uncomplete(task, origin);
              },
            ),
          ),
        ),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(
              top: titleTop,
              bottom: chips.isEmpty && task.notes.isEmpty ? titleTop : 14,
              right: 16,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StrikeText(
                  task.title,
                  struck: task.done,
                  style: tada.text.taskTitleStyle.copyWith(color: c.ink),
                  struckColor: c.ink3,
                  lineColor: c.ink3,
                  maxLines: 2,
                  calm: calm,
                ),
                if (task.notes.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      task.notes.replaceAll('\n', ' '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tada.text.notesStyle.copyWith(
                        color: task.done ? c.ink3 : c.ink2,
                      ),
                    ),
                  ),
                if (chips.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Opacity(
                      opacity: task.done ? 0.6 : 1,
                      child: Wrap(spacing: 6, runSpacing: 6, children: chips),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );

    content = Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: actions == null
            ? null
            : () => showTaskDetails(context, actions, task.id),
        child: content,
      ),
    );

    if (card) {
      content = Container(
        margin: EdgeInsets.symmetric(
          horizontal: shape.rowInset,
          vertical: shape.rowGap / 2,
        ),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(shape.rowRadius),
          boxShadow: [
            BoxShadow(
              color: c.shadow,
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: content,
      );
    } else if (widget.divider) {
      content = DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: _Hairline(c.line, shape.hairlineInset),
        child: content,
      );
    }

    if (widget.reorderIndex != null) {
      content = ReorderableDelayedDragStartListener(
        index: widget.reorderIndex!,
        child: content,
      );
    }

    content = Dismissible(
      key: ValueKey('dismiss-${task.id}'),
      background: _SwipeBackground(alignment: Alignment.centerLeft),
      secondaryBackground: _SwipeBackground(alignment: Alignment.centerRight),
      onDismissed: (_) => actions?.delete(task),
      child: content,
    );

    return SizeTransition(
      sizeFactor: _remaining,
      alignment: Alignment.topCenter,
      child: FadeTransition(opacity: _remaining, child: content),
    );
  }
}

/// The red strip a swiped row uncovers.
class _SwipeBackground extends StatelessWidget {
  const _SwipeBackground({required this.alignment});

  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final c = context.tada.colors;
    return ColoredBox(
      color: c.dangerFill,
      child: Align(
        alignment: alignment,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Icon(Icons.delete_outline_rounded, color: c.danger),
        ),
      ),
    );
  }
}

/// A hairline along the bottom, starting [inset] from the left.
class _Hairline extends Decoration {
  const _Hairline(this.color, this.inset);

  final Color color;
  final double inset;

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) =>
      _HairlinePainter(this);
}

class _HairlinePainter extends BoxPainter {
  _HairlinePainter(this.decoration);

  final _Hairline decoration;

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final size = configuration.size!;
    final y = offset.dy + size.height - 0.5;
    canvas.drawLine(
      Offset(offset.dx + decoration.inset, y),
      Offset(offset.dx + size.width, y),
      Paint()
        ..color = decoration.color
        ..strokeWidth = 1,
    );
  }
}
