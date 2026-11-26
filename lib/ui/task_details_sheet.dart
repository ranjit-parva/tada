import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tada/data/data.dart';
import 'package:tada/state/providers.dart';
import 'package:tada/theme/tada_theme.dart';
import 'package:tada/ui/actions.dart';
import 'package:tada/ui/labels.dart';

/// Opens the details of task [taskId] in a bottom sheet.
Future<void> showTaskDetails(
  BuildContext context,
  TaskActions actions,
  String taskId,
) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (context) => TaskDetailsSheet(taskId: taskId, actions: actions),
);

/// Everything about one task: title, notes, due date (quick picks or a calendar), time,
/// repeat, its list, and delete. Changes save as you make them.
class TaskDetailsSheet extends ConsumerStatefulWidget {
  const TaskDetailsSheet({
    super.key,
    required this.taskId,
    required this.actions,
  });

  final String taskId;
  final TaskActions actions;

  @override
  ConsumerState<TaskDetailsSheet> createState() => _TaskDetailsSheetState();
}

class _TaskDetailsSheetState extends ConsumerState<TaskDetailsSheet> {
  late final TadaRepository _repo = ref.read(repositoryProvider);
  late final Task? _initial = _repo.data.task(widget.taskId);
  late final TextEditingController _title = TextEditingController(
    text: _initial?.title ?? '',
  );
  late final TextEditingController _notes = TextEditingController(
    text: _initial?.notes ?? '',
  );
  Timer? _saveTimer;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _title.addListener(_saveSoon);
    _notes.addListener(_saveSoon);
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    // Save what's typed once this frame is over: providers can't change mid-frame.
    final repo = _repo;
    final taskId = widget.taskId;
    final title = _title.text;
    final notes = _notes.text;
    scheduleMicrotask(() => _saveText(repo, taskId, title, notes));
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _saveSoon() {
    _saveTimer?.cancel();
    _saveTimer = Timer(
      const Duration(milliseconds: 400),
      () => _saveText(_repo, widget.taskId, _title.text, _notes.text),
    );
  }

  /// Saves the title and notes; an emptied title keeps the old one.
  static void _saveText(
    TadaRepository repo,
    String taskId,
    String title,
    String notes,
  ) {
    final task = repo.data.task(taskId);
    if (task == null) return;
    title = title.trim();
    notes = notes.trim();
    if ((title.isEmpty || title == task.title) && notes == task.notes) return;
    repo.updateTask(
      task.copyWith(title: title.isEmpty ? task.title : title, notes: notes),
    );
  }

  void _update(Task Function(Task task) change) {
    final task = _repo.data.task(widget.taskId);
    if (task != null) _repo.updateTask(change(task));
  }

  void _close() {
    if (_closing) return;
    _closing = true;
    Navigator.of(context).maybePop();
  }

