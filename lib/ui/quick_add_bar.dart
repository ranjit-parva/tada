import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tada/data/data.dart';
import 'package:tada/state/providers.dart';
import 'package:tada/theme/tada_look.dart';
import 'package:tada/theme/tada_theme.dart';
import 'package:tada/ui/actions.dart';
import 'package:tada/ui/bubble.dart';
import 'package:tada/ui/chips.dart';
import 'package:tada/ui/labels.dart';
import 'package:tada/ui/ui_state.dart';

/// A text controller that colours what the quick-add parser understood as you type.
class QuickAddController extends TextEditingController {
  QuickAddController({required this.parse});

  /// Parses the current text.
  final QuickAdd Function(String text) parse;

  /// The style of each understood stretch; set by the bar from the theme.
  TextStyle Function(QuickAddKind kind)? highlight;

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final highlight = this.highlight;
    final composing = withComposing && value.isComposingRangeValid;
    if (highlight == null || text.trim().isEmpty || composing) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }
    final matches = parse(text).matches;
    if (matches.isEmpty) return TextSpan(style: style, text: text);
    final spans = <TextSpan>[];
    var at = 0;
    for (final match in matches) {
      if (match.start < at || match.end > text.length) continue;
      if (match.start > at) {
        spans.add(TextSpan(text: text.substring(at, match.start)));
      }
      spans.add(
        TextSpan(
          text: text.substring(match.start, match.end),
          style: highlight(match.kind),
        ),
      );
      at = match.end;
    }
    if (at < text.length) spans.add(TextSpan(text: text.substring(at)));
    return TextSpan(style: style, children: spans);
  }
}

/// The bar pinned at the bottom, above the keyboard: type a task, see what was understood
/// (highlighted, and as chips), press Enter to add it. Focus stays for the next one.
class QuickAddBar extends ConsumerStatefulWidget {
  const QuickAddBar({super.key});

  @override
  ConsumerState<QuickAddBar> createState() => QuickAddBarState();
}

class QuickAddBarState extends ConsumerState<QuickAddBar> {
  late final QuickAddController controller = QuickAddController(
    parse: (text) => ref.read(quickAddParserProvider).parse(text),
  );
  final FocusNode focusNode = FocusNode(debugLabel: 'quick add');
  QuickAdd? _parsed;

  @override
  void initState() {
    super.initState();
    controller.addListener(_onText);
    focusNode.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    controller.dispose();
    focusNode.dispose();
    super.dispose();
  }

  void _onText() {
    final text = controller.text;
    setState(() {
      _parsed = text.trim().isEmpty
          ? null
          : ref.read(quickAddParserProvider).parse(text);
    });
  }

