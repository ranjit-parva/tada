import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tada/data/data.dart';
import 'package:tada/state/providers.dart';
import 'package:tada/theme/tada_theme.dart';
import 'package:tada/ui/actions.dart';
import 'package:tada/ui/ui_state.dart';

/// The emoji a list can wear.
const List<String> listEmojis = [
  '📝', '✨', '🏡', '💼', '🛒', '💪', '📚', '🎯', //
  '✈️', '🎁', '💡', '🎨', '🍳', '🧹', '💰', '🐾', //
  '🌱', '🎵', '🎮', '🧘', '❤️', '📦', '🔧', '🎉', //
];

/// Opens the list editor: a new list, or [list] to edit (with delete).
Future<void> showListEditor(
  BuildContext context,
  TaskActions actions, {
  TaskList? list,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (context) => ListEditorSheet(list: list, actions: actions),
);

/// Opens the list of lists: reorder them, open one to edit, or make a new one.
Future<void> showManageLists(BuildContext context, TaskActions actions) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => ManageListsSheet(actions: actions),
    );

/// Name, emoji and colour of a list.
class ListEditorSheet extends ConsumerStatefulWidget {
  const ListEditorSheet({super.key, this.list, required this.actions});

  /// The list to edit, or null for a new one.
  final TaskList? list;
  final TaskActions actions;

  @override
  ConsumerState<ListEditorSheet> createState() => _ListEditorSheetState();
}

class _ListEditorSheetState extends ConsumerState<ListEditorSheet> {
  late final TextEditingController _name = TextEditingController(
    text: widget.list?.name ?? '',
  );
  late String _emoji = widget.list?.emoji ?? listEmojis.first;
  late ListColor _color = widget.list?.color ?? _unusedColor();

  bool get _isNew => widget.list == null;

  ListColor _unusedColor() {
    final used = {for (final s in ref.read(listsProvider)) s.list.color};
    return ListColor.values.firstWhere(
      (color) => !used.contains(color),
      orElse: () => ListColor.values.first,
    );
  }

  @override
  void initState() {
    super.initState();
    _name.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    final repo = ref.read(repositoryProvider);
    Navigator.of(context).pop();
    if (_isNew) {
      final list = repo.createList(name, emoji: _emoji, color: _color);
      widget.actions.showView(HomeView.list(list.id));
    } else {
      repo.updateList(
        widget.list!.id,
        name: name,
        emoji: _emoji,
        color: _color,
      );
    }
  }

  void _delete() {
    Navigator.of(context).pop();
    widget.actions.deleteList(widget.list!);
  }

  @override
  Widget build(BuildContext context) {
    final tada = context.tada;
    final c = tada.colors;
    final paint = tada.paint(_color);
    final canDelete = !_isNew && ref.watch(listsProvider).length > 1;
    final label = tada.text.sectionStyle.copyWith(color: c.ink2, fontSize: 13);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _isNew ? 'New list' : 'Edit list',
              style: tada.text.sheetTitleStyle.copyWith(color: c.ink),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 48,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color.alphaBlend(
                      paint.base.withValues(alpha: c.isDark ? 0.26 : 0.16),
                      c.surface,
                    ),
                  ),
                  child: Text(_emoji, style: const TextStyle(fontSize: 24)),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 13,
                    ),
                    decoration: BoxDecoration(
                      color: c.chip,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: TextField(
                      key: const ValueKey('list-name'),
                      controller: _name,
                      autofocus: _isNew,
                      textCapitalization: TextCapitalization.sentences,
                      style: tada.text.inputStyle.copyWith(
                        color: c.ink,
                        fontSize: 17,
                      ),
                      decoration: const InputDecoration(hintText: 'List name'),
                      onSubmitted: (_) => _save(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            Text('Emoji', style: label),
            const SizedBox(height: 8),
            GridView.count(
              crossAxisCount: 8,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 4,
              crossAxisSpacing: 4,
              children: [
                for (final emoji in listEmojis)
                  _EmojiCell(
                    emoji: emoji,
                    selected: emoji == _emoji,
                    paint: paint.base,
                    onTap: () => setState(() => _emoji = emoji),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            Text('Colour', style: label),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final color in ListColor.values)
                  _ColorDot(
                    key: ValueKey('list-color-${color.name}'),
                    paint: tada.paint(color).base,
                    mark: tada.paint(color).onBase,
                    selected: color == _color,
                    label: color.name,
                    onTap: () => setState(() => _color = color),
                  ),
              ],
            ),
            const SizedBox(height: 26),
            Row(
              children: [
                if (canDelete)
                  TextButton.icon(
                    key: const ValueKey('list-delete'),
                    style: TextButton.styleFrom(foregroundColor: c.danger),
                    onPressed: _delete,
                    icon: const Icon(Icons.delete_outline_rounded, size: 20),
                    label: const Text('Delete list'),
                  ),
                const Spacer(),
                FilledButton(
                  key: const ValueKey('list-save'),
                  onPressed: _name.text.trim().isEmpty ? null : _save,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(_isNew ? 'Create list' : 'Save'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _EmojiCell extends StatelessWidget {
  const _EmojiCell({
    required this.emoji,
    required this.selected,
    required this.paint,
    required this.onTap,
  });

  final String emoji;
  final bool selected;
  final Color paint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.tada.colors;
    return Semantics(
      selected: selected,
      button: true,
      label: emoji,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: selected
                ? Color.alphaBlend(
                    paint.withValues(alpha: c.isDark ? 0.26 : 0.16),
                    c.surface,
                  )
                : null,
            border: Border.all(
              color: selected ? paint : Colors.transparent,
              width: 1.5,
            ),
          ),
          child: Text(emoji, style: const TextStyle(fontSize: 21)),
        ),
      ),
    );
  }
}

class _ColorDot extends StatelessWidget {
  const _ColorDot({
    super.key,
    required this.paint,
    required this.mark,
    required this.selected,
    required this.label,
    required this.onTap,
  });

  final Color paint;
  final Color mark;
  final bool selected;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.tada.colors;
    return Semantics(
      selected: selected,
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 36,
          height: 36,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? paint : Colors.transparent,
              width: 2,
            ),
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: paint,
              border: selected ? Border.all(color: c.surface, width: 2) : null,
            ),
            child: selected
                ? Icon(Icons.check_rounded, size: 16, color: mark)
                : const SizedBox.expand(),
          ),
        ),
      ),
    );
  }
}

