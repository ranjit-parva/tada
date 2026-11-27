import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tada/data/data.dart';
import 'package:tada/fun/fun_settings.dart';
import 'package:tada/state/providers.dart';
import 'package:tada/theme/tada_look.dart';
import 'package:tada/theme/tada_theme.dart';
import 'package:tada/ui/chips.dart';
import 'package:tada/ui/labels.dart';
import 'package:tada/ui/ui_state.dart';

/// This week's tasks under small day headers: Overdue, Today, Tomorrow, then "Sat 28 Nov";
/// days with nothing due are left out. A sliver, for the task list's scroll view.
class WeekSliver extends ConsumerWidget {
  const WeekSliver({super.key, required this.tasks, required this.tile});

  /// The open rows (with held ones still in place), as [viewTasksProvider] gives them.
  final List<Task> tasks;

  /// Builds one task's row; [divider] is false for the last row of a day.
  final Widget Function(Task task, {bool divider}) tile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(tadaDataProvider);
    final today = ref.watch(todayDateProvider);
    final held = ref.watch(heldTasksProvider);
    final week = WeekView.group(tasks, today, compare: data.compareByDue);

    final items = <Object>[
      for (final day in week.days) ...[day, ...day.tasks],
    ];
    final indexOfKey = <Key, int>{
      for (var i = 0; i < items.length; i++) _keyOf(items[i]): i,
    };
    return SliverList.builder(
      itemCount: items.length,
      // Rows keep their state (a playing check, a leaving card) as headers come and go.
      findChildIndexCallback: (key) => indexOfKey[key],
      itemBuilder: (context, i) => switch (items[i]) {
        final WeekDay day => WeekDayHeader(
          key: _keyOf(day),
          day: day,
          today: today,
          first: i == 0,
          // The last card of a day is leaving for Completed: its header goes with it.
          leaving: day.tasks.every((t) => held[t.id]?.leaving ?? false),
        ),
        final Task task => tile(
          task,
          divider: i + 1 < items.length && items[i + 1] is Task,
        ),
        _ => const SizedBox.shrink(),
      },
    );
  }

  static Key _keyOf(Object item) => switch (item) {
    final WeekDay day => ValueKey('week-day-${day.date ?? 'overdue'}'),
    final Task task => ValueKey(task.id),
    _ => ValueKey(item),
  };
}

/// A day's header in This week: the day's emoji (as on the due chips), its name and how
/// many open tasks it has. Overdue is in the danger colour. When [leaving] turns true it
/// fades and closes along with the day's last card.
class WeekDayHeader extends ConsumerStatefulWidget {
  const WeekDayHeader({
    super.key,
    required this.day,
    required this.today,
    this.first = false,
    this.leaving = false,
  });

  final WeekDay day;
  final LocalDate today;

  /// The first header, right under the switcher: less room above.
  final bool first;

  /// Every card under it is leaving.
  final bool leaving;

  @override
  ConsumerState<WeekDayHeader> createState() => _WeekDayHeaderState();
}

class _WeekDayHeaderState extends ConsumerState<WeekDayHeader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _exit = AnimationController(vsync: this);

  /// The part of [_exit] spent fading, while the card goes away (the rest closes the gap).
  double _fadeShare = 0;

  @override
  void initState() {
    super.initState();
    if (widget.leaving) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _leave());
    }
  }

  @override
  void didUpdateWidget(WeekDayHeader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.leaving && !oldWidget.leaving) _leave();
    if (!widget.leaving && oldWidget.leaving) _exit.value = 0;
  }

  /// Times the exit like the card's ([TadaMotion]): away, then close.
  void _leave() {
    if (!mounted) return;
    final motion = context.tada.motion;
    final calm = ref.read(funSettingsProvider).calmIn(context);
    final away = calm ? Duration.zero : motion.exitAway;
    final total = away + motion.exit;
    _fadeShare = total == Duration.zero
        ? 0
        : away.inMicroseconds / total.inMicroseconds;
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
    final day = widget.day;
    final card = tada.look.rows == RowStyle.card;
    final paint = tada.weekPaint;
    final overdue = day.isOverdue;
    final open = day.tasks.where((t) => !t.done).length;
    final label = weekDayLabel(day.date, widget.today);
    final emoji = tada.look.chips == ChipStyle.emoji
        ? (overdue ? '⏰' : dueEmoji(day.date!, widget.today))
        : null;
    final ink = overdue ? c.danger : c.ink;
    final style = tada.text.sectionStyle.copyWith(
      color: ink,
      fontSize: (tada.text.sectionStyle.fontSize ?? 15) + 1,
    );

    // Animated: when the first day goes, the next one moves up into its place.
    final header = AnimatedPadding(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      padding: card
          ? EdgeInsets.fromLTRB(
              tada.shape.rowInset + 8,
              widget.first ? 2 : 10,
              16,
              8,
            )
          : EdgeInsets.fromLTRB(
              tada.shape.pagePadding,
              widget.first ? 8 : 18,
              16,
              6,
            ),
      child: Semantics(
        header: true,
        child: Row(
          children: [
            if (emoji != null) ...[
              ExcludeSemantics(
                child: Text(emoji, style: const TextStyle(fontSize: 15)),
              ),
              const SizedBox(width: 7),
            ],
            Flexible(
              child: Text(
                label,
                key: ValueKey('week-day-label-${day.date ?? 'overdue'}'),
                style: style,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (open > 0) ...[
              const SizedBox(width: 8),
              Container(
                height: 20,
                constraints: const BoxConstraints(minWidth: 20),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: overdue ? c.dangerFill : tada.chipFill(paint),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$open',
                  semanticsLabel: open == 1 ? '1 task' : '$open tasks',
                  style: tada.text.chipStyle.copyWith(
                    color: overdue ? c.danger : paint.textOn(c),
                    height: 1.1,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );

    return AnimatedBuilder(
      animation: _exit,
      child: header,
      builder: (context, child) {
        final t = _exit.value;
        if (t == 0) return child!;
        final share = _fadeShare;
        final close = share >= 1
            ? 0.0
            : Curves.easeInOutCubic.transform(
                ((t - share) / (1 - share)).clamp(0.0, 1.0),
              );
        // Calm mode has no away part: it fades as it closes, like the card.
        final fade = share <= 0 ? close : (t / share).clamp(0.0, 1.0);
        return ClipRect(
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: 1 - close,
            child: Opacity(opacity: 1 - fade, child: child),
          ),
        );
      },
    );
  }
}
