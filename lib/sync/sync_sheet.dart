import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tada/data/data.dart';
import 'package:tada/theme/tada_look.dart';
import 'package:tada/theme/tada_theme.dart';
import 'package:tada/ui/bubble.dart';

import 'sync_controller.dart';
import 'sync_providers.dart';

/// Opens the sync sheet (⋮ › Sync with Google): what sync does and Sign in with Google,
/// or the account, how up to date it is, and Sign out.
Future<void> showSyncSheet(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (context) => const SyncSheet(),
);

/// The sheet's flow over [SyncController]; [SyncCard] draws it.
class SyncSheet extends ConsumerStatefulWidget {
  const SyncSheet({super.key});

  @override
  ConsumerState<SyncSheet> createState() => _SyncSheetState();
}

class _SyncSheetState extends ConsumerState<SyncSheet> {
  bool _confirmSignOut = false;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(syncStateProvider);
    final controller = ref.watch(syncControllerProvider);
    if (_confirmSignOut && state.phase != SyncPhase.on && state.phase != SyncPhase.paused) {
      _confirmSignOut = false;
    }
    return SyncCard(
      state: state,
      confirmingSignOut: _confirmSignOut,
      onSignIn: () => controller?.signIn(),
      onSignOut: () {
        if (_confirmSignOut) {
          setState(() => _confirmSignOut = false);
          controller?.signOut();
        } else {
          setState(() => _confirmSignOut = true);
        }
      },
      onCancel: () => setState(() => _confirmSignOut = false),
      onClose: () => Navigator.of(context).maybePop(),
    );
  }
}

/// Pop's sync card, for each [SyncState].
class SyncCard extends StatelessWidget {
  const SyncCard({
    super.key,
    required this.state,
    this.confirmingSignOut = false,
    this.onSignIn,
    this.onSignOut,
    this.onCancel,
    this.onClose,
  });

  final SyncState state;

  /// Sign out was tapped once: the card asks to be sure.
  final bool confirmingSignOut;
  final VoidCallback? onSignIn;
  final VoidCallback? onSignOut;
  final VoidCallback? onCancel;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final tada = context.tada;
    final c = tada.colors;
    final grape = tada.paint(ListColor.violet);
    final body = tada.text.inputStyle.copyWith(color: c.ink, fontSize: 15);
    final quiet = tada.text.inputStyle.copyWith(color: c.ink2, fontSize: 14);
    final strong = tada.text.display(body.copyWith(fontWeight: FontWeight.w600));
    final account = state.account;
    final phase = state.phase;

    final title = switch (phase) {
      SyncPhase.on || SyncPhase.signingOut => '☁️ Synced with Google',
      SyncPhase.paused => '☁️ Sync is paused',
      _ => '☁️ Sync with Google',
    };
    final subtitle = switch (phase) {
      SyncPhase.signingIn when state.step == SignInStep.merging =>
        'Bringing your lists together…',
      SyncPhase.signingIn => 'Signing in with Google…',
      SyncPhase.signingOut => 'Copying your lists to this device…',
      SyncPhase.paused => "Your changes are safe on this device.",
      SyncPhase.on => 'The same lists on every device signed in.',
      _ => 'The same lists on your phone and your Mac.',
    };

    Color tint(ListPaint paint, {double light = 0.12, double dark = 0.22}) =>
        Color.alphaBlend(
          paint.base.withValues(alpha: c.isDark ? dark : light),
          c.surface,
        );

