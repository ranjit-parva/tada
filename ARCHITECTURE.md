# Tada architecture

Tada is a simple, fun to-do app: lists, due dates and quick add like Google Tasks, with a celebration every time you finish something.

One Flutter codebase runs in Chrome on Ranjit's Mac now (at phone size, 412x915) and builds an Android APK later.

## Stack

- Flutter 3.50.1 (Dart 3.14) from Homebrew, at `/opt/homebrew/share/flutter`; analytics are off.
- Material comes from the `material_ui` package: `import 'package:material_ui/material_ui.dart';`. `package:flutter/material.dart` is deprecated in this Flutter and the analyzer flags it. Cupertino likewise: `package:cupertino_ui/cupertino_ui.dart`. `package:flutter/widgets.dart` is fine.
- State: `flutter_riverpod` 3 with plain providers, no code generation.
- Every package must support web and Android (check the platform badges on pub.dev).
- Android and macOS builds need the Android SDK and Xcode, which aren't installed yet (T7 asks Ranjit first). Build and check for the web.

## Folders and owners

| Path | Owner | What |
| --- | --- | --- |
| `lib/main.dart` | T1, then T3 | `runApp(ProviderScope(...))`; T3 may add storage setup |
| `lib/app.dart` | T1, then T4 | `MaterialApp`, themes, home; T4 swaps in its theme and screens |
| `lib/data/` | T3 `core` | models, storage, repository, quick-add parser, stats |
| `lib/state/` | T3 `core` | Riverpod providers over `lib/data/` |
| `lib/ui/`, `lib/theme/` | T4 `screens` | screens, widgets, colours, type, themes |
| `lib/fun/` | T5 `fun` | the celebration engine; `celebrations.dart` is shared (below) |
| `assets/fonts/` | T4 `screens` | font files, declared under `flutter: fonts:` |
| `assets/sounds/` | T5 `fun` | sounds, declared under `flutter: assets:` |
| `tool/` | T1, T6 | dev, Mac and screenshot scripts |
| `test/data/`, `test/ui/`, `test/fun/` | T3, T4, T5 | tests for what each owns |

Each folder has a one-line README.md naming its owner. Change another owner's files only additively (a new provider, a new member with a default body), never by rewriting them.

## The celebration contract

`lib/fun/celebrations.dart` is the one seam between the screens (T4), which call it, and the fun engine (T5), which implements it:

```dart
abstract class Celebrations {
  void taskCompleted(BuildContext context, {required Offset origin, required Color color,
      required int doneToday, required int streakDays});
  void taskUncompleted(BuildContext context, {required Offset origin});
  void listCleared(BuildContext context, {required String listName, required Color color});
}

final celebrationsProvider = Provider<Celebrations>((ref) => const NoopCelebrations());
```

- T4 calls `ref.read(celebrationsProvider).taskCompleted(...)` when a task is ticked off. `origin` is the centre of its check box in global coordinates, `color` the list's colour; `doneToday` (including this task) and `streakDays` (days in a row with a finished task, including today) come from T3's stats.
- T4 calls `listCleared` right after `taskCompleted` when that task emptied its list, and `taskUncompleted` on untick or undo.
- T5 extends `Celebrations` and changes `celebrationsProvider` to return its engine. Until then it returns `NoopCelebrations`.
- Calls are fire-and-forget and never throw. Read what you need from `context` synchronously (for example `Overlay.of(context)`): the task's row may be gone a frame later.
- Either side may add members, additively, each with a default body in `Celebrations` so implementations keep compiling.
- In tests: `ProviderScope(overrides: [celebrationsProvider.overrideWithValue(fake)], child: ...)`.

## Run

Dev server with hot reload (debug build). Open the URL it prints, http://127.0.0.1:4321, in Chrome:

```sh
tool/dev.sh                               # r hot reload, R hot restart, q quit
PORT=4341 tool/dev.sh                     # another port (workers: see Ports)
kill -USR1 "$(cat .dart_tool/dev.pid)"    # hot reload without a terminal
kill -USR2 "$(cat .dart_tool/dev.pid)"    # hot restart without a terminal
kill "$(cat .dart_tool/dev.pid)"          # stop it
```

With no browser connected, a reload still recompiles ("Recompile complete. No client connected."), and the next page load, such as the next `tool/shot.sh`, shows the change. Don't use `flutter run -d chrome` or `-d macos`: they open windows on Ranjit's screen.

Release web build, into `build/web`, with CanvasKit bundled instead of fetched from Google's CDN:

```sh
flutter build web --release --no-web-resources-cdn
```

On the Mac (for Ranjit; T6 turns it into a one-click app):

```sh
tool/mac.sh               # build, serve build/web on 127.0.0.1:4321, open a 412x915 Chrome window
NO_OPEN=1 tool/mac.sh     # build and serve only, for checks; Ctrl-C or kill stops the server
```

