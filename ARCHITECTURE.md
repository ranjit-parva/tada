# Tada architecture

Tada is a simple, fun to-do app: lists, due dates and quick add like Google Tasks, with a celebration every time you finish something.

One Flutter codebase runs in Chrome on Ranjit's Mac now (at phone size, 412x915) and builds an Android APK later.

## Stack

- Flutter 3.50.1 (Dart 3.14) from Homebrew, at `/opt/homebrew/share/flutter`; analytics are off.
- Material comes from the `material_ui` package: `import 'package:material_ui/material_ui.dart';`. `package:flutter/material.dart` is deprecated in this Flutter and the analyzer flags it. Cupertino likewise: `package:cupertino_ui/cupertino_ui.dart`. `package:flutter/widgets.dart` is fine.
- State: `flutter_riverpod` 3 with plain providers, no code generation.
- Storage: `sembast`, in IndexedDB in a browser (`sembast_web`) and in one file on Android (`sembast` io, folder from `path_provider`). Why, and the API on top: Data API below.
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

## Data API

T3 `core` owns `lib/data/` (plain Dart: models, storage, repository, quick-add parser, stats) and `lib/state/providers.dart` (Riverpod over it). Screens import two files and never touch storage:

```dart
import 'package:tada/data/data.dart';        // types: Task, TaskList, LocalDate, Stats, ...
import 'package:tada/state/providers.dart';  // providers
```

### Storage

`sembast` keeps every record as the model's JSON, keyed by its id, in four stores: `lists`, `tasks`, `log` (completions) and `meta` (schema version, first-run stamp). Why sembast: it's pure Dart with no code generation and no native setup; the same API runs on IndexedDB in Chrome (`sembast_web`) and on a single compacting file on Android; a change to several records (a completion writes the task, its next occurrence and a log entry) is one transaction; and it has an in-memory factory for tests. `hive_ce` was the alternative: no transactions across boxes, and `hive_ce_flutter` now pulls in native build hooks (`native_toolchain_c`). `path_provider` (no web badge) is only imported on Android, through the conditional import in `lib/data/device_store.dart`; the web build never sees it.

- `main.dart` awaits `openDeviceRepository()` before the first frame, then overrides `repositoryProvider` with it. If device storage can't open, the app still starts on memory and `repository.savesToDevice` is false (worth a warning on screen).
- The repository keeps everything in memory: reads are instant, changes return their result at once and are saved in the background, in order. `await repository.whenSaved()` waits for the disk.
- Browser storage belongs to one origin, so Ranjit's data lives at `127.0.0.1:4321` only; each worker's port has its own (empty) data.
- One window at a time: the data is loaded once at start, so a second tab on the same origin doesn't see the first one's changes until it reloads (its own changes are still saved).
- `schemaVersion` (in `models.dart`) is stamped in every record (`v`) and in `meta`. To change a stored shape, bump it and read the old shape in `fromJson` or `TadaRepository._prepare`.
- Real-browser check: `test/data/reload_check/run.sh` builds a small page that opens storage exactly like `main.dart`, then loads it in headless Chrome three times in one throwaway profile (a load, a reload, a browser restart); each load must find exactly what the previous one saved. About a minute; uses port 4331.

### Providers (`lib/state/providers.dart`)

| Provider | Gives | Notes |
| --- | --- | --- |
| `repositoryProvider` | `TadaRepository` | call its methods to change things; default: in memory, seeded |
| `listsProvider` | `List<ListSummary>` | every list with `openCount` and `doneCount`, in order; never empty |
| `listProvider(listId)` | `TaskList?` | null once deleted |
| `listTasksProvider(listId)` | `ListTasks` | `open` in the user's order (new on top), `completed` newest first |
| `taskProvider(taskId)` | `Task?` | for a details sheet; null once deleted |
| `todayProvider` | `TodayView` | `overdue` then `dueToday`, from every list; `all`, `count` |
| `statsProvider` | `Stats` | `doneToday`, `streakDays`, `bestStreak`, `totalDone` |
| `quickAddParserProvider` | `QuickAddParser` | `.parse(text)`; knows today and the lists for `#name` |
| `todayDateProvider` | `LocalDate` | today; moves on at midnight, so Today and stats roll over |
| `clockProvider` | `Clock` | override with `FakeClock` in tests |
| `tadaDataProvider` | `TadaData` | everything at once; prefer the slices above |

Watch providers in `build` (`ref.watch(listsProvider)`); call the repository in callbacks (`ref.read(repositoryProvider).addTask(...)`). After a change, `ref.read` of any provider already returns the new value.

### Repository (`TadaRepository`)

Every change returns at once. Ids that don't exist throw `ArgumentError`, except where noted.

