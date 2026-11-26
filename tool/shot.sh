#!/usr/bin/env bash
# Screenshot a page (normally Tada) in headless Chrome at phone size: 412x915 CSS px by default.
# Waits for Flutter's first frame, then SETTLE_MS more, and prints the page's errors to stderr.
#
#   tool/shot.sh <url> <out.png> [width height]
#
# Env: THEME=light|dark (default light)  SCALE=pixel ratio (default 1; 2 for crisp detail)
#      SETTLE_MS=wait after the first frame (default 1500)
#      TIMEOUT_MS=give up waiting for the first frame (default 45000)
#      CHROME=Chrome binary  DEBUG=1 shows Chrome's own log
# Exit: 0 ok, 1 bad usage or the page didn't load, 3 Flutter never painted (PNG written anyway).
# The Chrome flags and the reasons for them are in tool/shot.mjs and ARCHITECTURE.md.
set -euo pipefail

if [[ $# -ne 2 && $# -ne 4 ]]; then
  echo "usage: $0 <url> <out.png> [width height]" >&2
  exit 1
fi
if ! command -v node >/dev/null; then
  echo "shot.sh needs node (Homebrew's /opt/homebrew/bin/node)" >&2
  exit 1
fi

here=$(cd "$(dirname "$0")" && pwd)
scratch="$here/../.dart_tool/shot" # gitignored, per checkout
mkdir -p "$scratch"
profile=$(mktemp -d "$scratch/profile.XXXXXX") # a throwaway Chrome profile for this shot only
trap 'rm -rf "$profile"' EXIT

node "$here/shot.mjs" "$profile" "$1" "$2" "${3:-412}" "${4:-915}"
