import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tada/state/providers.dart';
import 'package:tada/theme/tada_look.dart';
import 'package:tada/theme/tada_theme.dart';
import 'package:tada/ui/actions.dart';
import 'package:tada/ui/list_editor_sheet.dart';
import 'package:tada/ui/ui_state.dart';

/// Today, then every list, in a horizontal strip: tap to switch, long-press a list to edit
/// it, "+" to make one. Drawn as the look's [SwitcherStyle]; phase 2 adds the bubble and
/// cartridge variants, which fall back to tabs until then.
class ListSwitcher extends ConsumerWidget {
  const ListSwitcher({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tada = context.tada;
    final c = tada.colors;
    final lists = ref.watch(listsProvider);
    final view = ref.watch(currentViewProvider);
    final actions = TaskActions.of(context);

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