Ports: Tada keeps its data in browser storage, which belongs to one origin (host and port), so Ranjit's Tada always runs on `127.0.0.1:4321`. Workers running side by side use their own port with `PORT=`: `core` 4331, `screens` 4341, `fun` 4351, `mac-launch` 4361. Screenshots use a throwaway Chrome profile, so they never touch Ranjit's data.

## Test and screenshot

```sh
flutter analyze             # must say "No issues found!"
flutter test                # tests under test/
flutter build web           # must build
tool/shot.sh http://127.0.0.1:4341/ "$SCRATCH/home.png"                     # 412x915, light
THEME=dark SCALE=2 tool/shot.sh http://127.0.0.1:4341/ "$SCRATCH/dark.png"  # 824x1830 px
```

`$SCRATCH` stands for your scratch folder outside the repo.

`flutter test` prints two "ink_sparkle.frag is incompatible with SkSL" / "impellerc failure" warnings from the SDK and `material_ui`; they are harmless. For taps and flows, write widget tests (`tester.tap`): they run in milliseconds.

`tool/shot.sh <url> <out.png> [width height]` drives headless Chrome over the DevTools protocol (`tool/shot.mjs`, plain Node, no packages):

- It waits for Flutter's `flutter-first-frame` event (up to `TIMEOUT_MS`, default 45000), then `SETTLE_MS` (default 1500) for fonts and entrance animations, and captures the viewport. About 4 s for a release build, 7 s for the dev server.
- It prints the page's errors, uncaught exceptions, failed loads and Flutter's "EXCEPTION CAUGHT BY" banners to stderr. Read them.
- Exit 0 ok; 1 bad usage or the page didn't load (is the server up?); 3 Flutter never painted (the PNG is still written).
- Look at every screenshot (the Read tool shows PNGs). Keep them outside the repo.

Why these Chrome flags and calls:

| Flag or call | Why |
| --- | --- |
| `--headless=new` | no window on Ranjit's screen; the same engine as normal Chrome |
| `--user-data-dir=.dart_tool/shot/...` | a throwaway profile per shot, then deleted; not Ranjit's |
| `--use-mock-keychain` | a fresh profile would otherwise ask for the macOS Keychain |
| `--use-angle=swiftshader` | software WebGL, so CanvasKit paints without a GPU ... |
| `--enable-unsafe-swiftshader` | ... which recent Chrome allows only with this flag |
| `--hide-scrollbars`, `--mute-audio` | clean shots; celebration sounds stay silent |
| `--remote-debugging-pipe` | the DevTools protocol over pipes: no port to pick or clash |
| `Emulation.setDeviceMetricsOverride` | the exact viewport (below) |
| `Emulation.setEmulatedMedia` | `THEME=light` or `dark` sets `prefers-color-scheme` |

Plain `chrome --headless=new --screenshot --window-size=412,915 --virtual-time-budget=...` paints, but lays the page out at about 500x828: Chrome clamps windows to at least 500 px wide and takes its hidden toolbar off the height. Hence the DevTools route.

## Working in this repo

