import 'package:material_ui/material_ui.dart';

import 'package:tada/data/data.dart';
import 'package:tada/theme/tada_look.dart';
import 'package:tada/theme/tada_theme.dart';
import 'package:tada/ui/labels.dart';

/// What a chip is about, which picks its colours.
enum ChipTone {
  /// Due dates, times, repeats.
  plain,

  /// Overdue.
  danger,

  /// Tinted with a list's paint (the list chip in Today, quick-add results).
  paint,
}

/// A small label on a task row or under the quick-add field. Its shape follows the look's
/// [ChipStyle]: [icon] for soft and caps chips, [emoji] for emoji chips.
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

  /// The paint for [ChipTone.paint].
  final ListPaint? paint;

  @override
  Widget build(BuildContext context) {
    final tada = context.tada;
    final c = tada.colors;
    final shape = tada.shape;
    final style = tada.look.chips;

    final Color fill;
    final Color ink;
    switch (tone) {
      case ChipTone.plain:
        fill = c.chip;
        ink = c.ink2;
      case ChipTone.danger:
        fill = c.dangerFill;
        ink = c.danger;
      case ChipTone.paint:
        final p = paint ?? tada.paints.values.first;
        fill = Color.alphaBlend(
          p.base.withValues(alpha: c.isDark ? 0.22 : 0.13),
          c.isDark ? c.surface : c.bg,
        );
        ink = p.textOn(c);
    }

    final text = style == ChipStyle.caps ? label.toUpperCase() : label;
    final textStyle = tada.text.chipStyle.copyWith(color: ink);
    final leading = switch (style) {
      ChipStyle.emoji when emoji != null => Text(
        emoji!,
        style: textStyle.copyWith(fontSize: (textStyle.fontSize ?? 12) - 1),
      ),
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

/// The emoji a B-style chip puts before a due date.
String dueEmoji(LocalDate due, LocalDate today) {
  final days = today.daysUntil(due);
  if (days < 0) return '⏰';
  if (days == 0) return '📅';
  if (days == 1) return '🌙';
  return '🗓️';
}

/// The chips under a task's title: its due date and time, its repeat, and (in Today) its
/// list.
List<Widget> taskChips(
  BuildContext context,
  Task task, {
  required LocalDate today,
  TaskList? showList,
}) {
  final tada = context.tada;
  return [
    if (task.dueDate != null)
      TaskChip(
        label: dueLabel(context, task, today),
        icon: task.dueTime == null
            ? Icons.calendar_today_rounded
            : Icons.schedule_rounded,
        emoji: dueEmoji(task.dueDate!, today),
        tone: task.isOverdueOn(today) ? ChipTone.danger : ChipTone.plain,
      ),
    if (task.repeats)
      TaskChip(
        label: repeatLabel(task.repeat),
        icon: Icons.repeat_rounded,
        emoji: '🔁',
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
