import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tada/state/providers.dart';
import 'package:tada/theme/tada_theme.dart';
import 'package:tada/ui/ui_state.dart';

/// One snackbar message, with an optional action such as Undo.
@immutable
class SnackMessage {
  const SnackMessage({
    required this.id,
    required this.text,
    this.action,
    this.onAction,
  });

  final int id;
  final String text;
  final String? action;
  final VoidCallback? onAction;
}

/// The snackbar on screen, or null. A new message replaces the current one.
class SnackNotifier extends Notifier<SnackMessage?> {
  int _next = 0;

  @override
  SnackMessage? build() => null;

  /// Shows [text]; [action] (for example "Undo") calls [onAction] and hides it.
  int show(String text, {String? action, VoidCallback? onAction}) {
    final id = _next++;
    state = SnackMessage(
      id: id,
      text: text,
      action: action,
      onAction: onAction,
    );
    return id;
  }

  /// Hides message [id], or whatever is showing when [id] is null.
  void hide([int? id]) {
    if (state != null && (id == null || state!.id == id)) state = null;
  }
}

final snackProvider = NotifierProvider<SnackNotifier, SnackMessage?>(
  SnackNotifier.new,
);

/// Shows [snackProvider]'s message as a floating snackbar: it rises in 200 ms, stays for
/// the look's snack time, and takes only its own space, so taps around it go through.
class SnackHost extends ConsumerStatefulWidget {
  const SnackHost({super.key});

  @override
  ConsumerState<SnackHost> createState() => _SnackHostState();
}

class _SnackHostState extends ConsumerState<SnackHost>
    with SingleTickerProviderStateMixin {
  late final AnimationController _show = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
    reverseDuration: const Duration(milliseconds: 160),
  );
  SnackMessage? _shown;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _show.dispose();
    super.dispose();
  }

  void _onMessage(SnackMessage? message) {
    _timer?.cancel();
    if (message == null) {
      _show.reverse();
      return;
    }
    setState(() => _shown = message);
    _show.forward(from: _show.value > 0.5 ? 0.6 : 0);
    _timer = Timer(context.tada.motion.snack, () {
      if (mounted) ref.read(snackProvider.notifier).hide(message.id);
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(snackProvider, (_, message) => _onMessage(message));
    final message = _shown;
    if (message == null) return const SizedBox.shrink();
    final tada = context.tada;
    final c = tada.colors;
    final shape = tada.shape;
    final view = ref.watch(currentViewProvider);
    final list = view.isSmart ? null : ref.watch(listProvider(view.listId!));
    final paint = list != null
        ? tada.paint(list.color)
        : view.isWeek
        ? tada.weekPaint
        : tada.todayPaint;
    final filled = tada.look.filledSnackAction;
    final textStyle = tada.text.snackStyle.copyWith(color: c.snackText);
    final curve = CurvedAnimation(
      parent: _show,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    void act() {
      ref.read(snackProvider.notifier).hide(message.id);
      message.onAction?.call();
    }

    final Widget? action = message.action == null
        ? null
        : filled
        ? Semantics(
            button: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: act,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: paint.base,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  message.action!,
                  style: tada.text.snackActionStyle.copyWith(
                    color: paint.onBase,
                  ),
                ),
              ),
            ),
          )
        : TextButton(
            style: TextButton.styleFrom(
              foregroundColor: c.snackActionColor,
              textStyle: tada.text.snackActionStyle,
              padding: const EdgeInsets.symmetric(horizontal: 14),
            ),
            onPressed: act,
            child: Text(message.action!),
          );

    return AnimatedBuilder(
      animation: curve,
      builder: (context, child) => _show.value == 0
          ? const SizedBox.shrink()
          : FractionalTranslation(
              translation: Offset(0, (1 - curve.value) * 0.6),
              child: Opacity(
                opacity: curve.value.clamp(0.0, 1.0),
                child: child,
              ),
            ),
      child: Semantics(
        liveRegion: true,
        container: true,
        child: Material(
          key: ValueKey('snack-${message.id}'),
          color: c.snackFill,
          elevation: 6,
          shadowColor: Colors.black.withValues(alpha: 0.3),
          borderRadius: BorderRadius.circular(shape.snackRadius),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: shape.snackHeight),
            child: Padding(
              padding: EdgeInsets.only(
                left: filled ? 20 : 16,
                right: message.action == null ? 16 : (filled ? 8 : 4),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      message.text,
                      style: textStyle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (action != null) ...[const SizedBox(width: 8), action],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