- `~/ws/tada` is a local git repo (branch `main`, no remote). It stays on `main` and clean: never edit or commit in it directly. Each worker works in its own worktree: `git -C ~/ws/tada worktree add ~/ws/tada-worktrees/<feature> -b <feature> main`.
- Merge when done and checked: in the worktree, `git rebase main` (a conflict in pubspec.yaml: keep both sides' dependencies, then regenerate pubspec.lock with `flutter pub get` and re-run the checks), then `git -C ~/ws/tada merge --ff-only <feature>` (if main moved meanwhile, rebase again). Leave the worktree in place afterwards.
- Before merging: `flutter analyze` clean, `flutter test` green, `flutter build web` OK, and for anything visible a `tool/shot.sh` screenshot you have looked at.
- Small commits with plain messages; no AI or Claude co-author trailer.

## Fun engine

T5's engine in `lib/fun/` makes finishing a task feel good: the check fills and springs, confetti bursts from the check box, a line of micro-copy pops out, quick ticks build a combo with rising chimes, about 1 tick in 20 is a jackpot, and a cleared list gets a full-screen moment. Every effect draws on one overlay layer that ignores pointers, so the row can vanish underneath and the next tap is never blocked.

What the screens use:

```dart
final celebrations = ref.read(celebrationsProvider);
final calm = ref.watch(funSettingsProvider).calm; // null: follow the platform

TadaCheck(
  value: task.done,
  color: list.color,
  calm: calm,
  semanticLabel: task.title,
  onPressDown: (origin) => celebrations.checkPressed(context, origin: origin),
  onChanged: (done, origin) {
    // update the task first, then:
    if (done) {
      celebrations.taskCompleted(context, origin: origin, color: list.color,
          doneToday: stats.doneToday, streakDays: stats.streakDays);
      if (listIsNowEmpty) {
        celebrations.listCleared(context, listName: list.name, color: list.color);
      }
    } else {
      celebrations.taskUncompleted(context, origin: origin);
    }
  },
)
StrikeText(task.title, struck: task.done, style: titleStyle, calm: calm)
DailyRing(done: stats.doneToday, goal: goal, color: list.color, calm: calm)
StreakBadge(days: stats.streakDays, lit: stats.doneToday > 0, calm: calm)
```

- `TadaCheck` animates at once on tap (the parent then updates `value`); a changed `value` (undo) animates back. `origin` is its centre in global coordinates, ready for the engine.
- `celebrations.lastMessage` holds the line just chosen ("Nice.", "×3 · On a roll!"), for an Undo snackbar. If the snackbar shows it, set `CelebrationStyle(floatingMessage: false)` so it isn't shown twice.
- `DailyRing` takes `segmented: true` and `segmentColors` (one per done task) for a ring painted in the lists' colours, and a `child` in its centre; it spins once when it fills.
- Read `celebrationsProvider` once at startup (for example in the home screen's `initState`): that preloads the sounds.

Settings (`lib/fun/fun_settings.dart`): `funSettingsProvider` holds `FunSettings(sound, haptics, calm)`, saved with `shared_preferences` under `fun.sound`, `fun.haptics` and `fun.calm`. `calm` is `null` until the user picks, which follows the platform's reduce-motion setting; show the toggle as `settings.calmIn(context)`. Change them with `ref.read(funSettingsProvider.notifier).setSound(bool)`, `setHaptics(bool)` and `setCalm(bool?)`. Calm mode: no particles, washes or labels, a 120 ms check, one soft sound.

The look (`lib/fun/fun_style.dart`): `celebrationStyleProvider` returns a `CelebrationStyle`: the bursts (`BurstSpec`: count, shapes, palette, speed, gravity, drag, spin, life, size, fade, emoji), the palette builder, the copy, combo window and top step, jackpot odds, volumes and the cleared-list timing. The engine reads it at every call; the defaults are neutral confetti in the list's colours until the look is picked.

| File | What |
| --- | --- |
| `celebrations.dart` | the contract and `celebrationsProvider` |
| `fun_engine.dart` | `FunEngine`: decides combo, jackpot and copy; schedules effects, sounds, haptics |
| `fun_layer.dart` | `FunLayer`, the overlay; effects: burst, ring, wash, label, card, delayed callback |
| `particles.dart` | `ParticleSystem` (one `CustomPainter`, capped at 140) and `BurstSpec` |
| `combo.dart`, `jackpot.dart`, `copy_deck.dart` | combo tracker, seedable jackpot roller, copy rotation |
| `fun_sounds.dart`, `sound_backend_*.dart` | Web Audio in the browser, low-latency `audioplayers` on Android |
| `fun_haptics.dart` | `HapticFeedback` on phones, nothing on the web |
| `check_circle.dart`, `strike_text.dart`, `daily_ring.dart`, `streak_badge.dart` | the widgets |
| `playground_main.dart` | the playground |

Sounds: `tool/make_sounds.py` (Python stdlib) renders every WAV in `assets/sounds/` from recipes (oscillators, notes, glides, envelopes, filters), 44.1 kHz mono, peaks at -12 dBFS or below. To add one: add a recipe, run `python3 tool/make_sounds.py`, add a `FunSound` value named like the file and play it with `sounds.play(FunSound.name)`. Browsers allow sound only after the first tap on the page, and `tool/shot.sh` mutes Chrome.

To add a celebration: add a member with a default body to `Celebrations` (it stays additive), implement it in `FunEngine` by adding effects to `FunLayer.of(context)` (`BurstEffect`, `RingEffect`, `WashEffect`, `LabelEffect`, `CardEffect`, or a new `FunEffect`), and give it a button and a `?demo=` name in the playground.

Playground: buttons for each celebration, colours, sound, haptics and calm, without touching the screens.

```sh
flutter run -t lib/fun/playground_main.dart -d web-server --web-hostname 127.0.0.1 --web-port 4351
flutter build web --release --no-web-resources-cdn \
  -t lib/fun/playground_main.dart -o build/playground   # then serve build/playground on 4351
SETTLE_MS=1700 tool/shot.sh "http://127.0.0.1:4351/?demo=jackpot&slow=8" "$SCRATCH/jackpot.png"
```

`?demo=check|combo|jackpot|cleared|undo|emoji|calm` plays one 500 ms after the first frame; `?slow=8` plays everything 8 times slower, so a shot catches a burst mid-flight reliably (`?demo=check&slow=8` with `SETTLE_MS=1700` is about 150 ms in); `?color=iris|sky|mint|tangerine|rose|sunflower` sets the list colour.

In tests, swap the sound and haptic players: `ProviderScope(overrides: [funSoundsProvider.overrideWithValue(SilentFunSounds())], ...)`, or replace the whole engine with `celebrationsProvider.overrideWithValue(fake)`. The real engine is safe in widget tests too (it is silent under `flutter test`); `pumpAndSettle` waits for its effects to finish.
