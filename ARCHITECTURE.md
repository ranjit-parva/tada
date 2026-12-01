# Tada architecture

Tada is a simple, fun to-do app: lists, due dates and quick add like Google Tasks, with a celebration every time you finish something.

One Flutter codebase runs in Chrome on Ranjit's Mac (at phone size, 412x915) and builds an Android APK (Android, below), published on github.com/ranjit-parva/tada's Releases, from which the app updates itself (Releases and updates, below). Signed in with Google, the phone and the Mac show the same lists (Sync, below); signed out, each keeps its own.

## Stack

- Flutter 3.50.1 (Dart 3.14) from Homebrew, at `/opt/homebrew/share/flutter`; analytics are off.
- Material comes from the `material_ui` package: `import 'package:material_ui/material_ui.dart';`. `package:flutter/material.dart` is deprecated in this Flutter and the analyzer flags it. Cupertino likewise: `package:cupertino_ui/cupertino_ui.dart`. `package:flutter/widgets.dart` is fine.
- State: `flutter_riverpod` 3 with plain providers, no code generation.
- Storage: `sembast`, in IndexedDB in a browser (`sembast_web`) and in one file on Android (`sembast` io, folder from `path_provider`). Why, and the API on top: Data API below.
- Sync (T13): `firebase_core`, `firebase_auth`, `cloud_firestore` (FlutterFire), and `google_sign_in_android` with its platform interface for Android's account sheet; not the app-facing `google_sign_in`, whose web half loads Google's sign-in script at every start (Sync, below).
- Every package must support web and Android (check the platform badges on pub.dev).
- Android builds use the JDK and Android SDK T7 installed on this Mac (Android, below); macOS builds would need Xcode, which isn't installed. Check every change on the web, and Android-only ones (plugins, `android/`, reminders) in the emulator too.

## Folders and owners

| Path | Owner | What |
| --- | --- | --- |
| `lib/main.dart` | T1, then T3 | `runApp(ProviderScope(...))`; T3 may add storage setup |
| `lib/app.dart` | T1, then T4 | `MaterialApp`, themes, home; T4 swaps in its theme and screens |
| `lib/data/` | T3 `core` | models, storage, repository, quick-add parser, stats |
| `lib/state/` | T3 `core` | Riverpod providers over `lib/data/` |
| `lib/ui/`, `lib/theme/` | T4 `screens` | screens, widgets, colours, type, themes |
| `lib/fun/` | T5 `fun` | the celebration engine; `celebrations.dart` is shared (below) |
| `lib/reminders/` | T7 `android` | due-date reminders: notifications on Android, nothing on the web |
| `lib/update/` | T11 `updates` | in-app updates from GitHub releases on Android, nothing on the web |
| `lib/sync/`, `firebase.json`, `.firebaserc`, `firestore.rules` | T13 `sync` | sync with Google through Cloud Firestore; `lib/main_firebase.dart`, the entry point with the real project |
| `android/` | T7 `android` | Gradle, manifest, launcher icon, splash |
| `assets/fonts/` | T4 `screens` | font files, declared under `flutter: fonts:` |
| `assets/sounds/` | T5 `fun` | sounds, declared under `flutter: assets:` |
| `tool/` | T1, T6, T7, T11, T12 | dev, Mac, APK, release, new-Mac setup and screenshot scripts; the app icon (`tool/icon/`) |
| `web/` | T1, then T6 | `index.html`, `flutter_bootstrap.js`, `manifest.json`, icons, `fonts/noto/` |
| `test/data/`, `test/ui/`, `test/fun/`, `test/reminders/`, `test/update/`, `test/sync/` | T3, T4, T5, T7, T11, T13 | tests for what each owns |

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
| `weekProvider` | `WeekView` | overdue, then today and the next 6 days, by day; `days`, `all` |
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

Dev server with hot reload (debug build). Open the URL it prints, http://127.0.0.1:4320, in Chrome:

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

