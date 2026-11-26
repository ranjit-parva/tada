import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tada/data/models.dart' show ListColor;
import 'package:tada/theme/looks.dart' show lookProvider;
import 'package:tada/theme/tada_look.dart' show TadaColors;
import 'package:tada/theme/tada_theme.dart';

import 'celebrations.dart';
import 'check_circle.dart';
import 'combo.dart';
import 'daily_ring.dart';
import 'fun_engine.dart';
import 'fun_settings.dart';
import 'jelly_card.dart';
import 'streak_badge.dart';
import 'strike_text.dart';

/// The fun engine's playground, dressed as look B: a sample list to tick off and a button
/// per celebration, without the real screens.
///
/// ```sh
/// flutter run -t lib/fun/playground_main.dart -d web-server \
///   --web-hostname 127.0.0.1 --web-port 4351
/// ```
///
/// Query parameters: `?demo=check|combo|jackpot|cleared|undo|calm` plays one shortly after
/// load (for `tool/shot.sh`); `?color=violet|blue|orange|teal|pink|yellow` picks the
/// list colour; `?slow=8` plays everything 8 times slower; `?wait=2500` is how long after
/// load a demo starts (the web fetches its emoji font meanwhile).
void main() {
  runApp(const ProviderScope(child: PlaygroundApp()));
}

/// The sample list's colour names (`?color=`), painted by the current look.
const Map<String, ListColor> playgroundColors = {
  'violet': ListColor.violet,
  'blue': ListColor.blue,
  'orange': ListColor.orange,
  'teal': ListColor.teal,
  'pink': ListColor.pink,
  'yellow': ListColor.yellow,
};

