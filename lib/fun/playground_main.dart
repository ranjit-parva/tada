import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'celebrations.dart';
import 'check_circle.dart';
import 'daily_ring.dart';
import 'fun_engine.dart';
import 'fun_settings.dart';
import 'fun_style.dart';
import 'particles.dart';
import 'streak_badge.dart';
import 'strike_text.dart';

/// The fun engine's playground: a sample list to tick off and a button per celebration.
///
/// ```sh
/// flutter run -t lib/fun/playground_main.dart -d web-server \
///   --web-hostname 127.0.0.1 --web-port 4351
/// ```
///
/// Query parameters: `?demo=check|combo|jackpot|cleared|undo|emoji|calm` plays one shortly
/// after load (for `tool/shot.sh`); `?color=iris|sky|mint|tangerine|rose|sunflower` picks the
/// list colour; `?slow=8` plays everything 8 times slower.
void main() {
  runApp(
    ProviderScope(
      overrides: [
        celebrationStyleProvider.overrideWith(
          (ref) => ref.watch(emojiModeProvider)
              ? emojiStyle
              : CelebrationStyle.neutral,
        ),
      ],
      child: const PlaygroundApp(),
    ),
  );
}

/// Whether the playground shows the emoji burst instead of the neutral confetti.
final emojiModeProvider = NotifierProvider<EmojiMode, bool>(EmojiMode.new);

/// Holds [emojiModeProvider].
class EmojiMode extends Notifier<bool> {
  @override
  bool build() => false;

  /// Turns emoji mode on or off.
  void set(bool on) => state = on;
}

/// A sample style: an emoji fountain, to show the engine does more than confetti.
const CelebrationStyle emojiStyle = CelebrationStyle(
  check: BurstSpec(
    count: 22,
    shapes: {ParticleShape.emoji: 2, ParticleShape.dot: 3},
    emoji: ['✨', '⭐', '💖', '🎉'],
    direction: -1.5708,
    spread: 1.9,
    speed: (380.0, 700.0),
    gravity: 1400,
    life: (1.1, 1.4),
  ),
);

/// Sample list colours.
const Map<String, Color> playgroundColors = {
  'iris': Color(0xFF6C5CFF),
  'sky': Color(0xFF2E9BFF),
  'mint': Color(0xFF12C98A),
  'tangerine': Color(0xFFFF9500),
  'rose': Color(0xFFFF4F9A),
  'sunflower': Color(0xFFFFC800),
};

/// The playground app: system light or dark.
class PlaygroundApp extends StatelessWidget {
  const PlaygroundApp({super.key});

  @override
  Widget build(BuildContext context) {
    ThemeData theme(Brightness brightness) => ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF6C5CFF),
        brightness: brightness,
        surface: brightness == Brightness.light
            ? const Color(0xFFFAF9F6)
            : const Color(0xFF131211),
      ),
    );
    return MaterialApp(
      title: 'Tada fun playground',
      debugShowCheckedModeBanner: false,
      theme: theme(Brightness.light),
      darkTheme: theme(Brightness.dark),
      home: const PlaygroundScreen(),
    );
  }
}

/// A sample list with the header ring and streak, and the celebration buttons.
class PlaygroundScreen extends ConsumerStatefulWidget {
  const PlaygroundScreen({super.key});

  @override
  ConsumerState<PlaygroundScreen> createState() => _PlaygroundScreenState();
}

class _PlaygroundScreenState extends ConsumerState<PlaygroundScreen> {
  static const _titles = [
    'Renew passport',
    'Pay electricity bill',
    'Water the plants',
    'Book dentist appointment',
    'Call mom',
  ];

  final List<GlobalKey> _checkKeys = [for (final _ in _titles) GlobalKey()];
  final List<bool> _done = [for (final _ in _titles) false];
  int _doneToday = 0;
  int _streak = 4;
  Color _color = playgroundColors['iris']!;

