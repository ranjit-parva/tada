#!/usr/bin/env bash
# Checks for real that Tada's data survives a page reload and a browser restart in Chrome.
# Builds the check page (main.dart here, which opens storage exactly like lib/main.dart),
# serves it on 127.0.0.1:$PORT, runs check.mjs in headless Chrome with a throwaway profile,
# then stops the server and deletes the profile. No window opens.
#
#   test/data/reload_check/run.sh
#
# Env: PORT (default 4331, core's port; never 4321, where Ranjit's data lives)
#      WORK=folder for the build, logs and profile (default .dart_tool/reload_check)
# Exit: 0 pass, 1 fail.
set -euo pipefail
cd "$(dirname "$0")/../../.."

port=${PORT:-4331}
work=${WORK:-$PWD/.dart_tool/reload_check}
if (exec 3<>"/dev/tcp/127.0.0.1/$port") 2>/dev/null; then
  echo "Port $port is busy. Stop what's on it or set PORT." >&2
  exit 1
fi
rm -rf "$work/web" "$work/profile"
mkdir -p "$work"

echo "Building the check page..."
if ! flutter build web --release --no-web-resources-cdn \
  -t test/data/reload_check/main.dart -o "$work/web" >"$work/build.log" 2>&1; then
  cat "$work/build.log" >&2
  exit 1
fi

python3 -m http.server "$port" --bind 127.0.0.1 --directory "$work/web" \
  >"$work/server.log" 2>&1 &
server=$!
disown "$server" # no "Terminated" line when the trap stops it
trap 'kill "$server" 2>/dev/null || true; rm -rf "$work/profile"' EXIT
for _ in $(seq 50); do
  if curl -fs -o /dev/null "http://127.0.0.1:$port/"; then break; fi
  sleep 0.1
done

node test/data/reload_check/check.mjs "$work/profile" "http://127.0.0.1:$port/"
