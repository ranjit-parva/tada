import 'dart:ui' show lerpDouble;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tada/data/data.dart';
import 'package:tada/fun/celebrations.dart';
import 'package:tada/fun/check_circle.dart';
import 'package:tada/fun/fun_settings.dart';
import 'package:tada/fun/jelly_card.dart';
import 'package:tada/fun/strike_text.dart';
import 'package:tada/state/providers.dart';
import 'package:tada/theme/tada_look.dart';
import 'package:tada/theme/tada_theme.dart';
import 'package:tada/ui/actions.dart';
import 'package:tada/ui/chips.dart';
import 'package:tada/ui/task_details_sheet.dart';

/// One task: its check, its title (struck through when done), one line of notes and its
/// chips, as a flat row or a card ([RowStyle]). Tap opens the details; swipe either way
/// deletes (with Undo). When [reorderIndex] is set it can be dragged to a new place: by its
/// grip, which shows while a mouse is over it (desktop and the web on a computer), or by a
/// long press anywhere on it (phones). When [leaving] turns true it goes away as the look
/// says ([TadaMotion]) and its gap closes.
class TaskTile extends ConsumerStatefulWidget {
  const TaskTile({
    super.key,
    required this.task,
    required this.list,
    this.inToday = false,
    this.leaving = false,
    this.reorderIndex,
    this.divider = true,
  });

  final Task task;

  /// The task's list (its paint, and its marker in Today).
  final TaskList? list;

  /// Shown in Today: mark which list the task is from.
  final bool inToday;

  /// The row is leaving (a finished task moving to Completed).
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
  late final AnimationController _exit = AnimationController(vsync: this);

  /// The part of [_exit] spent going away (the rest closes the gap).
  double _awayShare = 0;
  Curve _awayCurve = Curves.easeInBack;

  /// A mouse is over the row: its grip shows.
  bool _hovered = false;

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
    final motion = context.tada.motion;
    final calm = ref.read(funSettingsProvider).calmIn(context);
    final away = calm ? Duration.zero : motion.exitAway;
    final total = away + motion.exit;
    _awayShare = total == Duration.zero
        ? 0
        : away.inMicroseconds / total.inMicroseconds;
    _awayCurve = motion.exitAwayCurve;
    _exit.duration = total;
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
    final look = tada.look;
    final task = widget.task;
    final list = widget.list;
    final paint = tada.paint(list?.color ?? ListColor.violet);
    final calm = ref.watch(funSettingsProvider.select((s) => s.calm));
    final today = ref.watch(todayDateProvider);
    // Null in the dragged copy of the row, which lives in the overlay.
    final actions = TaskActions.maybeOf(context);
    final card = look.rows == RowStyle.card;
    final markerEmoji =
        widget.inToday &&
        look.todayListMarker == TodayListMarker.emoji &&
        (list?.emoji.isNotEmpty ?? false);

    final chips = taskChips(
      context,
      task,
      today: today,
      paint: paint,
      showList: widget.inToday && !markerEmoji ? list : null,
    );

