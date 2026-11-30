#!/usr/bin/env bash
# Builds Tada's Android APK and keeps a copy for installing on the phone.
#
#   tool/apk.sh              flutter build apk --release (one universal APK, signed with this
#                            Mac's Android debug key), then copies it to
#                            ~/Library/Application Support/Tada/apk/tada-<version>-<commit>.apk
#   NO_BUILD=1 tool/apk.sh   copy the existing build/app/outputs/flutter-apk/app-release.apk
#
# Sync with Google needs the real Firebase project's settings, which stay out of this public
# repo: ~/Library/Application Support/Tada/firebase/firebase_options.dart (FIREBASE_OPTIONS to
# use another). With it, the build copies it to lib/firebase_options.dart (gitignored) and
# builds lib/main_firebase.dart; without it, lib/main.dart, which has no sync.
#
# An APK installs over the Tada already on the phone only if it is signed with the same key,
# ~/.android/debug.keystore, and has a higher build number (the +N of pubspec.yaml's
# version:), so keep that file and back it up. Toolchain, signing and reminders:
# ARCHITECTURE.md, Android.
set -euo pipefail
cd "$(dirname "$0")/.."

out=${APK_DIR:-"$HOME/Library/Application Support/Tada/apk"}
apk=build/app/outputs/flutter-apk/app-release.apk
keystore="$HOME/.android/debug.keystore"

# A new debug key would make an APK that can't update the Tada on the phone.
if [[ ! -f $keystore ]] && compgen -G "$out/tada-*.apk" >/dev/null; then
  echo "apk: $keystore is missing, but earlier APKs were signed with it." >&2
  echo "apk: restore it from a backup; a new key can't update the installed Tada." >&2
  exit 1
fi

# Homebrew's Flutter download marks its binaries as downloaded from the internet. The first
# run of each Android compiler then waits for a macOS "Are you sure you want to open it?"
# dialog, and the build hangs until someone clicks Open. Say so instead of hanging.
flutter_root=$(cd "$(dirname "$(readlink -f "$(command -v flutter)")")/.." && pwd)
for snapshot in "$flutter_root"/bin/cache/artifacts/engine/android-*-release/darwin-x64/gen_snapshot; do
  [[ -f $snapshot ]] || continue
  flags=$(xattr -p com.apple.quarantine "$snapshot" 2>/dev/null | cut -d';' -f1) || continue
  if (( (16#${flags:-0} & 16#40) == 0 )); then
    echo "apk: macOS hasn't approved $snapshot yet (a new Flutter?)." >&2
    echo "apk: run '$snapshot --version' once in Terminal and click Open, for each of the" >&2
    echo "apk: android-*-release ones, then run tool/apk.sh again." >&2
    exit 1
  fi
done

if [[ -z ${NO_BUILD:-} ]]; then
  # Sync: the real Firebase project's settings, copied in (ARCHITECTURE.md, Sync).
  firebase_options=${FIREBASE_OPTIONS:-"$HOME/Library/Application Support/Tada/firebase/firebase_options.dart"}
  target=lib/main.dart
  if [[ -f $firebase_options ]]; then
    cp "$firebase_options" lib/firebase_options.dart
    target=lib/main_firebase.dart
  else
    echo "apk: no $firebase_options, so this APK has no sync with Google" >&2
  fi
  flutter build apk --release -t "$target"
fi
[[ -f $apk ]] || { echo "apk: no $apk; build it first" >&2; exit 1; }

version=$(sed -n 's/^version: *\([^+ ]*\).*/\1/p' pubspec.yaml)
commit=$(git rev-parse --short HEAD)
[[ -z $(git status --porcelain --untracked-files=no) ]] || commit="$commit-dirty"
mkdir -p "$out"
dest="$out/tada-$version-$commit.apk"
cp "$apk" "$dest"
echo "apk: $dest ($(du -h "$dest" | cut -f1 | tr -d ' '), sha256 $(shasum -a 256 "$dest" | cut -c1-12)...)"