Emoji and symbols: CanvasKit draws only the fonts it has, so for characters Fredoka and Nunito lack (every emoji, ✓ ★ →) the web engine loads Flutter's Noto fallback fonts, normally from fonts.gstatic.com. `web/flutter_bootstrap.js` sets `fontFallbackBaseUrl` to `fonts/noto/` instead, which `python3 tool/mirror_noto.py` fills with the same files from the engine's own table (Noto Color Emoji, Noto Sans Symbols and Symbols 2, Noto Sans Math; 2.8 MB, OFL): emoji draw offline. Run it again after a Flutter upgrade (`--check` says whether it's needed). Other scripts (Chinese, say) aren't mirrored: `tool/serve.py` redirects those to Google's CDN, so they work online only. The console's one "Could not find a set of Noto fonts" warning is U+FE0F, the invisible emoji variation selector in ☀️ ❤️ ✈️ 🗓️, which no Noto font has and nothing draws. Android uses the phone's own emoji font.

### Tada on the Mac

`tool/mac.sh` installs Tada for Ranjit, or updates it (run it again after pulling); nothing goes outside his user:

| Path | What |
| --- | --- |
| `~/Library/Application Support/Tada/web` | a copy of the release build, swapped in whole; `build.txt` names its commit |
| `~/Library/Application Support/Tada/serve.py` | `tool/serve.py`: stdlib server, `Cache-Control: no-cache`, 127.0.0.1 only |
| `~/Library/LaunchAgents/local.tada.plist` | runs it with `/usr/bin/python3` on port 4321: at login, restarted if it stops |
| `~/Library/Logs/tada.log` | the server's startup lines and failed requests |
| `~/Applications/Tada.app` | double-click: Tada in its own 412x915 Chrome app window, Pop's icon |

```sh
tool/mac.sh                                  # build, copy, (re)start the agent, (re)make the app
NO_BUILD=1 tool/mac.sh                       # install build/web as it is
tool/mac.sh uninstall                        # remove all of it (the tasks stay in Chrome)
launchctl print gui/$(id -u)/local.tada      # is it running? (state, pid, runs)
curl -s http://127.0.0.1:4321/build.txt      # which build it serves
```

- The copy, not `build/web`, is served, so building in the repo never changes the running app, and it survives reboots.
- `Tada.app/Contents/MacOS/Tada` is a shell script: if 4321 doesn't answer it kickstarts the agent, then runs `open -na "Google Chrome" --args --app=http://127.0.0.1:4321/ --window-size=412,915`. The window is Chrome's, in the profile Chrome last used (the only one on this Mac), so it shares the data of the plain link. `LSUIElement` keeps a Tada icon from flashing in the Dock.
- The icon: `tool/icon/tada.svg`, drawn to PNGs by `node tool/icon/render.mjs` (headless Chrome): the favicon, the manifest's icons (plain and maskable) and `tool/icon/tada-mac-1024.png`, which `mac.sh` turns into `Tada.icns` with `sips` and `iconutil`.
- `mac.sh` refuses to start if something other than its agent holds port 4321 (an old server, `PORT=4321 tool/dev.sh`): stop that first. `PORT`, `LABEL`, `SUPPORT` and `APP` try the installer elsewhere without touching the real install.

Ports: Tada keeps its data in browser storage, which belongs to one origin (host and port), so Ranjit's Tada always runs on `127.0.0.1:4321`, served by `local.tada`. `tool/dev.sh` defaults to 4320. Workers running side by side use their own port with `PORT=`: `core` 4331, `screens` 4341, `fun` 4351, `mac-launch` 4361. Screenshots use a throwaway Chrome profile, so they never touch Ranjit's data.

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

## Android

T7 `android` owns `android/`, `lib/reminders/`, `test/reminders/` and `tool/apk.sh`. The app is `dev.ranjit.tada`, called Tada, for Android 7 and later (minSdk 24, targetSdk 36), one universal APK of about 56 MB (arm64, arm and x86_64). Its only use of the internet is the updater's (Releases and updates, below): once a day it asks GitHub for the latest release, and it downloads the APK when you tap Update. Tasks never leave the phone, unless you sign in to sync them through Firestore (Sync, below).

```sh
tool/apk.sh              # flutter build apk --release, then copy it to Application Support
NO_BUILD=1 tool/apk.sh   # copy build/app/outputs/flutter-apk/app-release.apk as it is
```

The copy is `~/Library/Application Support/Tada/apk/tada-<version>-<commit>.apk` (`-dirty` when tracked files had changes). Before building, `apk.sh` refuses if the signing key is gone while earlier APKs exist, and if macOS hasn't approved Flutter's Android compilers yet (below).

### Toolchain on this Mac

| What | Where |
| --- | --- |
| JDK 17 (Temurin 17.0.21.1, 310 MB) | `~/Library/Java/JavaVirtualMachines/temurin-17.jdk/Contents/Home` |
| Android SDK (9.2 GB) | `~/Library/Android/sdk`: platform-tools, platforms 34, 35, 36 and 37.0 (Gradle fetched 34 itself for the Firebase plugins, 30 November), build-tools 36.0.0, NDK 28.2.13676358, CMake 3.22.1, emulator, system image android-36 google_apis arm64-v8a |
| SDK manager | `~/Library/Android/sdk/cmdline-tools/latest`; Homebrew's cask `android-commandlinetools` only bootstrapped it |
| Gradle and Maven caches (3.7 GB) | `~/.gradle`: Gradle 9.5, AGP 9.3.1, Kotlin 2.4.20, as Flutter's template pins them |
| The emulator (2.1 GB) | AVD `tada_api36` (Pixel 7, API 36) in `~/.android/avd` |
| The signing key | `~/.android/debug.keystore` |

- Flutter knows both: `flutter config --android-sdk ~/Library/Android/sdk --jdk-dir <the JDK home above>`, so `flutter doctor` shows the Android toolchain ready (its Xcode warning is fine). Analytics stay off.
- The JDK is Adoptium's tarball, checksum-checked and unpacked in the user's Java folder, not Homebrew's `openjdk@17`: that formula would have upgraded five shared libraries (brotli, libunistring, pcre2, xz, lz4) that other tools use. No sudo anywhere; the SDK licenses were accepted with `sdkmanager --licenses`.
- `sdkmanager` in cmdline-tools 23 is a wrapper around Google's new Android CLI (`~/.android/bin/android-cli`), which sends usage metrics unless called with `--no-metrics`.
- Gatekeeper: Homebrew's Flutter download marks every binary as downloaded from the internet, and the first run of each one waits for macOS's "Are you sure you want to open it?". The binaries the web build runs had been approved before; the three Android `gen_snapshot`s (`bin/cache/artifacts/engine/android-*-release/darwin-x64/`) weren't, so the first APK build hung behind three of those dialogs. T7 marked those three approved the same way (quarantine flag `0381` to `03c1`). After a Flutter upgrade, `tool/apk.sh` says if it's needed again: run each one once in Terminal and click Open, or run `tool/setup-mac.sh`, which marks them the same way (New Mac, below).
- Gradle's daemon keeps up to 8 GB (`android/gradle.properties`, the template's) and stays up for three hours after a build: `android/gradlew --stop` frees it.

### Signing and updates

Release builds are signed with this Mac's Android debug key, Flutter's template default (`signingConfig = signingConfigs.getByName("debug")` in `android/app/build.gradle.kts`), so the repo holds no keystore and nothing asks for a password. Certificate SHA-256 `b5:7e:94:77:9b:be:bd:2a:3d:ce:da:98:f7:6f:48:54:ea:ba:a0:51:96:6d:28:32:91:a2:fd:5b:fe:c3:aa:2f` (`apksigner verify --print-certs <apk>`).

- Android installs an update only over an app signed with the same key: keep `~/.android/debug.keystore` and back it up. If it's lost, Tada has to be uninstalled from the phone (and its tasks with it) before a build with a new key goes on.
- Each update needs a higher build number: bump the `+N` in pubspec.yaml's `version:` (0.1.0+1 was the first APK, 0.1.1+2 the next; the name before `+` is what Android shows).
- To update: bump the version, `tool/apk.sh`, then install the new APK over the old one (`adb install -r <apk>` over USB, or open the file on the phone). Tasks, settings and scheduled reminders stay. From 0.1.2 on, `tool/release.sh` does all of it and phones update themselves (Releases and updates, below).

### What's Android-specific

- Icon: `tool/icon/tada.svg` as an adaptive icon, the bubble (`ic_launcher_foreground.png`, the art at 2/3 so it fills the 72 dp a launcher shows and stays inside the 66 dp safe circle) over Lemon (`ic_launcher_background.png`), stacked by `mipmap-anydpi-v26/ic_launcher.xml`, at all five densities, plus the squircle `ic_launcher.png` for Android 7. `node tool/icon/render.mjs android` renders only those.
- Splash: Android 12 and later draw the launcher icon on Pop's page (`values-v31/styles.xml`; `splash_background` is `#F2EFFF`, the page under the first list, and `#1E1631` at night); older Androids show `drawable-v21/launch_background.xml`. The window background behind Flutter is the same colour, so the hand-over doesn't flash.
- Storage: sembast's single file in the app's private files folder (`path_provider`); `shared_preferences` for settings. Both survive force-stops, reboots and updates.
- Sounds: `audioplayers` in low-latency mode plays through Android's SoundPool on the sonification stream, without audio focus. Haptics: `HapticFeedback`, which Android plays as touch feedback (no vibrate permission needed for it).
- compileSdk is 37 because flutter_local_notifications 23 requires it, and core library desugaring is on for its `java.time` code. Release builds shrink resources: `res/raw/keep.xml` keeps the reminder icon, which only Dart names.

### Reminders

A task with a due date and a time gets a notification at that time: "⏰ Call mom", with its list's emoji and name ("🛒 Groceries") underneath; tapping it opens Tada. `lib/reminders/`:

| File | What |
| --- | --- |
| `reminder_plan.dart` | `planReminders(data, now:)`: one `Reminder` per open task with a date and a time still ahead, soonest first, at most 64; its id is the task id's FNV-1a hash |
| `reminder_sync.dart` | `ReminderSync`: compares each plan with what's scheduled and schedules, reschedules or cancels the difference |
| `reminder_backend.dart` | `ReminderBackend`, the seam to the phone, and `NoReminderBackend` (web, tests) |
| `reminder_backend_android.dart` | flutter_local_notifications, with `timezone` and `flutter_timezone` for the zone |
| `reminder_platform*.dart` | the conditional import that keeps the plugin's Dart code out of the web build |
| `reminders.dart` | `startReminders(repository)`, called from `main.dart` after `runApp` |