    final check = TadaCheck(
      value: task.done,
      color: paint.base,
      idleColor: look.checkIdleUsesList ? paint.base : c.checkIdle,
      checkColor: paint.onBase,
      size: tada.shape.checkSize,
      tapTargetSize: 44,
      strokeWidth: tada.shape.checkStroke,
      cornerRadius: tada.shape.checkCornerRadius,
      calm: calm,
      semanticLabel: task.title,
      onPressDown: (origin) =>
          ref.read(celebrationsProvider).checkPressed(context, origin: origin),
      onChanged: (done, origin) {
        if (actions == null) return;
        done
            ? actions.complete(task, origin)
            : actions.uncomplete(task, origin);
      },
    );

    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        StrikeText(
          task.title,
          struck: task.done,
          style: tada.text.taskTitleStyle.copyWith(color: c.ink),
          struckColor: c.ink3,
          lineColor: look.strikeTint == null
              ? c.ink3
              : paint.base.withValues(alpha: look.strikeTint),
          thickness: look.strikeThickness,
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
            padding: EdgeInsets.only(top: card ? 5 : 6),
            child: Opacity(
              opacity: task.done ? 0.6 : 1,
              child: Wrap(spacing: 6, runSpacing: 6, children: chips),
            ),
          ),
      ],
    );

    // A mouse drags by the grip (the dragged copy, without actions, keeps it showing).
    final grip =
        widget.reorderIndex != null && hasMouse(Theme.of(context).platform)
        ? DragGrip(
            index: widget.reorderIndex!,
            visible: _hovered || actions == null,
          )
        : null;

    final Widget content;
    if (card) {
      content = _cardContent(
        tada,
        check,
        text,
        markerEmoji ? list!.emoji : null,
        grip,
      );
    } else {
      content = _flatContent(tada, check, text, chips.isNotEmpty, grip);
    }

    Widget tile = Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: actions == null
            ? null
            : () => showTaskDetails(context, actions, task.id),
        borderRadius: card ? BorderRadius.circular(tada.shape.rowRadius) : null,
        child: content,
      ),
    );

    if (card) {
      tile = JellyCard(
        done: task.done,
        tint: paint.base,
        calm: calm,
        borderRadius: BorderRadius.circular(tada.shape.rowRadius),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(tada.shape.rowRadius),
            boxShadow: tada.cardShadows(paint),
          ),
          child: tile,
        ),
      );
      tile = Padding(
        padding: EdgeInsets.fromLTRB(
          tada.shape.rowInset,
          0,
          tada.shape.rowInset,
          tada.shape.rowGap,
        ),
        child: tile,
      );
    } else if (widget.divider) {
      tile = DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: _Hairline(c.line, tada.shape.hairlineInset),
        child: tile,
      );
    }

    if (grip != null) {
      tile = MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: tile,
      );
    }
    if (widget.reorderIndex != null) {
      tile = ReorderableDelayedDragStartListener(
        index: widget.reorderIndex!,
        child: tile,
      );
    }

    tile = Dismissible(
      key: ValueKey('dismiss-${task.id}'),
      background: _SwipeBackground(alignment: Alignment.centerLeft, card: card),
      secondaryBackground: _SwipeBackground(
        alignment: Alignment.centerRight,
        card: card,
      ),
      onDismissed: (_) => actions?.delete(task),
      child: tile,
    );

    return AnimatedBuilder(
      animation: _exit,
      child: tile,
      builder: (context, child) {
        final t = _exit.value;
        final share = _awayShare;
        final away = share <= 0
            ? 0.0
            : _awayCurve.transform((t / share).clamp(0.0, 1.0));
        final close = share >= 1
            ? 0.0
            : Curves.easeInOutCubic.transform(
                ((t - share) / (1 - share)).clamp(0.0, 1.0),
              );
        final motion = tada.motion;
        final opacity = share > 0 ? 1 - away : 1 - close;
        Widget out = Opacity(opacity: opacity.clamp(0.0, 1.0), child: child);
        if (share > 0 && away != 0) {
          out = Transform.translate(
            offset: Offset(0, motion.exitDrop * away),
            child: Transform.scale(
              scale: lerpDouble(1, motion.exitScale, away)!,
              child: out,
            ),
          );
        }
        // Clipped only while it leaves: at rest the card's shadow may fall past the row.
        return ClipRect(
          clipBehavior: t > 0 ? Clip.hardEdge : Clip.none,
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: 1 - close,
            child: out,
          ),
        );
      },
    );
  }

  /// A card: padding, the check and the text centred against each other, and in Today the
  /// list's emoji at the right.
  Widget _cardContent(
    TadaTheme tada,
    Widget check,
    Widget text,
    String? emoji,
    Widget? grip,
  ) {
    final shape = tada.shape;
    // The check's tap target (44) reaches into the padding around the visible circle.
    final spill = (44 - shape.checkSize) / 2;
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: (shape.rowPadding - spill).clamp(0.0, 99.0),
        vertical: (shape.rowPadding - spill).clamp(0.0, 99.0),
      ),
      child: Row(
        children: [
          SizedBox.square(dimension: 44, child: Center(child: check)),
          SizedBox(width: (shape.rowContentGap - spill).clamp(0.0, 99.0)),
          Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: spill),
              child: text,
            ),
          ),
          if (emoji != null)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Text(emoji, style: const TextStyle(fontSize: 20)),
            ),
          grip ?? SizedBox(width: spill),
        ],
      ),
    );
  }

  /// A flat row: the check in a column as wide as the hairline's inset, the text's first
  /// line level with the check.
  Widget _flatContent(
    TadaTheme tada,
    Widget check,
    Widget text,
    bool hasChips,
    Widget? grip,
  ) {
    final shape = tada.shape;
    final titleTop = (shape.rowMinHeight - 22) / 2;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: shape.hairlineInset,
          height: shape.rowMinHeight,
          child: Center(child: check),
        ),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(
              top: titleTop,
              bottom: !hasChips && widget.task.notes.isEmpty ? titleTop : 14,
              right: grip == null ? 16 : 4,
            ),
            child: text,
          ),
        ),
        if (grip != null)
          Padding(
            padding: EdgeInsets.only(
              top: (shape.rowMinHeight - 44) / 2,
              right: 8,
            ),
            child: grip,
          ),
      ],
    );
  }
}