  void _submit() {
    final actions = TaskActions.of(context);
    if (actions.quickAdd(controller.text)) controller.clear();
    focusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final tada = context.tada;
    final c = tada.colors;
    final shape = tada.shape;
    final view = ref.watch(currentViewProvider);
    final list = view.isSmart ? null : ref.watch(listProvider(view.listId!));
    final today = ref.watch(todayDateProvider);
    final paint = list != null
        ? tada.paint(list.color)
        : view.isWeek
        ? tada.weekPaint
        : tada.todayPaint;
    final pill = tada.look.quickAdd == QuickAddStyle.trailingButton;
    final accent = pill
        ? paint.textOn(c)
        : list == null
        ? c.accent
        : tada.paint(list.color).textOn(c);
    ref.watch(
      quickAddParserProvider,
    ); // re-highlight when the lists or the day change

    controller.highlight = (kind) {
      final color = kind == QuickAddKind.list
          ? tada.paint(_parsed?.list?.color ?? ListColor.violet).textOn(c)
          : accent;
      return TextStyle(
        color: color,
        backgroundColor: color.withValues(alpha: c.isDark ? 0.2 : 0.12),
      );
    };

    final parsed = _parsed;
    final hasText = controller.text.trim().isNotEmpty;
    final chips = parsed == null || !parsed.understoodAnything
        ? const <Widget>[]
        : _resultChips(context, parsed, today);
    final hint = view.isToday
        ? 'Add a task for today'
        : view.isWeek
        ? 'Add a task for this week'
        : 'Add a task${list == null ? '' : ' to ${list.name}'}';

    return Padding(
      padding: EdgeInsets.fromLTRB(shape.barMargin, 4, shape.barMargin, 12),
      child: Container(
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(shape.barRadius),
          border: pill || (!c.isDark && tada.look.raisedBar)
              ? null
              : Border.all(color: c.line),
          boxShadow: pill
              ? tada.cardShadows(paint)
              : c.isDark || !tada.look.raisedBar
              ? null
              : [
                  BoxShadow(
                    color: c.shadow,
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedSize(
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOutCubic,
              alignment: Alignment.bottomCenter,
              child: chips.isEmpty
                  ? const SizedBox(width: double.infinity)
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: SizedBox(
                        width: double.infinity,
                        child: Wrap(spacing: 6, runSpacing: 6, children: chips),
                      ),
                    ),
            ),
            ConstrainedBox(
              constraints: BoxConstraints(minHeight: shape.barHeight),
              child: Row(
                // Long text wraps (up to three lines); the icons stay on the last line.
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (pill)
                    const SizedBox(width: 22)
                  else ...[
                    const SizedBox(width: 16),
                    Padding(
                      padding: EdgeInsets.only(
                        bottom: (shape.barHeight - 22) / 2,
                      ),
                      child: Icon(
                        Icons.add_rounded,
                        size: 22,
                        color: focusNode.hasFocus ? accent : c.ink3,
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        vertical:
                            (shape.barHeight -
                                (tada.text.input.fontSize ?? 16) *
                                    (tada.text.input.height ?? 1.375)) /
                            2,
                      ),
                      child: TextField(
                        key: const ValueKey('quick-add'),
                        controller: controller,
                        focusNode: focusNode,
                        style: tada.text.inputStyle.copyWith(color: c.ink),
                        cursorColor: accent,
                        minLines: 1,
                        maxLines: 3,
                        // Enter adds the task (no new lines), even though it wraps.
                        keyboardType: TextInputType.text,
                        textInputAction: TextInputAction.done,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          hintText: hint,
                          hintStyle: tada.text.inputStyle.copyWith(
                            color: c.ink3,
                          ),
                          border: InputBorder.none,
                          isCollapsed: true,
                        ),
                        onSubmitted: (_) => _submit(),
                        // Keep focus after Enter, for the next task.
                        onEditingComplete: () {},
                      ),
                    ),
                  ),
                  if (pill)
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        8,
                        0,
                        6,
                        (shape.barHeight - shape.barButton) / 2,
                      ),
                      child: Semantics(
                        button: true,
                        label: 'Add task',
                        excludeSemantics: true,
                        child: GestureDetector(
                          key: const ValueKey('quick-add-button'),
                          onTap: hasText ? _submit : focusNode.requestFocus,
                          child: Bubble(
                            size: shape.barButton,
                            color: paint.base,
                            lipOpacity: 0.14,
                            child: Text(
                              '+',
                              style: tada.text.display(
                                TextStyle(
                                  fontSize: 26,
                                  height: 1.05,
                                  fontWeight: FontWeight.w600,
                                  color: paint.onBase,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    )
                  else
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 140),
                      transitionBuilder: (child, animation) =>
                          ScaleTransition(scale: animation, child: child),
                      child: hasText
                          ? Padding(
                              key: const ValueKey('send'),
                              padding: EdgeInsets.only(
                                right: 8,
                                bottom: (shape.barHeight - 36) / 2,
                              ),
                              child: SizedBox.square(
                                dimension: 36,
                                child: IconButton.filled(
                                  tooltip: 'Add task',
                                  padding: EdgeInsets.zero,
                                  style: IconButton.styleFrom(
                                    backgroundColor: list == null
                                        ? c.accent
                                        : tada.paint(list.color).base,
                                    foregroundColor: list == null
                                        ? c.onAccent
                                        : tada.paint(list.color).onBase,
                                  ),
                                  onPressed: _submit,
                                  icon: const Icon(
                                    Icons.arrow_upward_rounded,
                                    size: 20,
                                  ),
                                ),
                              ),
                            )
                          : const SizedBox(key: ValueKey('no-send'), width: 16),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _resultChips(
    BuildContext context,
    QuickAdd parsed,
    LocalDate today,
  ) {
    final tada = context.tada;
    final view = ref.read(currentViewProvider);
    final list = view.isSmart ? null : ref.read(listProvider(view.listId!));
    final paint = list != null
        ? tada.paint(list.color)
        : view.isWeek
        ? tada.weekPaint
        : tada.todayPaint;
    return [
      if (parsed.dueDate != null)
        TaskChip(
          key: const ValueKey('quick-chip-date'),
          label: dueChipLabel(context, parsed.dueDate!, parsed.dueTime, today),
          icon: parsed.dueTime == null
              ? Icons.calendar_today_rounded
              : Icons.schedule_rounded,
          emoji: dueEmoji(parsed.dueDate!, today),
          paint: paint,
        ),
      if (parsed.repeat != Repeat.none)
        TaskChip(
          key: const ValueKey('quick-chip-repeat'),
          label: repeatLabel(parsed.repeat),
          icon: Icons.repeat_rounded,
          emoji: '🔁',
          paint: paint,
        ),
      if (parsed.list != null)
        TaskChip(
          key: const ValueKey('quick-chip-list'),
          label: listLabel(parsed.list!),
          tone: ChipTone.paint,
          paint: tada.paint(parsed.list!.color),
        ),
    ];
  }
}
