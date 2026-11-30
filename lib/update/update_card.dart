import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tada/data/data.dart';
import 'package:tada/theme/tada_look.dart';
import 'package:tada/theme/tada_theme.dart';

import 'release.dart';
import 'update_platform.dart';
import 'updates.dart';

/// Where an update is.
enum UpdateStep {
  /// "✨ Tada 0.1.3 is here": the notes, Update and Later.
  offer,

  /// The APK is coming down; the ring fills.
  downloading,

  /// Android's one-time "Allow from this source" for Tada is still off.
  allow,

  /// Android's installer is open.
  installing,

  /// Back from the installer without updating (cancelled): Install tries again.
  ready,

  /// The download failed; the next launch tries again.
  failed,
}

/// Opens the update card for [release] in a sheet. Closing it is Later.
Future<void> showUpdateCard(BuildContext context, Release release) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => UpdateSheet(release: release),
    );

/// The update card's flow: Update downloads the APK with the ring, makes sure Android lets
/// Tada install (guiding through "Allow from this source" the first time), then opens
/// Android's installer, which replaces Tada and keeps its tasks.
class UpdateSheet extends ConsumerStatefulWidget {
  const UpdateSheet({super.key, required this.release});

  final Release release;

  @override
  ConsumerState<UpdateSheet> createState() => _UpdateSheetState();
}

class _UpdateSheetState extends ConsumerState<UpdateSheet> {
  UpdateStep _step = UpdateStep.offer;
  double _progress = 0;
  String? _path;
  UpdateCancel? _cancel;

  /// Tada went to the background (Settings, or the installer) since the last step.
  bool _away = false;
  late final AppLifecycleListener _lifecycle = AppLifecycleListener(
    onStateChange: _onLifecycle,
  );

  @override
  void initState() {
    super.initState();
    _lifecycle; // starts listening
  }

  @override
  void dispose() {
    _cancel?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  UpdatePlatform get _platform => ref.read(updatePlatformProvider);

  void _onLifecycle(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      if (_step == UpdateStep.allow || _step == UpdateStep.installing) {
        _away = true;
      }
      return;
    }
    if (!_away) return;
    _away = false;
    if (_step == UpdateStep.allow) {
      // Back from Settings: carry on if the switch is on now.
      _install();
    } else if (_step == UpdateStep.installing && mounted) {
      // Still running this version, so the installer was cancelled or failed.
      setState(() => _step = UpdateStep.ready);
    }
  }

  Future<void> _update() async {
    final cancel = _cancel = UpdateCancel();
    setState(() {
      _step = UpdateStep.downloading;
      _progress = 0;
    });
    try {
      final path = await _platform.download(
        widget.release,
        onProgress: (p) {
          if (mounted && !cancel.isCancelled) setState(() => _progress = p);
        },
        cancel: cancel,
      );
      if (!mounted || cancel.isCancelled) return;
      _path = path;
      await _install();
    } catch (_) {
      if (mounted && !cancel.isCancelled) {
        setState(() => _step = UpdateStep.failed);
      }
    }
  }

  Future<void> _install() async {
    final path = _path;
    if (path == null) return;
    if (!await _platform.canInstall()) {
      if (mounted) setState(() => _step = UpdateStep.allow);
      return;
    }
    if (!mounted) return;
    setState(() => _step = UpdateStep.installing);
    _away = false;
    if (!await _platform.install(path) && mounted) {
      setState(() => _step = UpdateStep.failed);
    }
  }

  Future<void> _allow() async {
    _away = false;
    await _platform.openInstallSettings();
  }

  void _close() {
    _cancel?.cancel();
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) => UpdateCard(
    release: widget.release,
    step: _step,
    progress: _progress,
    onUpdate: _update,
    onAllow: _allow,
    onInstall: _install,
    onLater: _close,
  );
}

/// Pop's update card: "✨ Tada 0.1.3 is here", what's new, and what to tap.
class UpdateCard extends StatelessWidget {
  const UpdateCard({
    super.key,
    required this.release,
    this.step = UpdateStep.offer,
    this.progress = 0,
    this.onUpdate,
    this.onAllow,
    this.onInstall,
    this.onLater,
  });

  final Release release;
  final UpdateStep step;

  /// The download, 0 to 1.
  final double progress;
  final VoidCallback? onUpdate;
  final VoidCallback? onAllow;
  final VoidCallback? onInstall;

  /// Later, Cancel or OK: closes the card.
  final VoidCallback? onLater;