    final Widget content = switch (phase) {
      SyncPhase.off || SyncPhase.unavailable => _Bubble(
        color: tint(grape),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Sign in with your Google account on your phone and your Mac, and '
              "both show the same lists, tasks and streak. Tick something off on "
              "one and it's done on the other a moment later.",
              key: const ValueKey('sync-explainer'),
              style: body,
            ),
            const SizedBox(height: 8),
            Text(
              'Offline, Tada carries on and catches up later. Signed out, '
              'everything stays on this device, as now.',
              style: quiet,
            ),
          ],
        ),
      ),
      SyncPhase.signingIn || SyncPhase.signingOut => _Working(
        color: grape,
        text: phase == SyncPhase.signingOut
            ? 'Your lists stay on this device.'
            : state.step == SignInStep.merging
            ? 'Nothing is doubled or lost.'
            : 'Pick your account in the window Google opens.',
      ),
      SyncPhase.on => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _AccountRow(account: account, paint: grape),
          const SizedBox(height: 12),
          if (confirmingSignOut)
            _Bubble(
              color: tint(tada.todayPaint, light: 0.28, dark: 0.20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Sign out of sync?', style: strong),
                  const SizedBox(height: 6),
                  Text(
                    'This device keeps a copy of your lists and carries on by '
                    'itself. Your account keeps them too, for your other devices.',
                    key: const ValueKey('sync-signout-help'),
                    style: body,
                  ),
                ],
              ),
            )
          else
            SyncHealthChip(health: state.health),
        ],
      ),
      SyncPhase.paused => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (account != null) ...[
            _AccountRow(account: account, paint: grape),
            const SizedBox(height: 12),
          ],
          _Bubble(
            color: tint(tada.todayPaint, light: 0.28, dark: 0.20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  state.problem ?? "Couldn't reach your Google account.",
                  key: const ValueKey('sync-problem'),
                  style: strong,
                ),
                const SizedBox(height: 6),
                Text(
                  'This is the copy on this device. What you change here is kept, '
                  'and joins your account when sync is back.',
                  style: body,
                ),
              ],
            ),
          ),
          if (confirmingSignOut) ...[
            const SizedBox(height: 10),
            Text(
              'Sign out? This device carries on with its own copy.',
              key: const ValueKey('sync-signout-help'),
              style: quiet,
            ),
          ],
        ],
      ),
    };

    final (String? secondary, VoidCallback? onSecondary) = switch (phase) {
      SyncPhase.off || SyncPhase.unavailable => ('Not now', onClose),
      SyncPhase.on || SyncPhase.paused when confirmingSignOut => ('Cancel', onCancel),
      SyncPhase.on || SyncPhase.paused => ('Sign out', onSignOut),
      _ => (null, null),
    };
    final (String? primary, VoidCallback? onPrimary) = switch (phase) {
      SyncPhase.off || SyncPhase.unavailable => ('Sign in with Google', onSignIn),
      SyncPhase.on || SyncPhase.paused when confirmingSignOut => ('Sign out', onSignOut),
      SyncPhase.on => ('Done', onClose),
      SyncPhase.paused => ('Try again', onSignIn),
      _ => (null, null),
    };

    return Padding(
      key: const ValueKey('sync-card'),
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, style: tada.text.sheetTitleStyle.copyWith(color: c.ink)),
          const SizedBox(height: 4),
          Text(subtitle, style: quiet),
          const SizedBox(height: 14),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: content,
          ),
          if (state.problem != null && phase == SyncPhase.off) ...[
            const SizedBox(height: 10),
            Text(
              state.problem!,
              key: const ValueKey('sync-problem'),
              style: body.copyWith(color: c.danger),
            ),
          ],
          const SizedBox(height: 18),
          // Side by side, or stacked when the words don't fit.
          OverflowBar(
            alignment: MainAxisAlignment.spaceBetween,
            overflowAlignment: OverflowBarAlignment.end,
            overflowSpacing: 6,
            children: [
              if (secondary != null)
                TextButton(
                  key: ValueKey('sync-${_key(secondary)}'),
                  onPressed: onSecondary,
                  child: Text(secondary),
                )
              else
                const SizedBox.shrink(),
              if (primary != null)
                FilledButton(
                  key: ValueKey('sync-${_key(primary)}'),
                  onPressed: onPrimary,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Text(primary),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  static String _key(String label) =>
      label.toLowerCase().replaceAll(RegExp('[^a-z]+'), '-');
}

/// "✓ Synced", "Saving…", "Offline…": how up to date this device is.
class SyncHealthChip extends StatelessWidget {
  const SyncHealthChip({super.key, required this.health});

  final SyncHealth health;

  @override
  Widget build(BuildContext context) {
    final tada = context.tada;
    final c = tada.colors;
    final (paint, label) = switch (health) {
      SyncHealth.synced => (tada.paint(ListColor.green), '✓ Synced'),
      SyncHealth.saving => (tada.paint(ListColor.blue), 'Saving…'),
      SyncHealth.connecting => (tada.paint(ListColor.blue), 'Connecting…'),
      SyncHealth.offline => (
        tada.paint(ListColor.orange),
        "Offline: changes sync when you're back",
      ),
    };
    return Container(
      key: const ValueKey('sync-health'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: tada.chipFill(paint),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: tada.text.chipStyle.copyWith(color: paint.textOn(c), fontSize: 14),
      ),
    );
  }
}

/// A word for the menu row: On, Offline, Paused; nothing while signed out.
class SyncMenuLabel extends ConsumerWidget {
  const SyncMenuLabel({super.key, this.style});

  final TextStyle? style;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(syncStateProvider);
    final label = switch (state.phase) {
      SyncPhase.on when state.health == SyncHealth.offline => 'Offline',
      SyncPhase.on => 'On',
      SyncPhase.paused => 'Paused',
      SyncPhase.signingIn || SyncPhase.signingOut => '…',
      _ => '',
    };
    return Text(label, key: const ValueKey('sync-menu-label'), style: style);
  }
}

/// The home screen's one hint about sync: shown while sync is available and off, until
/// it's dismissed or used, then never again.
class SyncHint extends ConsumerStatefulWidget {
  const SyncHint({super.key});

  @override
  ConsumerState<SyncHint> createState() => _SyncHintState();
}

class _SyncHintState extends ConsumerState<SyncHint> {
  bool _gone = false;

  void _dismiss() {
    setState(() => _gone = true);
    ref.read(syncControllerProvider)?.dismissHint();
  }

  @override
  Widget build(BuildContext context) {
    final controller = ref.watch(syncControllerProvider);
    final state = ref.watch(syncStateProvider);
    final show = controller != null &&
        !_gone &&
        !controller.hintDone &&
        state.phase == SyncPhase.off;
    final tada = context.tada;
    final c = tada.colors;
    final grape = tada.paint(ListColor.violet);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      child: !show
          ? const SizedBox.shrink()
          : Container(
              key: const ValueKey('sync-hint'),
              padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                    color: c.isDark
                        ? const Color(0x66000000)
                        : grape.base.withValues(alpha: 0.28),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Bubble(
                    size: 36,
                    color: grape.base,
                    child: const Text('☁️', style: TextStyle(fontSize: 18, height: 1.15)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        _dismiss();
                        showSyncSheet(context);
                      },
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Your lists on your phone and Mac',
                            style: tada.text.display(
                              tada.text.inputStyle.copyWith(
                                color: c.ink,
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Text(
                            'Sync with Google: tap to see how',
                            style: tada.text.inputStyle.copyWith(
                              color: c.ink2,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('sync-hint-close'),
                    tooltip: 'Dismiss',
                    icon: Icon(Icons.close_rounded, size: 20, color: c.ink2),
                    onPressed: _dismiss,
                  ),
                ],
              ),
            ),
    );
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({required this.account, required this.paint});

  final SyncAccount? account;
  final ListPaint paint;

  @override
  Widget build(BuildContext context) {
    final tada = context.tada;
    final c = tada.colors;
    final name = account?.name ?? '';
    final email = account?.email ?? '';
    final initial = (name.isNotEmpty ? name : email).characters.firstOrNull ?? '☺';
    return Row(
      key: const ValueKey('sync-account'),
      children: [
        Bubble(
          size: 44,
          color: paint.base,
          child: Text(
            initial.toUpperCase(),
            style: tada.text.display(
              TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: paint.onBase),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name.isNotEmpty ? name : (email.isNotEmpty ? email : 'Your Google account'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tada.text.display(
                  tada.text.inputStyle.copyWith(
                    color: c.ink,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (name.isNotEmpty && email.isNotEmpty)
                Text(
                  email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tada.text.inputStyle.copyWith(color: c.ink2, fontSize: 14),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.color, required this.child});

  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(18)),
    child: child,
  );
}

/// A spinner with a line beside it, while signing in or out.
class _Working extends StatelessWidget {
  const _Working({required this.color, required this.text});

  final ListPaint color;
  final String text;

  @override
  Widget build(BuildContext context) {
    final tada = context.tada;
    final c = tada.colors;
    return Row(
      children: [
        SizedBox(
          width: 40,
          height: 40,
          child: CircularProgressIndicator(
            key: const ValueKey('sync-working'),
            strokeWidth: 5,
            strokeCap: StrokeCap.round,
            color: color.base,
            backgroundColor: c.chip,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Text(
            text,
            style: tada.text.inputStyle.copyWith(color: c.ink, fontSize: 15),
          ),
        ),
      ],
    );
  }
}