/// The playground app: system light or dark.
class PlaygroundApp extends ConsumerWidget {
  const PlaygroundApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The app's own theme, so the celebrations read the look's palette as in the app.
    final look = ref.watch(lookProvider);
    return MaterialApp(
      title: 'Tada fun playground',
      debugShowCheckedModeBanner: false,
      theme: buildTadaTheme(look, Brightness.light),
      darkTheme: buildTadaTheme(look, Brightness.dark),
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

class _PlaygroundScreenState extends ConsumerState<PlaygroundScreen>
    with SingleTickerProviderStateMixin {
  static const _titles = [
    'Renew passport',
    'Pay electricity bill',
    'Water the plants',
    'Book dentist appointment',
    'Call mom',
  ];
  static const _emoji = '🏡';

  final List<GlobalKey> _checkKeys = [for (final _ in _titles) GlobalKey()];
  final List<bool> _done = [for (final _ in _titles) false];
  int _doneToday = 0;
  int _streak = 6;
  ListColor _list = ListColor.violet;
  late final AnimationController _hue = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
  );

  @override
  void initState() {
    super.initState();
    final params = Uri.base.queryParameters;
    _list = playgroundColors[params['color']] ?? _list;
    // Slow motion, to screenshot a moment mid-flight.
    timeDilation = (double.tryParse(params['slow'] ?? '') ?? 1).clamp(1, 50);
    // Preload the sounds and the emoji font.
    ref.read(celebrationsProvider);
    final demo = params['demo'];
    if (demo != null) {
      // Give the web's emoji font time to arrive (it is fetched on first use).
      final wait = int.tryParse(params['wait'] ?? '') ?? 2500;
      _afterFrame(() => Timer(Duration(milliseconds: wait), () => _demo(demo)));
    }
  }

  @override
  void dispose() {
    _hue.dispose();
    super.dispose();
  }

  Celebrations get _celebrations => ref.read(celebrationsProvider);

  /// The sample list's colour as the look paints it (what the screens pass).
  Color get _color => context.tada.paint(_list).base;

  /// Runs [action] after the next frame, making sure there is one.
  void _afterFrame(VoidCallback action) {
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => action())
      ..ensureVisualUpdate();
  }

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
      celebrations.taskCompletedWithEmoji(
        context,
        origin: origin,
        color: _color,
        emoji: _emoji,
        doneToday: _doneToday,
        streakDays: _streak,
      );
      if (_done.every((d) => d)) {
        celebrations.listCleared(context, listName: 'Personal', color: _color);
      }
    } else {
      _doneToday = math.max(_doneToday - 1, 0);
      if (_doneToday == 0) _streak--;
      celebrations.taskUncompleted(context, origin: origin);
    }
    setState(() {});
  }

  void _tick(int i) {
    if (i < 0 || _done[i]) return;
    _toggle(i, true, _checkCentre(i));
  }

  int get _firstOpen => _done.indexWhere((d) => !d);

  void _reset() => setState(() {
    for (var i = 0; i < _done.length; i++) {
      _done[i] = false;
    }
    _doneToday = 0;
    _streak = 6;
  });

  Future<void> _combo() async {
    _reset();
    await Future<void>.delayed(const Duration(milliseconds: 250));
    for (var i = 0; i < 4; i++) {
      if (!mounted) return;
      _tick(i);
      await Future<void>.delayed(const Duration(milliseconds: 450));
    }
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
      _streak = 7;
    });
    _afterFrame(() => _tick(_done.length - 1));
  }

  void _undo() {
    if (_firstOpen == 0) _tick(0);
    Timer(const Duration(milliseconds: 700), () {
      final last = _done.lastIndexWhere((d) => d);
      if (last >= 0 && mounted) _toggle(last, false, _checkCentre(last));
    });
  }

  void _demo(String name) {
    if (!mounted) return;
    switch (name) {
      case 'check':
        _tick(2);
      case 'combo':
        _combo();
      case 'jackpot':
        _jackpot();
      case 'cleared':
        _cleared();
      case 'undo':
        _undo();
      case 'calm':
        ref.read(funSettingsProvider.notifier).setCalm(true);
        _afterFrame(() => _tick(0));
    }
  }

  @override
  Widget build(BuildContext context) {
    // The screens may sweep the page's hue at x5; the playground shows how.
    ref.listen(comboStepProvider, (_, step) {
      if (step == 5 && !(ref.read(funSettingsProvider).calmIn(context))) {
        _hue.forward(from: 0);
      }
    });
    final settings = ref.watch(funSettingsProvider);
    final calm = settings.calm;
    final tada = context.tada;
    final chrome = tada.colors;
    final paint = tada.paint(_list);
    return AnimatedBuilder(
      animation: _hue,
      builder: (context, child) => _hue.isAnimating
          ? ColorFiltered(
              colorFilter: _hueRotation(_hue.value * 2 * math.pi),
              child: child,
            )
          : child!,
      child: Scaffold(
        backgroundColor: Color.alphaBlend(
          paint.base.withValues(alpha: chrome.isDark ? 0.14 : 0.10),
          chrome.bg,
        ),
        body: SafeArea(
          child: DefaultTextStyle.merge(
            style: TextStyle(color: chrome.ink),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(0, 8, 0, 32),
              children: [
                _Header(
                  done: _doneToday,
                  goal: _titles.length,
                  streak: _streak,
                  color: _color,
                  ring: chrome.isDark ? paint.light : paint.deep,
                  chrome: chrome,
                  calm: calm,
                ),
                const SizedBox(height: 10),
                for (var i = 0; i < _titles.length; i++)
                  _TaskCard(
                    key: ValueKey(i),
                    checkKey: _checkKeys[i],
                    title: _titles[i],
                    done: _done[i],
                    color: _color,
                    chrome: chrome,
                    calm: calm,
                    onPressDown: (origin) =>
                        _celebrations.checkPressed(context, origin: origin),
                    onChanged: (value, origin) => _toggle(i, value, origin),
                  ),
                const SizedBox(height: 16),
                _Section(
                  title: 'Celebrations',
                  chrome: chrome,
                  children: [
                    _Chip(
                      'Tick',
                      () => _firstOpen < 0 ? _reset() : _tick(_firstOpen),
                    ),
                    _Chip('Combo', _combo),
                    _Chip('Piñata', _jackpot),
                    _Chip('Balloons', _cleared),
                    _Chip('Undo', _undo),
                    _Chip('Reset', _reset),
                  ],
                ),
                _Section(
                  title: 'Colour',
                  chrome: chrome,
                  children: [
                    for (final MapEntry(:key, :value)
                        in playgroundColors.entries)
                      _Swatch(
                        color: tada.paint(value).base,
                        label: key,
                        selected: value == _list,
                        ink: chrome.ink,
                        onTap: () => setState(() => _list = value),
                      ),
                  ],
                ),
                _Section(
                  title: 'Settings',
                  chrome: chrome,
                  children: [
                    _Toggle(
                      'Sound',
                      settings.sound,
                      (v) => ref.read(funSettingsProvider.notifier).setSound(v),
                    ),
                    _Toggle(
                      'Haptics',
                      settings.haptics,
                      (v) =>
                          ref.read(funSettingsProvider.notifier).setHaptics(v),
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
        ),
      ),
    );
  }

  /// A colour matrix turning hues by [angle] radians.
  static ColorFilter _hueRotation(double angle) {
    final c = math.cos(angle);
    final s = math.sin(angle);
    return ColorFilter.matrix([
      0.213 + c * 0.787 - s * 0.213,
      0.715 - c * 0.715 - s * 0.715,
      0.072 - c * 0.072 + s * 0.928,
      0,
      0, //
      0.213 - c * 0.213 + s * 0.143,
      0.715 + c * 0.285 + s * 0.140,
      0.072 - c * 0.072 - s * 0.283,
      0,
      0,
      0.213 - c * 0.213 - s * 0.787,
      0.715 - c * 0.715 + s * 0.715,
      0.072 + c * 0.928 + s * 0.072,
      0,
      0,
      0, 0, 0, 1, 0,
    ]);
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.done,
    required this.goal,
    required this.streak,
    required this.color,
    required this.ring,
    required this.chrome,
    required this.calm,
  });

  final int done, goal, streak;
  final Color color, ring;
  final TadaColors chrome;
  final bool? calm;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Row(
        children: [
          DailyRing(
            done: done,
            goal: goal,
            color: ring,
            calm: calm,
            child: Container(
              width: 52,
              height: 52,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              child: const Text(
                '🏡',
                style: TextStyle(fontSize: 28, height: 1),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Personal',
              style: TextStyle(
                fontFamily: 'Fredoka',
                fontSize: 30,
                height: 36 / 30,
                fontWeight: FontWeight.w600,
                color: chrome.ink,
              ),
            ),
          ),
          StreakBadge(
            days: streak,
            lit: done > 0,
            background: chrome.surface,
            shadowColor: color,
            textStyle: TextStyle(
              fontFamily: 'Fredoka',
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: chrome.ink,
            ),
            calm: calm,
          ),
        ],
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({
    super.key,
    required this.checkKey,
    required this.title,
    required this.done,
    required this.color,
    required this.chrome,
    required this.calm,
    required this.onPressDown,
    required this.onChanged,
  });

  final GlobalKey checkKey;
  final String title;
  final bool done;
  final Color color;
  final TadaColors chrome;
  final bool? calm;
  final void Function(Offset origin) onPressDown;
  final CheckChanged onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: JellyCard(
        done: done,
        tint: color,
        calm: calm,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          decoration: BoxDecoration(
            color: chrome.surface,
            borderRadius: BorderRadius.circular(20),
            boxShadow: chrome.isDark
                ? const [
                    BoxShadow(
                      color: Color(0x73000000),
                      offset: Offset(0, 6),
                      blurRadius: 16,
                    ),
                  ]
                : [
                    BoxShadow(
                      color: color.withValues(alpha: 0.18),
                      offset: const Offset(0, 6),
                      blurRadius: 16,
                    ),
                    BoxShadow(
                      color: color.withValues(alpha: 0.10),
                      offset: const Offset(0, 2),
                    ),
                  ],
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
              const SizedBox(width: 2),
              Expanded(
                child: StrikeText(
                  title,
                  struck: done,
                  calm: calm,
                  maxLines: 1,
                  lineColor: color.withValues(alpha: 0.7),
                  struckColor: chrome.ink3,
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 16,
                    height: 22 / 16,
                    fontWeight: FontWeight.w700,
                    color: chrome.ink,
                  ),
                ),
              ),
              const SizedBox(width: 12),
            ],
          ),
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.chrome,
    required this.children,
  });

  final String title;
  final TadaColors chrome;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title.toUpperCase(),
            style: TextStyle(
              fontSize: 11,
              letterSpacing: 1.2,
              fontWeight: FontWeight.w700,
              color: chrome.ink2,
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
    required this.ink,
    required this.onTap,
  });

  final Color color, ink;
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
              color: selected ? ink : Colors.transparent,
              width: 2.5,
            ),
          ),
        ),
      ),
    );
  }
}