  @override
  Widget build(BuildContext context) {
    final tada = context.tada;
    final c = tada.colors;
    final grape = tada.paint(ListColor.violet);
    final body = tada.text.inputStyle.copyWith(color: c.ink, fontSize: 15);
    final quiet = tada.text.inputStyle.copyWith(color: c.ink2, fontSize: 14);

    final (
      String? secondary,
      String? primary,
      VoidCallback? onPrimary,
    ) = switch (step) {
      UpdateStep.offer => ('Later', 'Update', onUpdate),
      UpdateStep.downloading => ('Cancel', null, null),
      UpdateStep.allow => ('Later', 'Allow', onAllow),
      UpdateStep.installing => ('Later', null, null),
      UpdateStep.ready => ('Later', 'Install', onInstall),
      UpdateStep.failed => (null, 'OK', onLater),
    };

    return Padding(
      key: const ValueKey('update-card'),
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '✨ Tada ${release.version.name} is here',
            style: tada.text.sheetTitleStyle.copyWith(color: c.ink),
          ),
          const SizedBox(height: 4),
          Text(switch (step) {
            UpdateStep.offer => 'A new version is ready for your phone.',
            UpdateStep.downloading => 'Getting it for you…',
            UpdateStep.allow => 'Downloaded. One more step, just this once.',
            UpdateStep.installing => "Over to Android's installer.",
            UpdateStep.ready => 'Downloaded and ready to install.',
            UpdateStep.failed => "That didn't work this time.",
          }, style: quiet),
          const SizedBox(height: 14),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: switch (step) {
              UpdateStep.offer => _Bubble(
                color: Color.alphaBlend(
                  grape.base.withValues(alpha: c.isDark ? 0.22 : 0.12),
                  c.surface,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 240),
                  child: SingleChildScrollView(
                    child: Text(
                      release.notes.isEmpty
                          ? 'Small fixes and polish.'
                          : release.notes,
                      key: const ValueKey('update-notes'),
                      style: body,
                    ),
                  ),
                ),
              ),
              UpdateStep.downloading => _ProgressRow(
                value: progress,
                color: grape,
                title: 'Downloading…',
                detail: _sizes(progress, release.apkSize),
              ),
              UpdateStep.allow => _Bubble(
                color: Color.alphaBlend(
                  tada.todayPaint.base.withValues(
                    alpha: c.isDark ? 0.20 : 0.28,
                  ),
                  c.surface,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Let Tada install updates',
                      style: tada.text.display(
                        body.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Android asks once before an app can install updates. '
                      'Tap Allow, switch on "Allow from this source", then come '
                      'back to Tada.',
                      key: const ValueKey('update-allow-help'),
                      style: body,
                    ),
                  ],
                ),
              ),
              UpdateStep.installing => _ProgressRow(
                value: 1,
                color: grape,
                title: "Opening Android's installer",
                detail: 'Tap Update there. Your tasks stay put.',
              ),
              UpdateStep.ready => _ProgressRow(
                value: 1,
                color: grape,
                title: 'Ready when you are',
                detail: 'Tap Install to finish.',
              ),
              UpdateStep.failed => Text(
                "Couldn't download the update. Tada will try again next time.",
                style: body,
              ),
            },
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              if (secondary != null)
                TextButton(
                  key: const ValueKey('update-later'),
                  onPressed: onLater,
                  child: Text(secondary),
                ),
              const Spacer(),
              if (primary != null)
                FilledButton(
                  key: ValueKey('update-${primary.toLowerCase()}'),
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

  static String _sizes(double progress, int bytes) {
    if (bytes <= 0) return '${(progress * 100).round()}%';
    String mb(num b) => (b / (1024 * 1024)).toStringAsFixed(0);
    return '${mb(bytes * progress)} of ${mb(bytes)} MB';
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
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(18),
    ),
    child: child,
  );
}

/// The progress ring with what's happening beside it.
class _ProgressRow extends StatelessWidget {
  const _ProgressRow({
    required this.value,
    required this.color,
    required this.title,
    required this.detail,
  });

  final double value;
  final ListPaint color;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final tada = context.tada;
    final c = tada.colors;
    final percent = (value * 100).round();
    return Row(
      children: [
        Semantics(
          label: '$title $percent percent',
          excludeSemantics: true,
          child: SizedBox(
            width: 56,
            height: 56,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: value),
                    duration: const Duration(milliseconds: 250),
                    builder: (context, v, _) => CircularProgressIndicator(
                      key: const ValueKey('update-progress'),
                      value: v,
                      strokeWidth: 6,
                      strokeCap: StrokeCap.round,
                      color: color.base,
                      backgroundColor: c.chip,
                    ),
                  ),
                ),
                Text(
                  value >= 1 ? '✓' : '$percent%',
                  style: tada.text.chipStyle.copyWith(
                    color: color.textOn(c),
                    fontSize: value >= 1 ? 20 : 13,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: tada.text.display(
                  tada.text.inputStyle.copyWith(
                    color: c.ink,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                detail,
                style: tada.text.inputStyle.copyWith(
                  color: c.ink2,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