  @override
  void initState() {
    super.initState();
    final params = Uri.base.queryParameters;
    _color = playgroundColors[params['color']] ?? _color;
    // Slow motion, to screenshot a burst mid-flight.
    timeDilation = (double.tryParse(params['slow'] ?? '') ?? 1).clamp(1, 50);
    // Preload the sounds, and the emoji font for the emoji style.
    ref.read(celebrationsProvider);
    EmojiCache.prime(emojiStyle.check.emoji);
    final demo = params['demo'];
    if (demo != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Timer(const Duration(milliseconds: 500), () => _demo(demo));
      });
    }
  }

  Celebrations get _celebrations => ref.read(celebrationsProvider);

  Offset _checkCentre(int i) {
    final box = _checkKeys[i].currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return const Offset(40, 200);
    return box.localToGlobal(box.size.center(Offset.zero));
  }

  void _toggle(int i, bool value, Offset origin) {
    final celebrations = _celebrations;
    setState(() => _done[i] = value);
    if (value) {
      _doneToday++;
      if (_doneToday == 1) _streak++;
      celebrations.taskCompleted(
        context,
        origin: origin,
        color: _color,
        doneToday: _doneToday,
        streakDays: _streak,
      );
      if (_done.every((d) => d)) {
        celebrations.listCleared(context, listName: 'Personal', color: _color);
      }
    } else {
      _doneToday = (_doneToday - 1).clamp(0, 1 << 20);
      if (_doneToday == 0) _streak--;
      celebrations.taskUncompleted(context, origin: origin);
    }
    setState(() {});
  }

  void _tick(int i) {
    if (_done[i]) return;
    _toggle(i, true, _checkCentre(i));
  }

  int get _firstOpen => _done.indexWhere((d) => !d);

  void _reset() => setState(() {
    for (var i = 0; i < _done.length; i++) {
      _done[i] = false;
    }
    _doneToday = 0;
    _streak = 4;
  });

  Future<void> _combo() async {
    _reset();
    await Future<void>.delayed(const Duration(milliseconds: 250));
    for (var i = 0; i < 4; i++) {
      if (!mounted) return;
      _tick(i);
      await Future<void>.delayed(const Duration(milliseconds: 420));
    }
  }

  /// Runs [action] after the next frame, making sure there is one.
  void _afterFrame(VoidCallback action) {
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => action())
      ..ensureVisualUpdate();
  }

  void _jackpot() {
    final engine = _celebrations;
    if (engine is FunEngine) engine.jackpot.forceNext();
    if (_firstOpen < 0) _reset();
    _afterFrame(() => _tick(_firstOpen));
  }

  void _cleared() {
    setState(() {
      for (var i = 0; i < _done.length - 1; i++) {
        _done[i] = true;
      }
      _done[_done.length - 1] = false;
      _doneToday = _done.length - 1;
      _streak = 5;
    });
    _afterFrame(() => _tick(_done.length - 1));
  }

  void _undo() {
    if (_firstOpen == 0) {
      _tick(0);
    }
    Timer(const Duration(milliseconds: 700), () {
      final last = _done.lastIndexWhere((d) => d);
      if (last >= 0 && mounted) _toggle(last, false, _checkCentre(last));
    });
  }

  void _demo(String name) {
    if (!mounted) return;
    switch (name) {
      case 'check':
        _tick(0);
      case 'combo':
        _combo();
      case 'jackpot':
        _jackpot();
      case 'cleared':
        _cleared();
      case 'undo':
        _undo();
      case 'emoji':
        ref.read(emojiModeProvider.notifier).set(true);
        _afterFrame(() => _tick(0));
      case 'calm':
        ref.read(funSettingsProvider.notifier).setCalm(true);
        _afterFrame(() => _tick(0));
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(funSettingsProvider);
    final calm = settings.calm;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final emoji = ref.watch(emojiModeProvider);
    return Scaffold(
      backgroundColor: colors.surface,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(0, 12, 0, 32),
          children: [
            _Header(
              done: _doneToday,
              goal: _titles.length,
              streak: _streak,
              color: _color,
              calm: calm,
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < _titles.length; i++)
              _TaskRow(
                key: ValueKey(i),
                checkKey: _checkKeys[i],
                title: _titles[i],
                done: _done[i],
                color: _color,
                calm: calm,
                onPressDown: (origin) =>
                    _celebrations.checkPressed(context, origin: origin),
                onChanged: (value, origin) => _toggle(i, value, origin),
              ),
            const SizedBox(height: 20),
            _Section(
              title: 'Celebrations',
              children: [
                _Chip(
                  'Check',
                  () => _firstOpen < 0 ? _reset() : _tick(_firstOpen),
                ),
                _Chip('Combo ×4', _combo),
                _Chip('Jackpot', _jackpot),
                _Chip('List cleared', _cleared),
                _Chip('Undo', _undo),
                _Chip(
                  emoji ? 'Confetti' : 'Emoji',
                  () => ref.read(emojiModeProvider.notifier).set(!emoji),
                ),
                _Chip('Reset', _reset),
              ],
            ),
            _Section(
              title: 'Colour',
              children: [
                for (final MapEntry(:key, :value) in playgroundColors.entries)
                  _Swatch(
                    color: value,
                    label: key,
                    selected: value == _color,
                    onTap: () => setState(() => _color = value),
                  ),
              ],
            ),
            _Section(
              title: 'Settings',
              children: [
                _Toggle(
                  'Sound',
                  settings.sound,
                  (v) => ref.read(funSettingsProvider.notifier).setSound(v),
                ),
                _Toggle(
                  'Haptics',
                  settings.haptics,
                  (v) => ref.read(funSettingsProvider.notifier).setHaptics(v),
                ),
                _Toggle(
                  'Calm',
                  settings.calmIn(context),
                  (v) => ref.read(funSettingsProvider.notifier).setCalm(v),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.done,
    required this.goal,
    required this.streak,
    required this.color,
    required this.calm,
  });

  final int done, goal, streak;
  final Color color;
  final bool? calm;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 20, 4),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                Text(
                  'Personal',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.8,
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ),
          ),
          StreakBadge(days: streak, lit: done > 0, calm: calm),
          const SizedBox(width: 14),
          DailyRing(
            done: done,
            goal: goal,
            color: color,
            calm: calm,
            child: Text(
              '$done',
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TaskRow extends StatelessWidget {
  const _TaskRow({
    super.key,
    required this.checkKey,
    required this.title,
    required this.done,
    required this.color,
    required this.calm,
    required this.onPressDown,
    required this.onChanged,
  });

  final GlobalKey checkKey;
  final String title;
  final bool done;
  final Color color;
  final bool? calm;
  final void Function(Offset origin) onPressDown;
  final CheckChanged onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      height: 60,
      padding: const EdgeInsets.only(left: 12, right: 20),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
      ),
      child: Row(
        children: [
          TadaCheck(
            key: checkKey,
            value: done,
            color: color,
            calm: calm,
            semanticLabel: title,
            onPressDown: onPressDown,
            onChanged: onChanged,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: StrikeText(
              title,
              struck: done,
              calm: calm,
              maxLines: 1,
              style: theme.textTheme.bodyLarge?.copyWith(
                fontSize: 16,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title.toUpperCase(),
            style: theme.textTheme.labelSmall?.copyWith(
              letterSpacing: 1.2,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: children),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.label, this.onPressed);

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) =>
      ActionChip(label: Text(label), onPressed: onPressed);
}

class _Toggle extends StatelessWidget {
  const _Toggle(this.label, this.value, this.onChanged);

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) =>
      FilterChip(label: Text(label), selected: value, onSelected: onChanged);
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.color,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(
              color: selected
                  ? Theme.of(context).colorScheme.onSurface
                  : Colors.transparent,
              width: 2.5,
            ),
          ),
        ),
      ),
    );
  }
}
