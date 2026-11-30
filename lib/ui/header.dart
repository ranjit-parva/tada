import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tada/data/data.dart';
import 'package:tada/fun/calm.dart';
import 'package:tada/fun/daily_ring.dart';
import 'package:tada/fun/fun_settings.dart';
import 'package:tada/fun/streak_badge.dart';
import 'package:tada/state/providers.dart';
import 'package:tada/sync/sync_providers.dart';
import 'package:tada/sync/sync_sheet.dart';
import 'package:tada/theme/tada_look.dart';
import 'package:tada/theme/tada_theme.dart';
import 'package:tada/theme/theme_mode.dart';
import 'package:tada/ui/actions.dart';
import 'package:tada/ui/bubble.dart';
import 'package:tada/ui/list_editor_sheet.dart';
import 'package:tada/ui/ui_state.dart';
import 'package:tada/update/updates.dart';

/// The top of the home screen: the list's emoji and title, the streak and the daily ring
/// at the right, and the ⋮ menu.
class HomeHeader extends ConsumerWidget {
  const HomeHeader({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tada = context.tada;
    final c = tada.colors;
    final shape = tada.shape;
    final view = ref.watch(currentViewProvider);
    final list = view.isSmart ? null : ref.watch(listProvider(view.listId!));
    final stats = ref.watch(statsProvider);
    final dueToday = ref.watch(todayProvider.select((t) => t.count));
    final today = ref.watch(todayDateProvider);
    final data = ref.watch(tadaDataProvider);
    final calm = ref.watch(funSettingsProvider.select((s) => s.calm));

    final emoji = view.isToday
        ? '☀️'
        : view.isWeek
        ? '🗓️'
        : list?.emoji ?? '';
    final title = view.isToday
        ? 'Today'
        : view.isWeek
        ? 'This week'
        : list?.name ?? '';
    final paint = list != null
        ? tada.paint(list.color)
        : view.isWeek
        ? tada.weekPaint
        : null;
    final goal = stats.doneToday + dueToday;
    final segmentColors = [
      for (final entry in data.log)
        if (entry.day == today)
          tada.paint(data.list(entry.listId)?.color ?? ListColor.violet).base,
    ];
    final titleStyle = tada.text.listTitleStyle.copyWith(color: c.ink);

    if (tada.look.header == HeaderStyle.bubble) {
      final bubblePaint = paint ?? tada.todayPaint;
      return Padding(
        padding: EdgeInsets.fromLTRB(shape.pagePadding - 4, 8, 4, 2),
        child: Row(
          children: [
            DailyRing(
              done: stats.doneToday,
              goal: goal,
              size: shape.ringSize,
              strokeWidth: shape.ringStroke,
              color: c.isDark ? bubblePaint.light : bubblePaint.deep,
              trackColor: c.ringTrackColor,
              segmented: false,
              calm: calm,
              child: Bubble(
                size: shape.headerBubble,
                color: bubblePaint.base,
                child: Text(
                  emoji,
                  style: TextStyle(fontSize: shape.headerEmoji, height: 1.15),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: AnimatedSize(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                alignment: Alignment.centerLeft,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      key: const ValueKey('header-title'),
                      style: titleStyle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    // Calm mode says so, so a quiet tick is never a mystery.
                    if (resolveCalm(context, calm))
                      CalmChip(
                        paint: bubblePaint,
                        onTap: () => ref
                            .read(funSettingsProvider.notifier)
                            .setCalm(false),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            StreakBadge(
              days: stats.streakDays,
              lit: stats.doneToday > 0,
              background: c.surface,
              // B's shadows: the list's colour in light, black in dark.
              shadowColor: c.isDark ? Colors.black : bubblePaint.base,
              textStyle: tada.text.display(
                TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: c.ink,
                ),
              ),
              calm: calm,
            ),
            const HomeMenuButton(),
          ],
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(shape.pagePadding, 14, 4, 6),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                if (emoji.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: Text(
                      emoji,
                      style: titleStyle.copyWith(
                        fontSize: (titleStyle.fontSize ?? 28) * 0.86,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                Flexible(
                  child: Text(
                    title,
                    key: const ValueKey('header-title'),
                    style: titleStyle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (paint != null && shape.titleDot > 0)
                  Container(
                    width: shape.titleDot,
                    height: shape.titleDot,
                    margin: const EdgeInsets.only(left: 8, top: 6),
                    decoration: BoxDecoration(
                      color: paint.base,
                      shape: BoxShape.circle,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          StreakBadge(
            days: stats.streakDays,
            lit: stats.doneToday > 0,
            size: 17,
            idleColor: c.ink3,
            textStyle: tada.text.chipStyle.copyWith(
              color: stats.doneToday > 0 ? c.ink2 : c.ink3,
              fontSize: 14,
            ),
            calm: calm,
          ),
          const SizedBox(width: 14),
          DailyRing(
            done: stats.doneToday,
            goal: goal,
            size: shape.ringSize,
            strokeWidth: shape.ringStroke,
            color: paint?.base ?? c.accent,
            trackColor: c.line,
            segmented: tada.look.ringSegmented && goal > 0 && goal <= 24,
            segmentColors: segmentColors,
            calm: calm,
            child: tada.look.ringShowsCount
                ? Text(
                    '${stats.doneToday}/$goal',
                    style: tada.text.chipStyle.copyWith(
                      color: c.ink2,
                      fontSize: 9,
                    ),
                  )
                : null,
          ),
          const SizedBox(width: 2),
          const HomeMenuButton(),
        ],
      ),
    );
  }
}

/// "🌙 Calm" under the title while calm mode is on; a tap turns it off.
class CalmChip extends StatelessWidget {
  const CalmChip({super.key, required this.paint, required this.onTap});

  /// The current list's paint (or Today's).
  final ListPaint paint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tada = context.tada;
    return Tooltip(
      message: 'Calm mode is on: tap to bring the fun back',
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        label: 'Calm mode is on. Turn it off',
        excludeSemantics: true,
        child: GestureDetector(
          key: const ValueKey('calm-chip'),
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.only(top: 2, bottom: 2),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: tada.chipFill(paint),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '🌙 Calm',
                style: tada.text.chipStyle.copyWith(
                  color: paint.textOn(tada.colors),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum _MenuChoice { editList, manageLists, sync, checkUpdates }

/// The ⋮ menu: calm mode, sound, haptics and theme (they change in place, the menu stays
/// open), then editing this list and managing all lists, then "Sync with Google" in a
/// build that can sync (lib/sync/) and on Android "Check for updates" with the installed
/// version (lib/update/).
class HomeMenuButton extends ConsumerWidget {
  const HomeMenuButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.tada.colors;
    final view = ref.watch(currentViewProvider);
    final actions = TaskActions.of(context);
    final settings = ref.read(funSettingsProvider.notifier);
    final updates = ref.watch(updatePlatformProvider).supported;
    final sync = ref.watch(syncStateProvider.select((s) => s.available));
    return PopupMenuButton<_MenuChoice>(
      key: const ValueKey('home-menu'),
      tooltip: 'Menu',
      icon: Icon(Icons.more_vert_rounded, color: c.ink2),
      position: PopupMenuPosition.under,
      offset: const Offset(0, 4),
      onSelected: (choice) {
        switch (choice) {
          case _MenuChoice.editList:
            final list = ref.read(listProvider(view.listId!));
            if (list != null) showListEditor(context, actions, list: list);
          case _MenuChoice.manageLists:
            showManageLists(context, actions);
          case _MenuChoice.sync:
            showSyncSheet(context);
          case _MenuChoice.checkUpdates:
            checkForUpdatesNow(context, ref);
        }
      },
      itemBuilder: (context) => [
        _ToggleEntry(
          label: 'Calm mode',
          icon: Icons.spa_outlined,
          read: (ref, context) =>
              ref.watch(funSettingsProvider).calmIn(context),
          write: (on) => settings.setCalm(on),
        ),
        _ToggleEntry(
          label: 'Sound',
          icon: Icons.volume_up_outlined,
          read: (ref, _) => ref.watch(funSettingsProvider).sound,
          write: (on) => settings.setSound(on),
        ),
        _ToggleEntry(
          label: 'Haptics',
          icon: Icons.vibration_rounded,
          read: (ref, _) => ref.watch(funSettingsProvider).haptics,
          write: (on) => settings.setHaptics(on),
        ),
        const _ThemeEntry(),
        const PopupMenuDivider(),
        if (!view.isSmart)
          const PopupMenuItem(
            value: _MenuChoice.editList,
            child: _MenuRow(icon: Icons.edit_outlined, label: 'Edit list'),
          ),
        const PopupMenuItem(
          value: _MenuChoice.manageLists,
          child: _MenuRow(
            icon: Icons.format_list_bulleted_rounded,
            label: 'Manage lists',
          ),
        ),
        if (sync || updates) const PopupMenuDivider(),
        if (sync)
          PopupMenuItem(
            key: const ValueKey('menu-sync'),
            value: _MenuChoice.sync,
            child: _MenuRow(
              icon: Icons.cloud_outlined,
              label: 'Sync with Google',
              trailing: SyncMenuLabel(
                style: context.tada.text.chipStyle.copyWith(color: c.ink3),
              ),
            ),
          ),
        if (updates) ...[
          PopupMenuItem(
            key: const ValueKey('menu-check-updates'),
            value: _MenuChoice.checkUpdates,
            child: _MenuRow(
              icon: Icons.system_update_rounded,
              label: 'Check for updates',
              trailing: InstalledVersionLabel(
                style: context.tada.text.chipStyle.copyWith(color: c.ink3),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

const double _menuWidth = 252;

class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.icon, required this.label, this.trailing});

  final IconData icon;
  final String label;

  /// At the right end, such as the installed version.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final tada = context.tada;
    return SizedBox(
      width: _menuWidth - 24,
      child: Row(
        children: [
          Icon(icon, size: 20, color: tada.colors.ink2),
          const SizedBox(width: 14),
          if (trailing == null)
            Text(
              label,
              style: tada.text.inputStyle.copyWith(
                color: tada.colors.ink,
                fontSize: 15,
              ),
            )
          else ...[
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tada.text.inputStyle.copyWith(
                  color: tada.colors.ink,
                  fontSize: 15,
                ),
              ),
            ),
            const SizedBox(width: 8),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// A menu row with a switch that flips in place.
class _ToggleEntry extends PopupMenuEntry<_MenuChoice> {
  const _ToggleEntry({
    required this.label,
    required this.icon,
    required this.read,
    required this.write,
  });

  final String label;
  final IconData icon;
  final bool Function(WidgetRef ref, BuildContext context) read;
  final void Function(bool on) write;

  @override
  double get height => 48;

  @override
  bool represents(_MenuChoice? value) => false;

  @override
  State<_ToggleEntry> createState() => _ToggleEntryState();
}

class _ToggleEntryState extends State<_ToggleEntry> {
  @override
  Widget build(BuildContext context) {
    final tada = context.tada;
    return Consumer(
      builder: (context, ref, _) {
        final on = widget.read(ref, context);
        return Semantics(
          toggled: on, // the label comes from the row's text
          child: InkWell(
            onTap: () => widget.write(!on),
            child: SizedBox(
              width: _menuWidth,
              height: widget.height,
              child: Padding(
                padding: const EdgeInsets.only(left: 12, right: 4),
                child: Row(
                  children: [
                    Icon(widget.icon, size: 20, color: tada.colors.ink2),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        widget.label,
                        style: tada.text.inputStyle.copyWith(
                          color: tada.colors.ink,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    Transform.scale(
                      scale: 0.78,
                      child: ExcludeSemantics(
                        child: Switch(value: on, onChanged: widget.write),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Theme: system, light or dark, picked in place.
class _ThemeEntry extends PopupMenuEntry<_MenuChoice> {
  const _ThemeEntry();

  @override
  double get height => 56;

  @override
  bool represents(_MenuChoice? value) => false;

  @override
  State<_ThemeEntry> createState() => _ThemeEntryState();
}

class _ThemeEntryState extends State<_ThemeEntry> {
  @override
  Widget build(BuildContext context) {
    final tada = context.tada;
    final c = tada.colors;
    return Consumer(
      builder: (context, ref, _) {
        final mode = ref.watch(themeModeProvider);
        return SizedBox(
          width: _menuWidth,
          height: widget.height,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
            child: Container(
              decoration: BoxDecoration(
                color: c.chip,
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.all(3),
              child: Row(
                children: [
                  for (final (value, label, icon) in const [
                    (ThemeMode.system, 'Auto', Icons.brightness_auto_outlined),
                    (ThemeMode.light, 'Light', Icons.light_mode_outlined),
                    (ThemeMode.dark, 'Dark', Icons.dark_mode_outlined),
                  ])
                    Expanded(
                      child: _Segment(
                        label: label,
                        icon: icon,
                        selected: mode == value,
                        onTap: () =>
                            ref.read(themeModeProvider.notifier).set(value),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tada = context.tada;
    final c = tada.colors;
    final ink = selected ? c.ink : c.ink2;
    return Semantics(
      selected: selected,
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          decoration: BoxDecoration(
            color: selected ? c.surface : c.chip,
            borderRadius: BorderRadius.circular(9),
            boxShadow: selected && !c.isDark
                ? [
                    BoxShadow(
                      color: c.shadow,
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 15, color: ink),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: tada.text.chipStyle.copyWith(
                    color: ink,
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
