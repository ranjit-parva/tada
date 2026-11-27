import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tada/state/providers.dart';
import 'package:tada/theme/tada_look.dart';
import 'package:tada/theme/tada_theme.dart';
import 'package:tada/ui/actions.dart';
import 'package:tada/ui/bubble.dart';
import 'package:tada/ui/list_editor_sheet.dart';
import 'package:tada/ui/ui_state.dart';

/// Today, This week, then every list, in a horizontal strip: tap to switch, long-press a
/// list to edit it, "+" to make one. Drawn as the look's [SwitcherStyle]; phase 2 adds the
/// bubble and cartridge variants, which fall back to tabs until then.
class ListSwitcher extends ConsumerWidget {
  const ListSwitcher({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tada = context.tada;
    final c = tada.colors;
    final lists = ref.watch(listsProvider);
    final view = ref.watch(currentViewProvider);
    final actions = TaskActions.of(context);

    if (tada.look.switcher == SwitcherStyle.bubbles) {
      final shape = tada.shape;
      // Room for the active ring (a 3 px gap and a 3 px ring) and its 4% grow.
      const ring = 6.0;
      return SizedBox(
        width: double.infinity,
        height: shape.tabBubble + 2 * ring + 12,
        child: _EdgeFade(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: shape.pagePadding - ring),
            child: Row(
              children: [
                _BubbleTab(
                  key: const ValueKey('tab-today'),
                  name: 'Today',
                  emoji: '☀️',
                  paint: tada.todayPaint,
                  selected: view.isToday,
                  onTap: () => actions.showView(const HomeView.today()),
                ),
                _BubbleTab(
                  key: const ValueKey('tab-week'),
                  name: 'This week',
                  emoji: '🗓️',
                  paint: tada.weekPaint,
                  selected: view.isWeek,
                  onTap: () => actions.showView(const HomeView.week()),
                ),
                for (final summary in lists)
                  _BubbleTab(
                    key: ValueKey('tab-${summary.list.id}'),
                    name: summary.list.name,
                    emoji: summary.list.emoji,
                    paint: tada.paint(summary.list.color),
                    selected: view.listId == summary.list.id,
                    onTap: () =>
                        actions.showView(HomeView.list(summary.list.id)),
                    onLongPress: () =>
                        showListEditor(context, actions, list: summary.list),
                  ),
                _NewListBubble(onTap: () => showListEditor(context, actions)),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      width: double.infinity,
      height: 46,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: _EdgeFade(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.symmetric(
            horizontal: tada.shape.pagePadding - 10,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Tab(
                key: const ValueKey('tab-today'),
                label: '☀️ Today',
                selected: view.isToday,
                onTap: () => actions.showView(const HomeView.today()),
              ),
              _Tab(
                key: const ValueKey('tab-week'),
                label: '🗓️ This week',
                selected: view.isWeek,
                onTap: () => actions.showView(const HomeView.week()),
              ),
              for (final summary in lists)
                _Tab(
                  key: ValueKey('tab-${summary.list.id}'),
                  label: listLabel(summary.list),
                  selected: view.listId == summary.list.id,
                  onTap: () => actions.showView(HomeView.list(summary.list.id)),
                  onLongPress: () =>
                      showListEditor(context, actions, list: summary.list),
                ),
              _NewListTab(onTap: () => showListEditor(context, actions)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Fades a horizontal scroller's edges where there is more to scroll to.
class _EdgeFade extends StatefulWidget {
  const _EdgeFade({required this.child});

  final Widget child;

  @override
  State<_EdgeFade> createState() => _EdgeFadeState();
}

class _EdgeFadeState extends State<_EdgeFade> {
  bool _before = false;
  bool _after = false;

  bool _onMetrics(ScrollMetrics metrics) {
    final before = metrics.extentBefore > 1;
    final after = metrics.extentAfter > 1;
    if (before != _before || after != _after) {
      setState(() {
        _before = before;
        _after = after;
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    const fade = 28.0;
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (n) => _onMetrics(n.metrics),
      child: NotificationListener<ScrollUpdateNotification>(
        onNotification: (n) => _onMetrics(n.metrics),
        child: ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (rect) {
            final edge = rect.width <= 0
                ? 0.0
                : (fade / rect.width).clamp(0.0, 0.5);
            return LinearGradient(
              colors: [
                _before ? const Color(0x00000000) : const Color(0xFF000000),
                const Color(0xFF000000),
                const Color(0xFF000000),
                _after ? const Color(0x00000000) : const Color(0xFF000000),
              ],
              stops: [0, edge, 1 - edge, 1],
            ).createShader(rect);
          },
          child: widget.child,
        ),
      ),
    );
  }
}

class _Tab extends StatefulWidget {
  const _Tab({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.onLongPress,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  State<_Tab> createState() => _TabState();
}

class _TabState extends State<_Tab> {
  @override
  void didUpdateWidget(_Tab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selected && !oldWidget.selected) {
      // Keep the active tab in view, also when the view changes from elsewhere.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Scrollable.ensureVisible(
          context,
          alignment: 0.5,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tada = context.tada;
    final c = tada.colors;
    final style = tada.text.tabStyle.copyWith(
      color: widget.selected ? c.ink : c.ink2,
    );
    return Semantics(
      selected: widget.selected,
      button: true,
      child: InkWell(
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Text(widget.label, style: style, maxLines: 1),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: AnimatedOpacity(
                  opacity: widget.selected ? 1 : 0,
                  duration: const Duration(milliseconds: 160),
                  child: Container(
                    height: tada.shape.tabUnderline,
                    decoration: BoxDecoration(
                      color: c.ink,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(tada.shape.tabUnderline),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One list as a round emoji bubble in its colour; the active one is ringed and a touch
/// bigger. The name is only a tooltip and the screen-reader label (the header says it).
class _BubbleTab extends StatefulWidget {
  const _BubbleTab({
    super.key,
    required this.name,
    required this.emoji,
    required this.paint,
    required this.selected,
    required this.onTap,
    this.onLongPress,
  });

  final String name;
  final String emoji;
  final ListPaint paint;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  State<_BubbleTab> createState() => _BubbleTabState();
}

class _BubbleTabState extends State<_BubbleTab> {
  @override
  void didUpdateWidget(_BubbleTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selected && !oldWidget.selected) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Scrollable.ensureVisible(
          context,
          alignment: 0.5,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tada = context.tada;
    final size = tada.shape.tabBubble;
    final emoji = widget.emoji.isEmpty
        ? (widget.name.isEmpty
              ? '•'
              : widget.name.characters.first.toUpperCase())
        : widget.emoji;
    return Padding(
      padding: EdgeInsets.only(
        right: (tada.shape.tabGap - 12).clamp(0.0, 99.0),
      ),
      child: Tooltip(
        message: widget.name,
        excludeFromSemantics: true, // the Semantics below says the name once
        child: Semantics(
          label: widget.name,
          selected: widget.selected,
          button: true,
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            onLongPress: widget.onLongPress,
            child: AnimatedScale(
              scale: widget.selected ? 1.04 : 1,
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: size + 12,
                height: size + 12,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: widget.selected
                        ? widget.paint.base
                        : widget.paint.base.withValues(alpha: 0),
                    width: 3,
                  ),
                ),
                child: Bubble(
                  size: size,
                  color: widget.paint.base,
                  child: Text(
                    emoji,
                    style: TextStyle(
                      fontSize: 22,
                      height: 1.15,
                      color: widget.paint.onBase,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "+" as a bubble at the end of the switcher: make a new list.
class _NewListBubble extends StatelessWidget {
  const _NewListBubble({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tada = context.tada;
    final c = tada.colors;
    final size = tada.shape.tabBubble;
    return Tooltip(
      message: 'New list',
      excludeFromSemantics: true,
      child: Semantics(
        label: 'New list',
        button: true,
        excludeSemantics: true,
        child: GestureDetector(
          key: const ValueKey('tab-new-list'),
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox.square(
            dimension: size + 12,
            child: Center(
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: c.surface,
                  boxShadow: tada.cardShadows(tada.todayPaint),
                ),
                child: Icon(Icons.add_rounded, size: 24, color: c.ink2),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NewListTab extends StatelessWidget {
  const _NewListTab({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tada = context.tada;
    final c = tada.colors;
    return Tooltip(
      message: 'New list',
      child: InkWell(
        key: const ValueKey('tab-new-list'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            children: [
              Icon(Icons.add_rounded, size: 18, color: c.ink2),
              const SizedBox(width: 2),
              Text(
                'New list',
                style: tada.text.tabStyle.copyWith(color: c.ink2),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
