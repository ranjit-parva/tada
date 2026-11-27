#!/usr/bin/env bash
# Screenshots of every screen state, light and dark, at 412x915: builds the shots page
# (main.dart here: the real app on sample data, one state per ?shot=), serves it on
# 127.0.0.1:$PORT, captures each state with tool/shot.sh, then stops the server.
# No window opens. Look at every PNG afterwards.
#
#   test/ui/shots/run.sh <out-dir> [shot ...]
#
# Env: PORT (default 4341, screens' port; never 4321, where Ranjit's data lives)
#      WORK=folder for the build and server log (default .dart_tool/ui_shots)
#      SCALE, SETTLE_MS as for tool/shot.sh
set -euo pipefail
cd "$(dirname "$0")/../../.."

out=${1:?usage: test/ui/shots/run.sh <out-dir> [shot ...]}
shift
shots=("$@")
if [[ ${#shots[@]} -eq 0 ]]; then
  shots=(home today week weekempty empty quickadd details datepicker editor lists completed menu
    finish)
fi
port=${PORT:-4341}
work=${WORK:-$PWD/.dart_tool/ui_shots}
if (exec 3<>"/dev/tcp/127.0.0.1/$port") 2>/dev/null; then
  echo "Port $port is busy. Stop what's on it or set PORT." >&2
  exit 1
fi
mkdir -p "$out" "$work"
rm -rf "$work/web"

echo "Building the shots page..."
if ! flutter build web --release --no-web-resources-cdn \
  -t test/ui/shots/main.dart -o "$work/web" >"$work/build.log" 2>&1; then
  cat "$work/build.log" >&2
  exit 1
fi

python3 -m http.server "$port" --bind 127.0.0.1 --directory "$work/web" \
  >"$work/server.log" 2>&1 &
server=$!
disown "$server"
trap 'kill "$server" 2>/dev/null || true' EXIT
for _ in $(seq 50); do
  if curl -fs -o /dev/null "http://127.0.0.1:$port/"; then break; fi
  sleep 0.1
done

export SETTLE_MS=${SETTLE_MS:-2500}
for shot in "${shots[@]}"; do
  for theme in light dark; do
    echo "$shot ($theme)"
    THEME=$theme tool/shot.sh "http://127.0.0.1:$port/?shot=$shot" "$out/$shot-$theme.png"
  done
done
echo "wide (light)"
tool/shot.sh "http://127.0.0.1:$port/?shot=home" "$out/wide-light.png" 1280 800
echo "Shots in $out"
