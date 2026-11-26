import 'package:material_ui/material_ui.dart';

import 'package:tada/data/data.dart';
import 'package:tada/theme/tada_look.dart';
import 'package:tada/theme/tada_theme.dart';
import 'package:tada/ui/labels.dart';

/// What a chip is about, which picks its colours.
enum ChipTone {
  /// Due dates, times, repeats: the task's list paint when the look tints chips.
  plain,

  /// Overdue.
  danger,

  /// Always tinted with [TaskChip.paint] (the list chip in Today).
  paint,
}

/// A small label on a task or under the quick-add field. Its shape follows the look's
/// [ChipStyle]: [icon] for soft and caps chips, [emoji] first for emoji chips.
class TaskChip extends StatelessWidget {
  const TaskChip({
    super.key,
    required this.label,
    this.icon,
    this.emoji,
    this.tone = ChipTone.plain,
    this.paint,
  });

  final String label;
  final IconData? icon;
  final String? emoji;
  final ChipTone tone;

  /// The task's (or list's) paint.
  final ListPaint? paint;

  @override
  Widget build(BuildContext context) {
    final tada = context.tada;
    final c = tada.colors;
    final shape = tada.shape;
    final style = tada.look.chips;
    final p = paint ?? tada.paints.values.first;

    final Color fill;
    final Color ink;
    switch (tone) {
      case ChipTone.danger:
        fill = c.dangerFill;
        ink = c.danger;
      case ChipTone.plain when c.chipTint == null || paint == null:
        fill = c.chip;
        ink = c.ink2;
      case ChipTone.plain:
      case ChipTone.paint:
        fill = c.chipTint == null
            ? Color.alphaBlend(
                p.base.withValues(alpha: c.isDark ? 0.22 : 0.13),
                c.isDark ? c.surface : c.bg,
              )
            : tada.chipFill(p);
        ink = p.textOn(c);
    }

    final text = style == ChipStyle.caps ? label.toUpperCase() : label;
    final textStyle = tada.text.chipStyle.copyWith(color: ink);
    final leading = switch (style) {
      ChipStyle.emoji when emoji != null => Text(
        emoji!,
        style: TextStyle(fontSize: (textStyle.fontSize ?? 12) - 1, height: 1.1),
      ),
      ChipStyle.emoji => null,
      _ when icon != null => Icon(icon, size: 13, color: ink),
      _ => null,
    };
    final radius = style == ChipStyle.emoji
        ? shape.chipHeight / 2
        : shape.chipRadius;

    return Container(
      height: shape.chipHeight,
      padding: EdgeInsets.symmetric(horizontal: shape.chipPadding),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (leading != null) ...[leading, const SizedBox(width: 4)],
          Flexible(
            child: Text(
              text,
              style: textStyle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

/// The emoji an emoji chip puts before a due date.
String dueEmoji(LocalDate due, LocalDate today) {
  final days = today.daysUntil(due);
  if (days < 0) return '⏰';
  if (days == 0) return '📅';
  if (days == 1) return '🌙';
  return '🗓️';
}

/// A due date and time as the look's chips say it: "Fri, 5:00 PM" (soft), "Overdue" or
/// "Fri 5 pm" (emoji), "OVERDUE" or "FRI 5 PM" (caps).
String dueChipLabel(
  BuildContext context,
  LocalDate due,
  int? time,
  LocalDate today,
) {
  final style = context.tada.look.chips;
  if (style == ChipStyle.soft) {
    final date = dueDateLabel(due, today);
    return time == null ? date : '$date, ${timeLabel(context, time)}';
  }
  if (due.isBefore(today)) return 'Overdue';
  var date = dueDateLabel(due, today);
  if (style == ChipStyle.caps && date == 'Tomorrow') date = 'Tmrw';
  return time == null ? date : '$date ${compactTime(time)}';
}

/// The chips under a task's title: its due date and time, its repeat, and (in Today, when
/// the look marks lists with a chip) its list. [paint] is the task's list's.
List<Widget> taskChips(
  BuildContext context,
  Task task, {
  required LocalDate today,
  required ListPaint paint,
  TaskList? showList,
}) {
  final tada = context.tada;
  return [
    if (task.dueDate != null)
      TaskChip(
        label: dueChipLabel(context, task.dueDate!, task.dueTime, today),
        icon: task.dueTime == null
            ? Icons.calendar_today_rounded
            : Icons.schedule_rounded,
        emoji: dueEmoji(task.dueDate!, today),
        tone: task.isOverdueOn(today) ? ChipTone.danger : ChipTone.plain,
        paint: paint,
      ),
    if (task.repeats)
      TaskChip(
        label: repeatLabel(task.repeat),
        icon: Icons.repeat_rounded,
        emoji: '🔁',
        paint: paint,
      ),
    if (showList != null)
      TaskChip(
        label: [
          if (showList.emoji.isNotEmpty) showList.emoji,
          showList.name,
        ].join(' '),
        tone: ChipTone.paint,
        paint: tada.paint(showList.color),
      ),
  ];
}