/// Every list: drag to reorder, tap to edit, or make a new one.
class ManageListsSheet extends ConsumerWidget {
  const ManageListsSheet({super.key, required this.actions});

  final TaskActions actions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tada = context.tada;
    final c = tada.colors;
    final lists = ref.watch(listsProvider);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
          child: Row(
            children: [
              Text(
                'Lists',
                style: tada.text.sheetTitleStyle.copyWith(color: c.ink),
              ),
              const Spacer(),
              TextButton.icon(
                key: const ValueKey('manage-new-list'),
                onPressed: () => showListEditor(context, actions),
                icon: const Icon(Icons.add_rounded, size: 20),
                label: const Text('New list'),
              ),
            ],
          ),
        ),
        Flexible(
          child: ReorderableListView.builder(
            shrinkWrap: true,
            buildDefaultDragHandles: false,
            padding: const EdgeInsets.only(bottom: 16),
            itemCount: lists.length,
            onReorderItem: (from, to) {
              final ids = [for (final s in lists) s.list.id];
              ids.insert(to, ids.removeAt(from));
              ref.read(repositoryProvider).reorderLists(ids);
            },
            proxyDecorator: (child, index, animation) => Material(
              color: c.surface,
              elevation: 6,
              shadowColor: Colors.black.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(12),
              child: child,
            ),
            itemBuilder: (context, i) {
              final summary = lists[i];
              final list = summary.list;
              // The handle drags at once (a mouse); a long press on the row too (a finger).
              return ReorderableDelayedDragStartListener(
                key: ValueKey(list.id),
                index: i,
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    onTap: () => showListEditor(context, actions, list: list),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 8, 4),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 32,
                            child: Text(
                              list.emoji.isEmpty ? '•' : list.emoji,
                              style: const TextStyle(fontSize: 20),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              list.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: tada.text.taskTitleStyle.copyWith(
                                color: c.ink,
                              ),
                            ),
                          ),
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: tada.paint(list.color).base,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            summary.openCount == 0
                                ? 'Clear'
                                : '${summary.openCount} open',
                            style: tada.text.notesStyle.copyWith(color: c.ink3),
                          ),
                          ReorderableDragStartListener(
                            index: i,
                            child: MouseRegion(
                              cursor: SystemMouseCursors.grab,
                              child: GestureDetector(
                                // A click on the handle doesn't open the list.
                                behavior: HitTestBehavior.opaque,
                                onTap: () {},
                                child: Padding(
                                  key: ValueKey('list-grip-${list.id}'),
                                  padding: const EdgeInsets.all(12),
                                  child: Icon(
                                    Icons.drag_indicator_rounded,
                                    color: c.ink3,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