The seam is the repository's `changes` stream: `ReminderSync` follows it, so nothing in `lib/data/`, `lib/state/` or the screens knows about reminders. Calls to the phone run one at a time; a burst of changes syncs once, to the latest data.

| When | What happens |
| --- | --- |
| a task gets a time (quick add, details sheet) | scheduled; the first time ever, Android 13+ asks to allow notifications |
| its time, title, list, or the list's name or emoji changes | rescheduled under the same notification id |
| it's completed | cancelled, and taken out of the shade if it went off; a repeat's next occurrence is scheduled |
| it's unticked (or Undo) | scheduled again, and the next occurrence's reminder cancelled |
| it's deleted, or its list is | cancelled; Undo schedules it again |
| Tada starts | everything due is scheduled again (a force-stop drops alarms but not the plugin's list of them), leftovers cancelled; shown reminders of finished tasks cleared |
| Tada comes back to the front | a new time zone, or exact alarms allowed or taken away, schedules everything again |
| the phone reboots, or Tada is updated | the plugin's receiver schedules them again, without opening Tada |

- The permission is asked once (`reminders.askedPermission` in `shared_preferences`), at the first time set, never at launch (the starter tasks have no times). Declined, reminders are still scheduled and show once notifications are allowed in Settings.
- On the minute: the manifest declares `USE_EXACT_ALARM`, which Android 13+ grants at install with nothing for the user to switch on (Google Play keeps it for alarm and calendar apps; Tada is sideloaded and never goes through Play), and `SCHEDULE_EXACT_ALARM` up to Android 12L, where it's allowed by default. Without them, Android 14+ would give Tada only inexact alarms, which may come up to 75% of the lead time late, at most an hour (in the emulator, 1:40 late for a reminder set two minutes ahead). If exact alarms are ever refused, Tada still falls back to inexact ones. In the emulator, 0.1.1 rang on the minute without touching Settings.
- Channel "Reminders" (high importance: sound and a heads-up), category reminder, Grape accent, status-bar icon `res/drawable/ic_stat_tada.xml` (Tada's check).
- The web gets `NoReminderBackend`: nothing is scheduled (a tab can't wake up at a due time).
- Tests: `test/reminders/` (`reminder_plan_test.dart`, `reminder_sync_test.dart`, with a fake phone).

### Checking it in the emulator

Headless and silent, so nothing opens on Ranjit's screen or plays out loud; `adb` and the emulator listen on 127.0.0.1 only.

```sh
export ANDROID_HOME=~/Library/Android/sdk; adb=$ANDROID_HOME/platform-tools/adb
$ANDROID_HOME/emulator/emulator -avd tada_api36 -no-window -no-audio -no-boot-anim \
  -gpu swiftshader_indirect -no-snapshot -no-metrics &          # boots in about a minute
$adb wait-for-device; $adb install -r build/app/outputs/flutter-apk/app-release.apk
$adb shell am start -n dev.ranjit.tada/.MainActivity
$adb exec-out screencap -p > "$SCRATCH/tada.png"                 # look at it
$adb shell input tap 106 632                                     # first task's check, 1080x2400
$adb shell dumpsys alarm | grep -A2 'dev.ranjit.tada}'           # scheduled reminders
$adb shell dumpsys notification --noredact | grep -A30 'pkg=dev.ranjit.tada'
$adb shell dumpsys package dev.ranjit.tada | grep EXACT_ALARM  # USE_EXACT_ALARM: granted=true
$adb logcat -d -b crash                                          # crashes
$adb emu kill                                                    # stop it
```

T7's checks (27 November): the starter lists on first launch; a tick's burst, sound (SoundPool) and haptics (touch feedback); quick add; data after a force-stop; the permission dialog at the first time set; reminders inexact and exact, in the shade, opening Tada; cancelled on completion and back on Undo; back after a force-stop, a reboot and an update; dark mode; no crash. Screenshots stayed outside the repo.

## Releases and updates

T11 `updates` owns `lib/update/`, `test/update/` and `tool/release.sh`. Tada for Android updates itself from the releases of github.com/ranjit-parva/tada, the same public repo that holds the code: a phone checks the latest release once a day, shows a card when it's newer, and one tap installs it. The web app has no updater: the Mac app updates with `tool/mac.sh`, which `release.sh` runs.

```text
Mac: tool/release.sh "what's new"                   Phone: Tada 0.1.2 (lib/update/)
 1 checks: main clean and pushed, gh, tag free          launch (once a day), or ⋮ Check for updates
 2 bump 0.1.2+3 -> 0.1.3+4 in the release worktree      GET api.github.com/repos/ranjit-parva/
 3 tool/apk.sh; check version and signing key               tada/releases/latest
 4 merge into main, tag v0.1.3, push main + tag         newer? card "✨ Tada 0.1.3 is here"
 5 gh release create v0.1.3 tada-0.1.3-build4.apk       Update: APK to cache/updates/, ring fills
 6 check latest = v0.1.3, APK downloads intact          first time: "Allow from this source"
 7 tool/mac.sh                                          the installer replaces Tada, tasks stay
```

```sh
tool/release.sh "What's new, in a sentence or two"   # publish the next version
DRY_RUN=1 tool/release.sh "..."                     # bump and build only, in the release worktree
```

- A release is tag `v0.1.3`, title "Tada 0.1.3", the notes as given, and one asset, `tada-0.1.3-build4.apk`: the build number in the name lets the updater compare builds, and Android installs only a higher one. A copy stays in `~/Library/Application Support/Tada/apk/release/`.
- `~/ws/tada` stays clean: the bump is committed in `~/ws/tada-worktrees/release` (branch `release`, reset to main on every run), built there, then fast-forwarded into main. The script stops before merging if anything is off (main not clean or behind `origin/main`, the tag taken, the APK's version or key wrong), so nothing is half-published. If it fails after the push, it prints the `gh release create` command that finishes the job: run that, not the script (which would bump again).
- Phones see a release at their next daily check, or at once from ⋮ > Check for updates.

### The updater

| File | What |
| --- | --- |
| `app_version.dart` | `AppVersion` "0.1.2+3": compares names, then builds |
| `release.dart` | `latestReleaseUrl`; `Release.fromGitHub`: tag, APK, its build, notes |
| `update_check.dart` | `UpdateChecker`: once a day (`update.lastCheck`); failures don't count |
| `update_platform*.dart` | the seam: Android's (HTTP, download, `UpdateInstaller.kt`), else none |
| `update_card.dart` | Pop's card; steps offer, downloading, allow, installing, ready, failed |
| `updates.dart` | providers; `UpdateWatcher` (launch check); `checkForUpdatesNow` (menu) |

| When | What happens |
| --- | --- |
| Tada starts | 3 s after home appears, if the last good check is a day old: asks the API |
| a newer release | the card once nothing is open on top: its notes, Update, Later |
| no news, offline, rate limit | nothing shows; a failure doesn't count: the next launch retries |
| ⋮ > Check for updates | shows v0.1.2; checks now: the card, "You're up to date…" or a retry note |
| Update | downloads to the cache's `updates/` (size checked); the ring shows MB and % |
| first update from Tada | "Let Tada install updates": Allow opens Android's switch; then on |
| Android's installer | "Do you want to update this app?" Update: tasks, settings, reminders stay |
| installer cancelled | "Ready when you are" and Install; Later closes it till the next check |
| download failed | "Couldn't download the update. Tada will try again next time." |

- The Android side is a small channel, `dev.ranjit.tada/update`, in `android/app/src/main/kotlin/dev/ranjit/tada/UpdateInstaller.kt`: the installed version (package manager), `canRequestPackageInstalls`, the "Install unknown apps" page for Tada, and an `ACTION_VIEW` of the APK through the FileProvider `dev.ranjit.tada.updates` (`res/xml/update_paths.xml`, the cache folder's `updates/` only). No plugin: the Flutter embedding already brings `androidx.core`.
- Permissions: `INTERNET` (the updater only) and `REQUEST_INSTALL_PACKAGES`. Android still asks the user to confirm each install, and installs the APK only if it carries Tada's signature and a higher build number, so a tampered download can't replace the app.
- Old APKs in `updates/` are deleted at launch once the installed version has caught up.
- GitHub allows 60 unauthenticated API requests an hour per public address, shared by everything behind it: on an office network (or this Mac, on 30 November) it can run out. The check then fails quietly and the next launch tries again; the menu says "Couldn't check for updates. Try again later." `release.sh` asks through `gh` (signed in), so a release never depends on that quota.

### The signing key

Every release must be signed with `~/.android/debug.keystore`, certificate SHA-256 `b57e9477…c3aa2f` (in full under Android, Signing and updates): `release.sh` checks the APK with `apksigner` and refuses any other key. The keystore is not in the repo and must never be (the repo is public); back it up. If it's lost, no installed Tada can update: each phone must uninstall Tada (losing its tasks) and install a release signed with the new key, and `release.sh`'s `cert=` must change.

### Rolling back

Android never installs a lower build over a higher one, so a rollback is a newer release with the old code: revert the bad change on main (in a worktree, merged as usual), then `tool/release.sh "Back to how 0.1.2 worked"`, which publishes 0.1.4+5. Phones on the bad 0.1.3 get it at their next daily check, or at once from the menu. Leave the bad release up until the new one is out: deleting it makes 0.1.2 the latest, which phones on 0.1.3 can't install, so they'd be offered nothing. Afterwards its notes can say it was replaced.

### Checking it in the emulator

No test release needs publishing: build a low and a high version whose updater asks a mock, serve a fake `latest.json` and the high APK from a scratch folder, and let the emulator reach it through `adb reverse` (Dart allows plain HTTP only to localhost; the decks tutor holds 8765 on this Mac, so serve elsewhere and map 8765 to it).

```sh
url=http://localhost:8765/latest.json
flutter build apk --release --build-name=0.1.1 --build-number=2 --dart-define=TADA_UPDATE_URL=$url
cp build/app/outputs/flutter-apk/app-release.apk "$SCRATCH/low.apk"
flutter build apk --release --build-name=0.1.9 --build-number=9 --dart-define=TADA_UPDATE_URL=$url
cp build/app/outputs/flutter-apk/app-release.apk "$SCRATCH/mock/tada-0.1.9-build9.apk"
# $SCRATCH/mock/latest.json: GitHub's shape (tag_name, assets[].name, size, browser_download_url
# http://localhost:8765/tada-0.1.9-build9.apk, body)
python3 -m http.server 8781 --bind 127.0.0.1 --directory "$SCRATCH/mock" &
$adb reverse tcp:8765 tcp:8781; $adb install -r "$SCRATCH/low.apk"
$adb shell appops set dev.ranjit.tada REQUEST_INSTALL_PACKAGES default   # back to "not allowed"
```

T11's checks (30 November), over T7's emulator data: the card on launch; ⋮ showing v0.1.1; the ring mid-download; the allow step, Android's switch, and the installer opening on return; "App installed"; 0.1.9 with every task (and one added just before) intact, saying it's up to date. Then a 0.1.1 build of the same code against the real GitHub: a check while this network's API quota was used up said "Couldn't check"; once it reset, the card offered the published 0.1.2, the APK came down from the release, the installer cancelled once came back as "Ready when you are", Install replaced the app, and 0.1.2 says it's up to date with the tasks intact. Screenshots stayed outside the repo.

## New Mac

T12 `setup` owns `tool/setup-mac.sh`: one command that brings a fresh Apple-silicon Mac to the toolchain this Mac has (Stack; Android, Toolchain on this Mac) and installs the Mac app (Run, Tada on the Mac), or checks a Mac that has them. Every step looks first and prints "already done" when there's nothing to do, so it's safe to run again.

```sh
tool/setup-mac.sh                    # set up what's missing, check the rest, install the Mac app
tool/setup-mac.sh --dry-run          # only the plan: what's done, what it would do (no network)
tool/setup-mac.sh --accept-licenses  # accept Google's Android SDK licenses without asking
tool/setup-mac.sh --with-emulator    # also the emulator, its arm64 image and the AVD tada_api36
```

Moving to a new Mac, in order:

1. Install Homebrew (https://brew.sh; it brings Apple's Command Line Tools, so git and `/usr/bin/python3`) and do the "Next steps" it prints; install Google Chrome too. Without Homebrew the script says how to get it and stops.
2. Bring over `~/.ssh` (or make a key and add it to GitHub) and the `tada-move-to-new-mac` folder from the old Mac's Downloads, and copy its `debug.keystore` to `~/.android/` before building any APK (Releases and updates, The signing key), and its `firebase_options.dart` to `~/Library/Application Support/Tada/firebase/` (Sync, below; `setup-mac.sh` says the exact command).
3. `git clone git@github.com:ranjit-parva/tada.git ~/ws/tada`, then `git -C ~/ws/tada config user.email 1586527+ranjit-parva@users.noreply.github.com`: a clone doesn't carry the repo's git config (Working in this repo).
4. `~/ws/tada/tool/setup-mac.sh` in Terminal. It shows Google's SDK licenses and asks before installing the SDK, and ends with a list of what's left to do by hand (exit status 1 until nothing is).
5. `gh auth login` if it says so. The first `tool/apk.sh` then downloads Gradle and its dependencies (3.7 GB).

Tasks in the Mac app live in the old Mac's Chrome (its storage for http://127.0.0.1:4321, Ports above), and nothing here moves them; the phone's stay on the phone. Signed in to sync, they're in the account too: sign in on the new Mac and they're there (Sync, below).

| Step | What it does | "Already done" when |
| --- | --- | --- |
| Flutter | `brew install --cask flutter` with `HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_UPGRADE=1 HOMEBREW_NO_INSTALLED_DEPENDENTS_CHECK=1`; never `brew upgrade` | the cask is installed |
| Gatekeeper | sets the approved bit (0x40) in the quarantine flag of the 9 Flutter binaries Tada's tools run | none of them waits for approval |
| Analytics | `flutter --disable-analytics`, one setting for flutter and dart | `reporting=0` in `~/.dart-tool/dart-flutter-telemetry.config` |
| JDK 17 | Adoptium API's latest Temurin 17 for aarch64, its SHA-256 checked, unpacked as `temurin-17.jdk` | its `release` says 17 |
| SDK licenses | Google's `sdkmanager --licenses`: shows each and asks (`--accept-licenses` answers yes) | `licenses/android-sdk-license` is there |
| Android SDK | `sdkmanager --install` of whichever of the eight packages (Toolchain on this Mac) are missing | each has its `package.xml` |
| Emulator | with `--with-emulator`: `emulator`, the image, `avdmanager create avd -n tada_api36 -d pixel_7` | `~/.android/avd/tada_api36.ini` is there |
| flutter | `flutter config --android-sdk … --jdk-dir …`, `flutter pub get`, `flutter doctor`'s summary | config matches; `.dart_tool` newer than the pubspecs |
| Checks | the signing key, the Firebase settings sync needs, the repo's git email, `gh auth status`, `ssh -T git@github.com`, Chrome | they change nothing |
| Mac app | `tool/mac.sh` | the LaunchAgent and Tada.app are there, and 4321 serves `build.txt` |

- Google's command-line tools 22.0: `cmdline-tools;latest` (23, as on this Mac) made `sdkmanager` a wrapper around Google's new Android CLI, whose `--licenses` does nothing and which sends usage metrics. The script downloads 22.0, the last with the classic `sdkmanager`, into a temporary folder (its SHA-256 pinned in the script; Google's index has its SHA-1), accepts the licenses and installs the packages with it, `cmdline-tools;latest` included, then deletes it. The license files it writes are byte for byte this Mac's; Flutter 3.50.1's doctor reads them, since the new `sdkmanager --licenses` can't say.
- Gatekeeper: the 9 are `dart`, `dartvm` and `dartaotruntime`, the web build's `impellerc` and `font-subset`, `flutter test`'s `flutter_tester`, and the three `android-*-release` `gen_snapshot`s; the rest of Flutter stays as Homebrew left it. It's what clicking Open in each dialog does, and what T7 did by hand (Toolchain on this Mac). They're approved before the first `flutter` command, so no dialog ever shows; after a Flutter upgrade, run the script again for the new ones.
- Flutter comes at the cask's current version, which on a new Mac may be newer than 3.50.1 (Stack): the script says so when it is.
- The signing key: it never makes one. Gradle makes a new `~/.android/debug.keystore` at the first APK build if there's none, and nothing signed with that can update the phone's Tada, so copy the old one first. The script flags a key that differs from the move folder's copy (a build got there first): copy the old one over it.
- No sudo, nothing outside the user: Homebrew's cask, `~/Library/Java`, `~/Library/Android/sdk`, `~/.android`, Flutter's settings and what `tool/mac.sh` installs. It doesn't install Chrome, gh or an SSH key, or update Tada on the Mac (`tool/mac.sh` does, after a pull). `--dry-run` reads only local state: no downloads, no `flutter doctor`, no GitHub checks.

T12's checks (30 November): on this Mac every step said "already done" (plain, `--with-emulator` and `--dry-run` runs), and `flutter config`, the SDK's packages and licenses, the JDK, the AVD, the quarantine flags, the Homebrew list and the LaunchAgent (same pid, same build) were unchanged afterwards. The install paths ran in scratch folders, leaving this Mac's untouched: the Temurin download and unpack, Google's tools 22.0 with `--accept-licenses`, seven missing packages, the AVD, and `flutter config` plus a `flutter doctor` with its Android toolchain ready. Not run for real: `brew install --cask flutter`, the licenses' interactive prompt, and `tool/mac.sh` on a Mac without the app.

## Sync

T13 `sync` owns `lib/sync/`, `test/sync/`, `lib/main_firebase.dart`, `firebase.json`, `.firebaserc` and `firestore.rules`. Signed in with Google (⋮ › Sync with Google), the phone and the Mac show the same lists, tasks and streak: the data lives in Cloud Firestore under the account, and each device keeps Firestore's offline copy, so it works offline and catches up. Signed out, Tada works exactly as before sync, and doesn't even load Firebase.

```text
 Phone (Android)                     Cloud Firestore                       Mac (Chrome)
 TadaRepository                     users/{uid}/lists/{id}                TadaRepository
   │ change ─▶ SyncingStore ─send─▶ users/{uid}/tasks/{id} ◀─send─ SyncingStore ◀─ change │
   ▲ receive() ◀─ CloudWatch ◀──── users/{uid}/log/{id}  ────▶ CloudWatch ─▶ receive() ▲
                                    (rules: only that uid)
```

- One document per record, holding the model's JSON (as on the device) under T3's id; last write wins per document. Firestore keeps its own offline copy: on the phone in the app's files, in IndexedDB on the web (shared by Tada's windows: `WebPersistentMultipleTabManager`).
- The repository is the one `TadaRepository` for the app's life, so the screens, providers and reminders don't know about sync. Its store is a `SyncingStore` (`sync_store.dart`): this device's sembast store while signed out, and while signed in Firestore, which takes each change at once (shown at once, kept offline and after a restart, sent in order; `CloudStore.send` doesn't wait for the server). Tada's meta (schema, first run) stays on the device.
- `CloudWatch` (`cloud_store.dart`) listens to the three collections and passes what other devices change to `TadaRepository.receive()`: documents with this device's own writes still pending are left out, records already exactly so change nothing, and changes are gathered for 40 ms, so a list deleted with its tasks arrives in one piece. A task whose list isn't there (yet) isn't shown. Its metadata gives the status: Synced, Saving…, Offline.
- Streaks and done-today come from the synced completion log; Android's reminders follow `repository.changes`, so the other device's tasks are scheduled (once Tada on the phone has heard of them: Firestore delivers while Tada runs, and at its next start).

| When | What happens (`SyncController`, `sync_controller.dart`) |
| --- | --- |
| Tada starts, signed out | opens this device's store, as before sync; Firebase isn't loaded |
| Tada starts, signed in | opens on the account's data from Firestore's offline copy (offline too), then follows it |
| ... and the account can't be reached | Paused: this device's own copy shows, editable; Try again (or the next start) merges what changed into the account |
| first sign-in on a device | Google's popup (web) or account sheet (Android), then this device's data is merged into the account (below); the device's store keeps its data as a backup |
| a change on either device | on the other within a second or two (the emulator check: under 3 s) |
| one device offline | it says Offline, keeps every change, and both converge when it's back |
| sign out | copies the account's latest into this device's store, which carries on alone |

The merge (`planMerge`, `merge.dart`), at sign-in and after a pause:

- Lists: the same id is the same list; one with the same name and emoji as an account's list is that list, so both devices' "🛒 Groceries" become one. Others are added after the account's lists.
- Tasks: the same id is the same task, and the one changed last (`updatedAt`) wins. Both devices' other tasks are kept, in the matching list, except starter tasks: one the account has already isn't added again, and an untouched one isn't added to an account in use (the other device may have deleted it); a starter list left with nothing to add isn't added either.
- The completion log: both devices' entries are kept, so streaks count both.
- The baseline (`sync.baseline` in `shared_preferences`): the record ids last settled with the account, at sign-in or sign-out. One the account no longer has was deleted there and isn't brought back; one the device no longer has was deleted on the device since, and is deleted from the account. Empty at a first sign-in, so nothing is deleted then.

The screens (`sync_sheet.dart`, Pop): ⋮ › "Sync with Google" (On, Offline or Paused beside it) opens a sheet: signed out, a card saying what sync does ("The same lists on your phone and your Mac") with Not now and Sign in with Google; signed in, the account, a small status chip and Sign out (which asks once); paused, what went wrong and Try again. The home screen shows one hint, "Your lists on your phone and Mac", at the bottom while sync is available and off, until it's dismissed or used (`sync.hintDone`).

### The Firebase project and its settings

The real project's settings (`lib/firebase_options.dart`, which FlutterFire generates, plus the web OAuth client id Android's sign-in needs) stay out of this public repo, since GitHub flags Google API keys in public repos:

| What | Where, and who uses it |
| --- | --- |
| the real `firebase_options.dart` | `~/Library/Application Support/Tada/firebase/`, and a copy in `~/Downloads/tada-move-to-new-mac/`; `lib/firebase_options.dart` is gitignored; `tool/firebase_options.py` writes it (below) |
| `tool/apk.sh`, `tool/mac.sh` | copy it in and build `lib/main_firebase.dart`; without it they build `lib/main.dart`, with no sync, and say so |
| `tool/release.sh` | refuses without it, or while its `googleServerClientId` is null: a phone signed in to sync must never get a build that can't sync |
| `tool/setup-mac.sh` | checks it's there (or copies it from the move folder, with the command it prints) |
| `lib/main_firebase.dart` | the real entry point; `flutter analyze` skips it, since a fresh clone lacks its import |
| `lib/main.dart` | the committed stand-in, `lib/sync/firebase_demo.dart`: no sync, or with `--dart-define=TADA_FIREBASE_EMULATOR=127.0.0.1` the emulator's `demo-tada` |
| `firestore.rules` | only the signed-in user reads or writes `users/{their uid}/**`; nothing else is open |

### The project: tada-olf3w0

T13 made it on 30 November, in Ranjit's personal Google account, on Firebase's free Spark plan (no billing account), with gcloud and Firebase's REST APIs (gcloud access tokens; no `firebase login`):

| What | How it's set |
| --- | --- |
| Google Cloud project | `tada-olf3w0` (number 810598189639), Firebase added (`projects:addFirebase`) |
| Android app | `dev.ranjit.tada`, with the signing certificate's SHA-1 `ce64…eec7` and SHA-256 `b57e…aa2f` (Signing and updates) |
| web app | "Tada (Mac web app)" |
| Cloud Firestore | the `(default)` database, Native mode, `nam5` (United States, multi-region); `firestore.rules` released as `cloud.firestore`: a read without sign-in gets 403 |
| Browser key (auto created by Firebase) | Firebase's APIs only; referrers `http://127.0.0.1:4321/*`, `http://localhost:4321/*` and `https://tada-olf3w0.firebaseapp.com/*`: Google's sign-in popup runs on the project's auth domain with this key, and fails without it. Any other address gets "doesn't take sign-ins from this address" (a check from port 4373 did) |
| Android key (auto created by Firebase) | Firebase's APIs only; Android apps: `dev.ranjit.tada` with the SHA-1 |
| Firebase Authentication | not set up yet: the Google provider has to be switched on in the console, the one step with no API (it creates the project's web OAuth client) |

Before the first sign-in, in the Firebase console, signed in to that account:

1. https://console.firebase.google.com/project/tada-olf3w0/authentication, then Get started.
2. Sign-in method tab: Google, switch Enable on, pick the account's address as the project support email, Save.
3. Settings tab: Authorized domains, Add domain, `127.0.0.1`, Add (Tada on the Mac runs at http://127.0.0.1:4321; `localhost` is there already).

Then `python3 tool/firebase_options.py --account <that account> tada-olf3w0 --copy-to ~/Downloads/tada-move-to-new-mac` writes the options file again with `googleServerClientId` (the web client Firebase just made, which Android's sign-in needs), `tool/mac.sh` puts sync on the Mac, and `tool/release.sh` takes it to the phone.

### Emulator and tests

- Firebase CLI: Google's standalone macOS binary in `~/.local/bin/firebase`, version 14.27.0, the last that runs the emulators on Java 17 (15 needs Java 21; Tada's JDK is Temurin 17, Android above). Usage reporting is off (`"usage": false` in `~/.config/configstore/firebase-tools.json`); it unpacks itself into `~/.cache/firebase`. `flutterfire_cli` is installed with `dart pub global activate flutterfire_cli`.
- `test/sync/`: the merge (`merge_test.dart`), the Firestore store and watch on `fake_cloud_firestore` (`cloud_store_test.dart`), two devices syncing through one fake server with `firebase_auth_mocks` (`sync_controller_test.dart`: sign-in, live changes, restart, sign-out, re-sign-in, pause), and the sheet, menu and hint (`sync_ui_test.dart`).
- `test/sync/e2e/run.sh`: builds the web app against the emulator, starts the Emulator Suite (auth and Firestore, `demo-tada`, `firebase.json`'s ports 9099 and 8080, no UI) and runs `check.mjs`: two headless Chromes with separate profiles (a "Mac" and a "phone") sign in through the real sheet to one emulator account and check the merge, add, tick and edit on one shown on the other, offline and back, a signed-in reload, the rules and sign-out (26 checks, about two minutes; it stops everything it starts). The emulator account is made up (`emulatorGoogleAccount`): the Auth emulator takes an unsigned Google token.
- Driving Flutter web from a script: `check.mjs` turns on Flutter's semantics tree and taps labelled nodes; typing into a text field through it is unreliable in headless Chrome, so the edit it checks is a due date. Firebase's "Running in emulator mode" banner is hidden, as it covers the sheet's buttons. Not `firebase emulators:exec`: under it Firestore's web channel answered the browsers only after tens of seconds.

T13's checks (30 November, against the emulator): the 26 checks above passed; unit tests 360 green; screenshots stayed outside the repo.

## Working in this repo

- `~/ws/tada` is the checkout of `main` of github.com/ranjit-parva/tada, a public repo (`origin`, over SSH: `git@github.com:ranjit-parva/tada.git`). It stays on `main` and clean: never edit or commit in it directly. Each worker works in its own worktree: `git -C ~/ws/tada worktree add ~/ws/tada-worktrees/<feature> -b <feature> main`.
- Merge when done and checked: in the worktree, `git rebase main` (a conflict in pubspec.yaml: keep both sides' dependencies, then regenerate pubspec.lock with `flutter pub get` and re-run the checks), then `git -C ~/ws/tada merge --ff-only <feature>` (if main moved meanwhile, rebase again), then push it: `git -C ~/ws/tada push origin main`. Main is pushed after every merge; feature branches stay local, and only main and the release tags go to GitHub. Leave the worktree in place afterwards.
- The repo is public: never commit secrets, keystores, `key.properties`, tokens, `.env` files, build output or local scratch paths (`.gitignore` and `android/.gitignore` cover the usual ones). Commits carry the GitHub noreply address `1586527+ranjit-parva@users.noreply.github.com`, set as `user.email` in `~/ws/tada`'s git config, which every worktree shares (`tool/release.sh` refuses any other). Main's history was rewritten to that address before the first push (30 November), so the worker branches from before then no longer share history with main; they are finished, leave them be.
- Before merging: `flutter analyze` clean, `flutter test` green, `flutter build web` OK, and for anything visible a `tool/shot.sh` screenshot you have looked at.
- Small commits with plain messages; no AI or Claude co-author trailer.

## Fun engine

T5's engine in `lib/fun/` makes finishing a task feel good, in look B ("Pop"): the check bubble squishes and pops, an emoji fountain with candy blobs bursts from it, a sticker with a bubbly line pops up by the card, quick ticks build a combo with rising pops and level-up stickers, about 1 tick in 20 is a piñata jackpot, and a cleared list lets nine balloons go. Every effect draws on one overlay layer that ignores pointers, so the card can leave underneath and the next tap is never blocked. The prototype (`design/prototype.html`, look B) is the reference for every motion and sound.

What the screens use:

```dart
final celebrations = ref.read(celebrationsProvider);
final calm = ref.watch(funSettingsProvider).calm; // null: follow the platform
final paint = context.tada.paint(list.color);

JellyCard(
  done: task.done,
  tint: paint.base,
  calm: calm,
  child: card(
    check: TadaCheck(
      value: task.done,
      color: paint.base,
      calm: calm,
      semanticLabel: task.title,
      onPressDown: (origin) => celebrations.checkPressed(context, origin: origin),
      onChanged: (done, origin) {
        // update the task first, then:
        if (done) {
          celebrations.taskCompletedWithEmoji(context, origin: origin,
              color: paint.base, emoji: list.emoji,
              doneToday: stats.doneToday, streakDays: stats.streakDays);
          if (listIsNowEmpty) {
            celebrations.listCleared(context, listName: list.name, color: paint.base);
          }
        } else {
          celebrations.taskUncompleted(context, origin: origin);
        }
      },
    ),
    title: StrikeText(task.title, struck: task.done, style: titleStyle,
        lineColor: paint.base.withValues(alpha: 0.7), struckColor: c.ink3, calm: calm),
  ),
)
DailyRing(done: stats.doneToday, goal: goal, color: c.isDark ? paint.light : paint.deep,
    calm: calm, child: emojiBubble) // 64 px around the 52 px bubble
StreakBadge(days: stats.streakDays, lit: stats.doneToday > 0, background: c.surface,
    shadowColor: paint.base, calm: calm)
ref.listen(comboStepProvider, (_, step) { if (step == 5) sweepPageHue(); });
```

- `TadaCheck` is B's glossy bubble (28 px, 2.5 px ring in the list colour). It squashes the moment a finger lands, then fills, springs and pops its white check on a tick, and drains on an untick. It animates at once (the parent then updates `value`; a changed `value`, such as Undo, animates back), and `origin` is its centre, ready for the engine. `onPressDown` fires once the press is a tap, so a scroll that starts on a check stays silent.
- `taskCompletedWithEmoji` is `taskCompleted` plus the list's emoji, two of the fountain's eight. Its default body forwards to `taskCompleted`, so fakes that override only that keep working.
- `JellyCard` wobbles the card (1.04 x 0.97, 0.99 x 1.02, rest; 420 ms) and flashes the list tint at 35% (300 ms), 60 ms after the tick.
- `StreakBadge` is a white pill "🔥 6" with a gold border on days 7, 30 and 100; the day's first tick wiggles the flame and flips the number. `DailyRing` has a white track and spins once when it fills.
- `comboStepProvider` holds the latest tick's combo step: 1 alone, 2 to 8 in a combo, and an untick steps it back.
- The sticker carries the fun line, so the snackbar only says "Done: <title>" with Undo. `celebrations.lastMessage` still holds the line.
- Colours: the calls pass the list's base colour. The engine reads its deep and light shades and the candy complements from the look's palette in `lib/theme/` (`FunPaint`), and derives them only when the theme has none.
- Read `celebrationsProvider` once at startup (the home screen's `initState`): that preloads the sounds and warms up the web's emoji font.

| Moment | What | Sound, haptic |
| --- | --- | --- |
| finger down | bubble squashes 1.18 x 0.84 | squish, light |
| tick | fill, spring, check pops; fountain at 30 ms; sticker at 180 ms | pop, click, blip; medium |
| quick ticks | pops climb 0 2 4 5 7 9 11 12 semitones; +8 blobs a step | pop of the step |
| day's first tick | the streak lights | streak pop at 160 ms |
| jackpot | creature bounces up, wiggles, bursts at 1.45 s into emoji rain | toy piano, sparkle; heavy, light |
| list cleared | after 700 ms nine balloons rise and pop; "All done! 🎈" | toot, pentatonic pops; light x5 |
| untick | the check drains | undo, selection click |

Jackpots: 1 in 20 per eligible tick, never twice within 8 ticks, guaranteed by the 30th (`JackpotRoller`, seedable); a re-tick after an untick never rolls. Combos: within 3 s of the last tick, up to x8.

Settings (`lib/fun/fun_settings.dart`): `funSettingsProvider` holds `FunSettings(sound, haptics, calm)`, saved with `shared_preferences` under `fun.sound`, `fun.haptics` and `fun.calm`. `calm` is `null` until the user picks, which follows the platform's reduce-motion setting; show the toggle as `settings.calmIn(context)`. Change them with `ref.read(funSettingsProvider.notifier).setSound(bool)`, `setHaptics(bool)` and `setCalm(bool?)`. Calm mode is gentle, not dead (Ranjit, in T6): no particles, piñata, balloons, hue sweep or card wobble, and no squish on the press; the check still fills (120 ms) and the strike draws, one soft pop plays at `calmVolume` (0.35) when sound is on, a smaller, flatter sticker says the line, and a cleared list still says "All done!" (without balloons); haptics stay light. While calm is on, the header shows a "🌙 Calm" chip under the title (`CalmChip`); a tap turns calm off.

The style (`lib/fun/fun_style.dart`): `celebrationStyleProvider` returns a `CelebrationStyle` whose defaults are look B: the fountain and blob bursts (`BurstSpec`: count, shapes, speed, gravity, spin, life, size, fade, emoji, stagger), the piñata's creatures and rain, the balloons, the copy, combo and jackpot rules, volumes, fonts (Fredoka, Nunito) and timings. The engine reads it at every call.

| File | What |
| --- | --- |
| `celebrations.dart` | the contract and `celebrationsProvider` |
| `fun_engine.dart` | `FunEngine`: combo, jackpot and copy; schedules effects, sounds, haptics |
| `fun_layer.dart` | `FunLayer`, the overlay; burst, sticker, piñata, balloon, cleared-text effects |
| `particles.dart` | `ParticleSystem` (one `CustomPainter`, capped at 140) and `BurstSpec` |
| `fun_paint.dart` | a list colour's shades and complements, read from the look's palette |
| `combo.dart`, `jackpot.dart`, `copy_deck.dart` | combo tracker and `comboStepProvider`, jackpots, copy |
| `fun_sounds.dart`, `sound_backend_*.dart` | Web Audio in the browser, low-latency `audioplayers` on Android |
| `fun_haptics.dart` | `HapticFeedback` on phones, nothing on the web |
| `check_circle.dart`, `strike_text.dart`, `jelly_card.dart` | the task card's widgets |
| `daily_ring.dart`, `streak_badge.dart` | the header's widgets |
| `playground_main.dart` | the playground |

Sounds: `tool/make_sounds.py` (Python stdlib) renders every WAV in `assets/sounds/` from the prototype's WebAudio recipes (its `voice()` and `noise()`: oscillators, glides, envelopes, filters, vibrato, the 0.55 master gain), 44.1 kHz mono, never above -12 dBFS: `pop_1` to `pop_8`, `squish`, `streak`, `undo`, `pinata`, `sparkle` and `toot`. To add one: add a recipe, run `python3 tool/make_sounds.py`, add a `FunSound` value named like the file and play it from the engine. Browsers allow sound only after the first tap on the page, and `tool/shot.sh` mutes Chrome.

To add a celebration: add a member with a default body to `Celebrations` (it stays additive), implement it in `FunEngine` by adding effects to `FunLayer.of(context)` (`BurstEffect`, `StickerEffect`, `PinataEffect`, `BalloonEffect`, `ClearedTextEffect`, or a new `FunEffect`), and give it a button and a `?demo=` name in the playground.

Playground: the sample list on the app's own theme (`lookProvider`), with buttons for each celebration, the list colours, sound, haptics and calm.

```sh
flutter run -t lib/fun/playground_main.dart -d web-server --web-hostname 127.0.0.1 --web-port 4351
flutter build web --release --no-web-resources-cdn \
  -t lib/fun/playground_main.dart -o build/playground   # then serve build/playground on 4351
SETTLE_MS=7900 tool/shot.sh "http://127.0.0.1:4351/?demo=jackpot&slow=3" "$SCRATCH/jackpot.png"
```

`?demo=check|combo|jackpot|cleared|undo|calm` plays one 2.5 s after load (`?wait=` changes that; the web fetches its emoji font meanwhile), `?slow=3` plays everything 3 times slower so a shot catches a moment mid-flight, and `?color=violet|blue|orange|teal|pink|yellow` picks the list colour.

In tests, swap the sound and haptic players: `ProviderScope(overrides: [funSoundsProvider.overrideWithValue(SilentFunSounds())], ...)`, or replace the whole engine with `celebrationsProvider.overrideWithValue(fake)`. The real engine is safe in widget tests too (it is silent under `flutter test`); `pumpAndSettle` waits for its effects to finish.

## Screens and looks

T4 `screens` owns `lib/ui/` and `lib/theme/`. The app is one screen, `HomeScreen` (`lib/ui/home_screen.dart`), top to bottom: `HomeHeader` (the list's bubble in the daily ring, title, streak, ⋮ menu; `header.dart`), `ListSwitcher` (emoji bubbles: Today, This week, then the lists; no names: the header says it), `TaskListView` (task cards, an empty state, "Completed (n)"), `QuickAddBar`; the snackbar floats above the bar. Sheets: task details (`task_details_sheet.dart`), the list editor and the Lists sheet (`list_editor_sheet.dart`).

The app wears look B, Pop (`popLook` in `lib/theme/looks.dart`; `lookProvider` returns it). Every visual choice comes from the look (`TadaLook`, `lib/theme/tada_look.dart`), so a look is mostly tokens:

| Token class | Holds |
| --- | --- |
| `TadaColors` | light and dark: page, surface, ink 1-3, danger, accent; page, chip, shadow tints |
| `ListPaint` | each `ListColor`'s candy (base, deep, light); `todayPaint` Lemon, `weekPaint` Sky |
| `TadaType` | Fredoka (display) and Nunito (body), variable weights; roles listTitle to snack |
| `TadaShape` | cards, check, chips, bubbles, ring, quick-add bar, sheet and snackbar radii |
| `TadaMotion` | hold 1000 ms (calm 600), then away (0.92, 24 px down, 260 ms) and close (300 ms) |

Variants a look picks: `SwitcherStyle` (tabs, bubbles, cartridges), `ChipStyle` (soft, emoji, caps), `HeaderStyle` (title, bubble, hud), `RowStyle` (flat, card), `QuickAddStyle`, `TodayListMarker`, and flags (`compactDone`, `checkIdleUsesList`, `filledSnackAction`, `snackNamesTask`, `strikeTint`, `hueSweepAtCombo`, the ring's). `neutralLook` stays as a plain reference; the cartridge switcher and the HUD header (look C) aren't drawn and fall back to tabs and the title.

- `buildTadaTheme` turns the look into the Material theme, so stock sheets, menus and pickers follow it; widgets read tokens with `context.tada` (`tada.colors`, `tada.text`, `tada.shape`, `tada.paint(list.color)`, `tada.page(paint)`, `tada.chipFill(paint)`, `tada.cardShadows(paint)`).
- Fonts: `assets/fonts/fredoka/` and `assets/fonts/nunito/`, variable TTFs from github.com/google/fonts with their OFL.txt. A variable font shows a weight only through its axis, so `TadaType` sets `fontVariations: [FontVariation('wght', w)]` from each role's `fontWeight`.
- T5's widgets: `TadaCheck`, `StrikeText` (with the list's 70% marker line), `DailyRing` (around the header bubble, with `child`, the list's deep shade on white, its light shade in dark), `StreakBadge` (on `colors.surface`, shadowed in the list's colour in light and black in dark), and `JellyCard` around every task card. In Pop the fun line is T5's sticker, so after a tick the snackbar says "Done: <task>" with Undo; `TaskActions` passes the list's emoji with `taskCompletedWithEmoji`; at a ×5 combo the page's hue sweeps once (`HomeScreen` listens to `comboStepProvider`: only on the way up, never in calm mode).
- A just-cleared list (or Today): `TaskActions` marks it in `justClearedProvider` while the engine's balloons and "All done!" play (about 4 s), and its `EmptyState` fades in once those words are gone instead of saying it twice.
- Dark Today glows amber into bubblegum (`TadaColors.todayGlow`), since lemon over the purple page turns olive.
- This week (`HomeView.week()`, the 🗓️ Sky bubble right after Today) shows `weekProvider`: a rolling week, today and the next six days, so it's as useful on a Saturday. `WeekSliver` (`week_list.dart`) puts the cards under small `WeekDayHeader`s (Overdue, Today, Tomorrow, then "Sat 28 Nov", each with its open count; days with nothing due are left out), and a day's header leaves with its last card. Otherwise it works like Today (`HomeView.isSmart` covers both): each card shows its list's emoji, quick add goes to the first list due today unless a date was typed (beyond the week, the snackbar says where it went), an empty week is the cleared moment, Completed shows what was finished today, and "Nothing due this week 🏝️" is its empty state.
- `TaskActions` (`lib/ui/actions.dart`) does what the screens do to tasks and lists, with the celebration calls and the Undo snackbars. A ticked card is held by `heldTasksProvider` (`lib/ui/ui_state.dart`), merged back into its place by `viewTasksProvider`, and leaves for Completed after the hold.
- Reordering: in a list (not Today), a card drags by its grip (`DragGrip`, six dots at its right), which shows while a mouse is over the card on a computer (`hasMouse(Theme.of(context).platform)`: macOS, Windows, Linux, so also Chrome on the Mac). It drags at once; a click on it doesn't open the task, and a sideways drag on the card still deletes. On phones there's no grip: a long press anywhere on the card drags it. The Lists sheet does the same: its grip drags at once, a long press on a row too.
- Theme mode (system, light, dark) is `themeModeProvider`, saved in `shared_preferences` under `ui.themeMode`.
- Screenshots of every state: `test/ui/shots/run.sh "$SCRATCH/shots"` builds `test/ui/shots/main.dart` (the real app on sample data, one state per `?shot=`: home, today, week, weekempty, empty, quickadd, details, datepicker, editor, lists, completed, menu, finish), serves it on 4341 and shoots each light and dark, plus a wide window (about 2 minutes). `test/ui/flows_test.dart` covers the flows with taps.