| Method | Does |
| --- | --- |
| `createList(name, {emoji, color})` | adds a list at the end; without a colour, the first unused one |
| `updateList(id, {name, emoji, color})` | renames, or changes the emoji ('' for none) or colour |
| `reorderLists(ids)` | puts lists in this order (unnamed ones keep theirs, after) |
| `deleteList(id)` → `Removed` | deletes a list with its tasks; `StateError` on the last list (`canDeleteList`) |
| `addTask(listId:, title:, {notes, dueDate, dueTime, repeat})` | adds a task at the top of the list |
| `addQuickAdd(parsed, listId:)` | adds what the parser understood, into its `#list` or `listId` |
| `updateTask(task)` | saves an edit made with `task.copyWith(...)`; a new `listId` moves it to that list's top |
| `moveTask(taskId, toListId)` | moves a task to the top of another list |
| `reorderTasks(listId, openTaskIds)` | sets the order of a list's open tasks, for example after a drag |
| `deleteTask(id)` → `Removed` | deletes a task (its completions stay in the stats); unknown id: empty |
| `clearCompleted(listId)` → `Removed` | deletes the list's finished tasks |
| `restore(removed)` | undoes any of the three deletes exactly |
| `complete(taskId)` → `CompletionResult?` | ticks off; logs it; adds the next occurrence of a repeat; null if already done |
| `uncomplete(taskId)` → `Task?` | undoes `complete` exactly, removing the next occurrence it added; null if open |
| `data`, `changes`, `savesToDevice`, `whenSaved()` | the current `TadaData`, a stream of them, storage state |

`CompletionResult` has `task` (now done), `list`, `next` (the next occurrence, or null), `listCleared` (no open tasks left in the list; a next occurrence counts as open), `doneToday` and `streakDays` (both after this completion) and the full `stats`.

### Model rules

