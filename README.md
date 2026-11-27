# Tada

A simple, fun to-do app: lists, due dates and quick add, with a little party every time you finish something. Built with Flutter: it runs in Chrome on the Mac and as an Android app.

- On the Mac: `tool/mac.sh` installs or updates it: a small server on http://127.0.0.1:4321 that starts at login, and `~/Applications/Tada.app`, which opens Tada in its own phone-sized Chrome window. `tool/mac.sh uninstall` removes them.
- On Android: `tool/apk.sh` builds the APK (with due-date reminders) and keeps a copy in `~/Library/Application Support/Tada/apk/`.
- Develop with hot reload: `tool/dev.sh` (port 4320). Check with `flutter analyze` and `flutter test`.
- How it fits together, who owns what and how to work here: [ARCHITECTURE.md](ARCHITECTURE.md).
