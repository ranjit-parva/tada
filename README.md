# Tada

A simple, fun to-do app: lists, due dates and quick add, with a little party every time you finish something. It's Ranjit's own to-do app, built with Flutter: an Android app, and a web app that runs in Chrome on a Mac.

## Install it on Android

1. On the phone, open [the latest release](https://github.com/ranjit-parva/tada/releases/latest) and download the APK under Assets (`tada-<version>-build<N>.apk`).
2. Open the downloaded file. The first time, Android asks to allow installs from the browser (or the Files app): tap Settings, switch on "Allow from this source", go back and tap Install. If Play Protect says it doesn't know the developer, tap More details, then Install anyway.
3. Open Tada.

After that, Tada updates itself. Once a day it looks for a new release here, and when there is one it shows a card with what's new: one tap downloads it and hands it to Android's installer, and your tasks stay put. The first update asks once to allow installs from Tada itself; the card walks you through it. ⋮ > Check for updates checks at any time and shows the installed version.

Your tasks live only on your phone, unless you sign in to sync: ⋮ > Sync with Google, on the phone and on the Mac, and both show the same lists, tasks and streak (through Firebase; offline, Tada carries on and catches up). Otherwise the one thing Tada fetches from the internet is the latest release from this repo.

## On the Mac, and working on it

- `tool/setup-mac.sh` sets up a new Mac in one go: Flutter, the JDK, the Android SDK and the Mac app, plus checks for the signing key, gh and SSH. Safe to run again: whatever is there is "already done" ([ARCHITECTURE.md](ARCHITECTURE.md), New Mac).
- `tool/mac.sh` installs or updates Tada on the Mac: a small server on http://127.0.0.1:4321 that starts at login, and `~/Applications/Tada.app`, which opens Tada in its own phone-sized Chrome window. `tool/mac.sh uninstall` removes them.
- `tool/apk.sh` builds the Android APK (with due-date reminders) and keeps a copy in `~/Library/Application Support/Tada/apk/`.
- `tool/release.sh "<what's new>"` publishes the next version to Releases, where phones pick it up.
- Sync with Google needs the Firebase project's settings, kept out of this public repo in `~/Library/Application Support/Tada/firebase/`; `apk.sh` and `mac.sh` copy them in ([ARCHITECTURE.md](ARCHITECTURE.md), Sync). `test/sync/e2e/run.sh` checks two browsers syncing through Firebase's local emulator.
- Develop with hot reload: `tool/dev.sh` (port 4320). Check with `flutter analyze` and `flutter test`.
- How it fits together, who owns what and how to work here: [ARCHITECTURE.md](ARCHITECTURE.md).