/// Whether [platform] is used with a mouse or trackpad (a computer, or the web on one), where
/// rows show a grip to drag by; on phones a long press drags instead.
bool hasMouse(TargetPlatform platform) => switch (platform) {
  TargetPlatform.android ||
  TargetPlatform.iOS ||
  TargetPlatform.fuchsia => false,
  TargetPlatform.macOS ||
  TargetPlatform.windows ||
  TargetPlatform.linux => true,
};

/// The handle a mouse drags a row by, at once (a long press anywhere on the row works too).
/// It shows when [visible]: the pointer is over the row. Clicking it doesn't open the row.
class DragGrip extends StatelessWidget {
  const DragGrip({super.key, required this.index, required this.visible});

  /// The row's index in its reorderable list.
  final int index;
  final bool visible;

  @override
  Widget build(BuildContext context) {
    final c = context.tada.colors;
    return ReorderableDragStartListener(
      index: index,
      child: MouseRegion(
        cursor: SystemMouseCursors.grab,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {},
          child: SizedBox(
            key: const ValueKey('drag-grip'),
            width: 28,
            height: 44,
            child: AnimatedOpacity(
              opacity: visible ? 1 : 0,
              duration: const Duration(milliseconds: 150),
              child: Icon(
                Icons.drag_indicator_rounded,
                size: 20,
                color: c.ink3,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A finished task in Completed, as a small card with its check (look B's compact rows).
class DoneTile extends ConsumerWidget {
  const DoneTile({
    super.key,
    required this.task,
    required this.list,
    this.inToday = false,
  });

  final Task task;
  final TaskList? list;
  final bool inToday;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tada = context.tada;
    final c = tada.colors;
    final shape = tada.shape;
    final paint = tada.paint(list?.color ?? ListColor.violet);
    final calm = ref.watch(funSettingsProvider.select((s) => s.calm));
    final actions = TaskActions.maybeOf(context);
    return Dismissible(
      key: ValueKey('dismiss-${task.id}'),
      background: const _SwipeBackground(
        alignment: Alignment.centerLeft,
        card: true,
      ),
      secondaryBackground: const _SwipeBackground(
        alignment: Alignment.centerRight,
        card: true,
      ),
      onDismissed: (_) => actions?.delete(task),
      child: Padding(
        padding: EdgeInsets.fromLTRB(shape.rowInset, 0, shape.rowInset, 6),
        child: Opacity(
          opacity: 0.8,
          child: Material(
            color: c.surface,
            borderRadius: BorderRadius.circular(shape.doneRowRadius),
            child: InkWell(
              borderRadius: BorderRadius.circular(shape.doneRowRadius),
              onTap: actions == null
                  ? null
                  : () => showTaskDetails(context, actions, task.id),
              child: SizedBox(
                height: shape.doneRowHeight,
                child: Row(
                  children: [
                    const SizedBox(width: 4),
                    TadaCheck(
                      value: true,
                      color: paint.base,
                      idleColor: paint.base,
                      checkColor: paint.onBase,
                      size: 20,
                      tapTargetSize: 40,
                      strokeWidth: 2,
                      calm: calm,
                      semanticLabel: task.title,
                      onChanged: (done, origin) {
                        if (!done) actions?.uncomplete(task, origin);
                      },
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        task.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tada.text.body(
                          TextStyle(
                            fontSize: 14,
                            height: 20 / 14,
                            fontWeight: FontWeight.w700,
                            color: c.ink,
                          ),
                        ),
                      ),
                    ),
                    if (inToday && (list?.emoji.isNotEmpty ?? false))
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Text(
                          list!.emoji,
                          style: const TextStyle(fontSize: 16),
                        ),
                      ),
                    const SizedBox(width: 14),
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

/// What a swiped row uncovers: the danger tint and a bin.
class _SwipeBackground extends StatelessWidget {
  const _SwipeBackground({required this.alignment, this.card = false});

  final Alignment alignment;
  final bool card;

  @override
  Widget build(BuildContext context) {
    final tada = context.tada;
    final c = tada.colors;
    final strip = Align(
      alignment: alignment,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Icon(Icons.delete_outline_rounded, color: c.danger),
      ),
    );
    if (!card) return ColoredBox(color: c.dangerFill, child: strip);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        tada.shape.rowInset,
        0,
        tada.shape.rowInset,
        tada.shape.rowGap,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: c.dangerFill,
          borderRadius: BorderRadius.circular(tada.shape.rowRadius),
        ),
        child: strip,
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
