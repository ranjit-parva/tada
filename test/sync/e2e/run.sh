#!/usr/bin/env bash
# Sync's end-to-end check against the Firebase Emulator Suite (auth and Firestore, project
# demo-tada, firebase.json's ports): builds Tada's web app against the emulator, serves it on
# 4371, and runs check.mjs: two headless Chromes (a "Mac" and a "phone", separate profiles) sign
# in to the same emulator account, add, tick and edit on one and see it on the other, go offline
# and converge, and check the rules and sign-out. About two minutes; everything it starts, it
# stops. Screenshots go to the folder given (default: .dart_tool/sync-e2e/shots); the
# throwaway Chrome profiles live in .dart_tool/sync-e2e/chrome, as tool/shot.sh's do.
#
#   test/sync/e2e/run.sh [screenshot folder]
#   NO_BUILD=1 test/sync/e2e/run.sh   reuse build/web (made with the emulator define)
#
# Needs the Firebase CLI (`firebase`, the standalone binary in ~/.local/bin; 14.x, the last
# that runs the emulators on Java 17) and Temurin 17 (ARCHITECTURE.md, Sync).
set -euo pipefail
cd "$(dirname "$0")/../../.."
repo=$PWD
shots=${1:-"$repo/.dart_tool/sync-e2e/shots"}
work="$repo/.dart_tool/sync-e2e/run"
rm -rf "$work"
mkdir -p "$work" "$shots"
port=${PORT:-4371}
export JAVA_HOME=${JAVA_HOME:-"$HOME/Library/Java/JavaVirtualMachines/temurin-17.jdk/Contents/Home"}
export PATH="$JAVA_HOME/bin:$HOME/.local/bin:$PATH" NO_UPDATE_NOTIFIER=1
[[ -x $JAVA_HOME/bin/java ]] || { echo "e2e: no JDK at $JAVA_HOME" >&2; exit 1; }
command -v firebase >/dev/null || { echo "e2e: no firebase CLI on the PATH" >&2; exit 1; }
node=$(command -v node) || { echo "e2e: no node on the PATH" >&2; exit 1; }

# The emulators and the web server run in their own process groups (job control), so one
# signal stops each whole group: the standalone firebase binary is a launcher whose Node and
# the Firestore emulator's Java would outlive it.
set -m
groups=()
cleanup() {
  for group in "${groups[@]}"; do kill -INT -- "-$group" 2>/dev/null || true; done
  for _ in $(seq 40); do
    alive=0
    for group in "${groups[@]}"; do kill -0 -- "-$group" 2>/dev/null && alive=1; done
    ((alive)) || break
    sleep 0.25
  done
  for group in "${groups[@]}"; do kill -KILL -- "-$group" 2>/dev/null || true; done
  rm -rf "$work"
}
trap cleanup EXIT

if [[ -z ${NO_BUILD:-} ]]; then
  flutter build web --release --no-web-resources-cdn --dart-define=TADA_FIREBASE_EMULATOR=127.0.0.1
fi

# (Not emulators:exec: under it, Firestore's web channel answers the browsers only after
# tens of seconds.)
firebase emulators:start --only auth,firestore --project demo-tada >"$work/emulators.log" 2>&1 &
groups+=($!)
for _ in $(seq 120); do
  grep -q 'All emulators ready' "$work/emulators.log" && break
  sleep 1
done
grep -q 'All emulators ready' "$work/emulators.log" || { cat "$work/emulators.log" >&2; exit 1; }

python3 "$repo/tool/serve.py" --directory "$repo/build/web" --port "$port" >"$work/serve.log" 2>&1 &
groups+=($!)
sleep 1

status=0
"$node" "$repo/test/sync/e2e/check.mjs" "http://127.0.0.1:$port/" "$shots" "$work/chrome" || status=$?
echo "e2e: screenshots in $shots"
exit "$status"
