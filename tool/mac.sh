#!/usr/bin/env bash
# Try Tada on the Mac: a release web build served on http://127.0.0.1:4321 and opened in a
# phone-sized Chrome app window. Ctrl-C stops the server. (T6 turns this into a one-click app.)
#   NO_OPEN=1   build and serve only, no window (for checks with tool/shot.sh)
#   PORT=4321   keep 4321 for real use: the browser keeps Tada's data per origin (host and port)
set -euo pipefail
cd "$(dirname "$0")/.."

port=${PORT:-4321}
url="http://127.0.0.1:$port"
if (exec 3<>"/dev/tcp/127.0.0.1/$port") 2>/dev/null; then
  echo "Port $port is busy (another tool/mac.sh or tool/dev.sh?). Stop it or set PORT." >&2
  exit 1
fi

# --no-web-resources-cdn: CanvasKit is served from build/web, not fetched from Google's CDN.
flutter build web --release --no-web-resources-cdn

# T6: serve with "Cache-Control: no-cache" so the window never shows a stale build.
python3 -m http.server "$port" --bind 127.0.0.1 --directory build/web \
  >build/mac-server.log 2>&1 &
server=$!
trap 'kill "$server" 2>/dev/null || true' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

for _ in $(seq 50); do # give the server up to 5 s to answer
  if curl -fs -o /dev/null "$url/"; then break; fi
  if ! kill -0 "$server" 2>/dev/null; then
    echo "The web server didn't start:" >&2
    cat build/mac-server.log >&2
    exit 1
  fi
  sleep 0.1
done

if [[ "${NO_OPEN:-0}" != 1 ]]; then
  open -na "Google Chrome" --args --app="$url" --window-size=412,915
fi
echo "Tada is running at $url (Ctrl-C to stop)."
wait "$server"