- `Task`: `id`, `listId`, `title`, `notes`, `dueDate` (`LocalDate`: a calendar day, no time zone), `dueTime` (minutes after midnight, 1050 is 17:30, only with a date; `formatMinutes` or Flutter's `TimeOfDay` to show it), `repeat` (`Repeat.none/daily/weekly/monthly/yearly`), `done`, `doneAt`, `order`, `createdAt`, `updatedAt`. `copyWith` clears nullable fields with flags: `copyWith(clearDueDate: true)`.
- `TaskList`: `id`, `name`, `emoji`, `color` (`ListColor`: violet, blue, teal, green, yellow, orange, red, pink; T4 maps each to real colours; stored by name), `order`, `createdAt`.
- There is always at least one list. New tasks go on top. Ids are time plus random, base 36, and sort by creation.
- Repeats: completing makes a new open task with the next due date (due plus one interval, rolled forward until after today; no due date counts from today). Monthly keeps the day, clamped to short months and back to the 31st after; yearly keeps 29 February for leap years.
- Stats come from the completion log: completing adds an entry, uncompleting removes it, deleting a task keeps it. `streakDays` counts days in a row ending today, or yesterday while nothing is done yet today.
- First run adds "✨ My Tasks" (three tasks that teach the app, the first due today) and "🛒 Groceries" (two items), once.

### Quick add

`ref.read(quickAddParserProvider).parse(text)` returns a `QuickAdd`: `title` (with the understood words removed), `dueDate`, `dueTime`, `repeat`, `list`, and `matches` (kind plus start and end offsets in `text`) to highlight what was understood as you type. It understands today, tonight, tomorrow (tmrw, tmr), weekdays and their short forms, this/next fri, next week, this weekend, in 3 days / 2 weeks / 1 month, on the 5th, dec 5, 5 dec, 12/5 (month/day), 5pm, 5:30 pm, 17:30, at 5, noon, tomorrow morning, this evening, daily, every day, weekly, every monday, monthly, yearly, and `#list` (case-insensitive; a unique start of the name works too). It's conservative so titles like "Read Friday Night Lights" survive: dates and times are read only from the end of the text (plus today/tonight/tomorrow at the very start), each kind once, and words like "evening" need a date before them. The full rules are on `QuickAddParser` in `lib/data/quick_add.dart`; `test/data/quick_add_test.dart` has over 90 examples.

### Example: ticking a task off

```dart
void tick(BuildContext context, WidgetRef ref, Task task, Offset origin, Color color) {
  final result = ref.read(repositoryProvider).complete(task.id);
  if (result == null) return; // already done, or gone
  final celebrations = ref.read(celebrationsProvider);
  celebrations.taskCompleted(context,
      origin: origin, color: color, // color: the theme's colour for result.list.color
      doneToday: result.doneToday, streakDays: result.streakDays);
  if (result.listCleared) {
    celebrations.listCleared(context, listName: result.list.name, color: color);
  }
}

void untick(BuildContext context, WidgetRef ref, Task task, Offset origin) {
  if (ref.read(repositoryProvider).uncomplete(task.id) != null) {
    ref.read(celebrationsProvider).taskUncompleted(context, origin: origin);
  }
}
```

Undo a delete: keep the `Removed` that `deleteTask` returns and call `repository.restore(removed)` from the snack bar's Undo.

### Testing with data

Without overrides, `repositoryProvider` is an in-memory repository with the starter lists, so `ProviderScope(child: TadaApp())` works in widget tests. Pin the date with a fake clock, or bring your own repository:

```dart
final clock = FakeClock(DateTime(2026, 11, 26, 10, 30));
ProviderScope(
  overrides: [
    clockProvider.overrideWithValue(clock),
    // or your own data:
    // repositoryProvider.overrideWithValue(TadaRepository.inMemory(clock: clock, seed: false)),
  ],
  child: const TadaApp(),
);
```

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

## Screens and looks

T4 `screens` owns `lib/ui/` and `lib/theme/`. The app is one screen, `HomeScreen` (`lib/ui/home_screen.dart`), top to bottom: `HomeHeader` (the list's bubble in the daily ring, title, streak, ⋮ menu; `header.dart`), `ListSwitcher` (emoji bubbles, Today first, no names: the header says it), `TaskListView` (task cards, an empty state, "Completed (n)"), `QuickAddBar`; the snackbar floats above the bar. Sheets: task details (`task_details_sheet.dart`), the list editor and the Lists sheet (`list_editor_sheet.dart`).

The app wears look B, Pop (`popLook` in `lib/theme/looks.dart`; `lookProvider` returns it). Every visual choice comes from the look (`TadaLook`, `lib/theme/tada_look.dart`), so a look is mostly tokens:

| Token class | Holds |
| --- | --- |
| `TadaColors` | light and dark: page, surface, ink 1-3, danger, accent; page, chip, shadow tints |
| `ListPaint` | one per `ListColor` (B's candy: base, deep, light), plus `todayPaint` (Lemon) |
| `TadaType` | Fredoka (display) and Nunito (body), variable weights; roles listTitle to snack |
| `TadaShape` | cards, check, chips, bubbles, ring, quick-add bar, sheet and snackbar radii |
| `TadaMotion` | hold 1000 ms (calm 600), then away (0.92, 24 px down, 260 ms) and close (300 ms) |

Variants a look picks: `SwitcherStyle` (tabs, bubbles, cartridges), `ChipStyle` (soft, emoji, caps), `HeaderStyle` (title, bubble, hud), `RowStyle` (flat, card), `QuickAddStyle`, `TodayListMarker`, and flags (`compactDone`, `checkIdleUsesList`, `filledSnackAction`, `snackNamesTask`, `strikeTint`, `hueSweepAtCombo`, the ring's). `neutralLook` stays as a plain reference; the cartridge switcher and the HUD header (look C) aren't drawn and fall back to tabs and the title.

- `buildTadaTheme` turns the look into the Material theme, so stock sheets, menus and pickers follow it; widgets read tokens with `context.tada` (`tada.colors`, `tada.text`, `tada.shape`, `tada.paint(list.color)`, `tada.page(paint)`, `tada.chipFill(paint)`, `tada.cardShadows(paint)`).
- Fonts: `assets/fonts/fredoka/` and `assets/fonts/nunito/`, variable TTFs from github.com/google/fonts with their OFL.txt. A variable font shows a weight only through its axis, so `TadaType` sets `fontVariations: [FontVariation('wght', w)]` from each role's `fontWeight`.
- T5's widgets: `TadaCheck`, `StrikeText` (with the list's 70% marker line), `DailyRing` (around the header bubble, with `child`), `StreakBadge`, and `JellyCard` around every task card. In Pop the fun line is T5's sticker, so after a tick the snackbar says "Done: <task>" with Undo; at a ×5 combo the page's hue sweeps once (`FunEngine.lastMoment.step`).
- `TaskActions` (`lib/ui/actions.dart`) does what the screens do to tasks and lists, with the celebration calls and the Undo snackbars. A ticked card is held by `heldTasksProvider` (`lib/ui/ui_state.dart`), merged back into its place by `viewTasksProvider`, and leaves for Completed after the hold.
- Theme mode (system, light, dark) is `themeModeProvider`, saved in `shared_preferences` under `ui.themeMode`.
- Screenshots of every state: `test/ui/shots/run.sh "$SCRATCH/shots"` builds `test/ui/shots/main.dart` (the real app on sample data, one state per `?shot=`: home, today, empty, quickadd, details, datepicker, editor, lists, completed, menu, finish), serves it on 4341 and shoots each light and dark, plus a wide window (about 2 minutes). `test/ui/flows_test.dart` covers the flows with taps.