  Future<void> _pickDate(Task task, LocalDate today) async {
    final initial = task.dueDate ?? today;
    final first = initial.isBefore(today) ? initial : today.addDays(-365);
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(initial.year, initial.month, initial.day),
      firstDate: DateTime(first.year, first.month, first.day),
      lastDate: DateTime(today.year + 10, 12, 31),
    );
    if (picked != null) {
      _update((t) => t.copyWith(dueDate: LocalDate.fromDateTime(picked)));
    }
  }

  Future<void> _pickTime(Task task, LocalDate today) async {
    final minutes = task.dueTime ?? 9 * 60;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
    );
    if (picked != null) {
      _update(
        (t) => t.copyWith(
          dueDate: t.dueDate ?? today,
          dueTime: picked.hour * 60 + picked.minute,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final task = ref.watch(taskProvider(widget.taskId));
    if (task == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _close();
      });
      return const SizedBox(height: 120);
    }
    final tada = context.tada;
    final c = tada.colors;
    final today = ref.watch(todayDateProvider);
    final lists = ref.watch(listsProvider);
    final list = ref.watch(listProvider(task.listId));
    final due = task.dueDate;
    final nextMonday = nextWeek(today);
    final quickDates = {today, today.addDays(1), nextMonday};
    final customDate = due != null && !quickDates.contains(due);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 12, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                if (list != null)
                  _ListPicker(
                    list: list,
                    lists: [for (final s in lists) s.list],
                    onPicked: (id) => widget.actions.move(task, id),
                  ),
                const Spacer(),
                IconButton(
                  key: const ValueKey('details-delete'),
                  tooltip: 'Delete task',
                  icon: Icon(Icons.delete_outline_rounded, color: c.ink2),
                  onPressed: () {
                    _saveTimer?.cancel();
                    _closing = true;
                    Navigator.of(context).pop();
                    widget.actions.delete(task);
                  },
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TextField(
                key: const ValueKey('details-title'),
                controller: _title,
                style: tada.text.sheetTitleStyle.copyWith(color: c.ink),
                minLines: 1,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  hintText: 'Title',
                  hintStyle: tada.text.sheetTitleStyle.copyWith(color: c.ink3),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1, right: 10),
                    child: Icon(Icons.notes_rounded, size: 20, color: c.ink3),
                  ),
                  Expanded(
                    child: TextField(
                      key: const ValueKey('details-notes'),
                      controller: _notes,
                      style: tada.text.inputStyle.copyWith(
                        color: c.ink2,
                        fontSize: 15,
                      ),
                      minLines: 1,
                      maxLines: 6,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        hintText: 'Add details',
                        hintStyle: tada.text.inputStyle.copyWith(
                          color: c.ink3,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            _Section(
              label: 'Due date',
              children: [
                _Choice(
                  label: 'Today',
                  selected: due == today,
                  onTap: () => _update((t) => t.copyWith(dueDate: today)),
                ),
                _Choice(
                  label: 'Tomorrow',
                  selected: due == today.addDays(1),
                  onTap: () =>
                      _update((t) => t.copyWith(dueDate: today.addDays(1))),
                ),
                _Choice(
                  label: 'Next week',
                  selected: due == nextMonday && due != today.addDays(1),
                  onTap: () => _update((t) => t.copyWith(dueDate: nextMonday)),
                ),
                _Choice(
                  key: const ValueKey('details-pick-date'),
                  label: customDate ? dateLabel(due, today) : 'Pick a date…',
                  icon: Icons.calendar_month_rounded,
                  selected: customDate,
                  onTap: () => _pickDate(task, today),
                ),
                if (due != null)
                  _Choice(
                    key: const ValueKey('details-clear-date'),
                    label: 'No date',
                    icon: Icons.close_rounded,
                    selected: false,
                    onTap: () => _update((t) => t.copyWith(clearDueDate: true)),
                  ),
              ],
            ),
            _Section(
              label: 'Time',
              children: [
                _Choice(
                  key: const ValueKey('details-pick-time'),
                  label: task.dueTime == null
                      ? 'Add a time'
                      : timeLabel(context, task.dueTime!),
                  icon: Icons.schedule_rounded,
                  selected: task.dueTime != null,
                  onTap: () => _pickTime(task, today),
                ),
                if (task.dueTime != null)
                  _Choice(
                    label: 'Any time',
                    icon: Icons.close_rounded,
                    selected: false,
                    onTap: () => _update((t) => t.copyWith(clearDueTime: true)),
                  ),
              ],
            ),
            _Section(
              label: 'Repeat',
              children: [
                for (final repeat in Repeat.values)
                  _Choice(
                    label: repeat == Repeat.none ? 'None' : repeatLabel(repeat),
                    selected: task.repeat == repeat,
                    onTap: () => _update((t) => t.copyWith(repeat: repeat)),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// A labelled group of choices.
class _Section extends StatelessWidget {
  const _Section({required this.label, required this.children});

  final String label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final tada = context.tada;
    return Padding(
      padding: const EdgeInsets.only(top: 20, right: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: tada.text.sectionStyle.copyWith(
              color: tada.colors.ink2,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 8, children: children),
        ],
      ),
    );
  }
}

/// A selectable chip in the details sheet.
class _Choice extends StatelessWidget {
  const _Choice({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final tada = context.tada;
    final c = tada.colors;
    final ink = selected ? c.accent : c.ink2;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected
            ? Color.alphaBlend(
                c.accent.withValues(alpha: c.isDark ? 0.2 : 0.11),
                c.surface,
              )
            : c.chip,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tada.shape.chipRadius + 2),
          side: BorderSide(
            color: selected
                ? c.accent.withValues(alpha: 0.55)
                : Colors.transparent,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(tada.shape.chipRadius + 2),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 16, color: ink),
                  const SizedBox(width: 6),
                ],
                Text(
                  label,
                  style: tada.text.chipStyle.copyWith(
                    color: selected ? c.accent : c.ink,
                    fontSize: 14,
                    height: 20 / 14,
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

/// The task's list as a chip; tap to move the task to another list.
class _ListPicker extends StatelessWidget {
  const _ListPicker({
    required this.list,
    required this.lists,
    required this.onPicked,
  });

  final TaskList list;
  final List<TaskList> lists;
  final ValueChanged<String> onPicked;

  @override
  Widget build(BuildContext context) {
    final tada = context.tada;
    final c = tada.colors;
    final paint = tada.paint(list.color);
    return PopupMenuButton<String>(
      key: const ValueKey('details-list'),
      tooltip: 'Move to another list',
      position: PopupMenuPosition.under,
      onSelected: onPicked,
      itemBuilder: (context) => [
        for (final other in lists)
          PopupMenuItem(
            value: other.id,
            child: Row(
              children: [
                Expanded(child: Text(listLabel(other))),
                if (other.id == list.id)
                  Icon(Icons.check_rounded, size: 18, color: c.accent),
              ],
            ),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
        decoration: BoxDecoration(
          color: Color.alphaBlend(
            paint.base.withValues(alpha: c.isDark ? 0.22 : 0.12),
            c.surface,
          ),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              listLabel(list),
              style: tada.text.chipStyle.copyWith(
                color: paint.textOn(c),
                fontSize: 14,
                height: 20 / 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            Icon(
              Icons.arrow_drop_down_rounded,
              size: 20,
              color: paint.textOn(c),
            ),
          ],
        ),
      ),
    );
  }
}
