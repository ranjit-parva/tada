#!/usr/bin/env bash
# Develop with hot reload: a debug build served on http://127.0.0.1:4320 (open it in Chrome).
# Keys: r hot reload, R hot restart, q quit. Without a terminal (agents, background runs):
#   kill -USR1 "$(cat .dart_tool/dev.pid)"   # hot reload
#   kill -USR2 "$(cat .dart_tool/dev.pid)"   # hot restart
# PORT (default 4320): not 4321, where the installed Tada (tool/mac.sh) serves Ranjit's own
# app; the browser keeps Tada's data per origin (host and port), so each port has its own.
# Extra arguments go to `flutter run`.
set -euo pipefail
cd "$(dirname "$0")/.."

port=${PORT:-4320}
if (exec 3<>"/dev/tcp/127.0.0.1/$port") 2>/dev/null; then
  echo "Port $port is busy (another tool/dev.sh?). Stop it or set PORT." >&2
  exit 1
fi
mkdir -p .dart_tool
rm -f .dart_tool/dev.pid # flutter may leave a stale one behind when it's killed
exec flutter run -d web-server --web-hostname 127.0.0.1 --web-port "$port" \
  --pid-file .dart_tool/dev.pid "$@"
