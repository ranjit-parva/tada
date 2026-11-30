#!/usr/bin/env bash
# Installs Tada on this Mac, or updates it: run it again after pulling new code.
#
#   tool/mac.sh              build the release web app and install (or update) everything:
#   tool/mac.sh uninstall    remove the server, the app and the copy (your tasks stay in Chrome)
#
# What it puts where (all for this user only, nothing system-wide):
#   ~/Library/Application Support/Tada/web    a copy of the release build, so the app never
#                                             changes while someone builds in the repo
#   ~/Library/Application Support/Tada/serve.py
#   ~/Library/LaunchAgents/local.tada.plist   serves that copy on http://127.0.0.1:4321/ from
#                                             login on, restarted if it stops (KeepAlive)
#   ~/Library/Logs/tada.log                   the server's log (startup and errors only)
#   ~/Applications/Tada.app                   double-click: Tada in its own phone-sized Chrome
#                                             window, with Pop's icon
#
# Port 4321 never changes: Chrome keeps Tada's tasks per origin, http://127.0.0.1:4321.
# Sync with Google: the build copies the real Firebase project's settings in from
# ~/Library/Application Support/Tada/firebase/firebase_options.dart (FIREBASE_OPTIONS to use
# another) and builds lib/main_firebase.dart; without them, lib/main.dart, with no sync.
# Env: NO_BUILD=1 installs the existing build/web as it is. For trying the installer itself
# without touching the real install: PORT, LABEL, SUPPORT, APP (e.g. PORT=4362
# LABEL=local.tada-test SUPPORT=/tmp/x APP=/tmp/x/Tada.app).
set -euo pipefail
cd "$(dirname "$0")/.."
repo=$PWD

port=${PORT:-4321}
label=${LABEL:-local.tada}
support=${SUPPORT:-"$HOME/Library/Application Support/Tada"}
app=${APP:-"$HOME/Applications/Tada.app"}
agent="$HOME/Library/LaunchAgents/$label.plist"
log="$HOME/Library/Logs/${label#local.}.log"
url="http://127.0.0.1:$port/"
domain="gui/$(id -u)"
python=/usr/bin/python3 # the stock macOS Python: present at login, untouched by Homebrew

say() { printf '%s\n' "$*"; }
die() { printf 'mac.sh: %s\n' "$*" >&2; exit 1; }
answers() { curl -fsS -o /dev/null --max-time 1 "$url" 2>/dev/null; }
agent_pid() { launchctl print "$domain/$label" 2>/dev/null | awk '$1 == "pid" { print $3 }'; }

stop_agent() {
  launchctl bootout "$domain/$label" 2>/dev/null || true
  for _ in $(seq 50); do # up to 5 s for launchd to let go of it
    launchctl print "$domain/$label" >/dev/null 2>&1 || return 0
    sleep 0.1
  done
  die "launchd still runs $label; try again in a moment"
}

if [[ "${1:-}" == uninstall ]]; then
  stop_agent
  rm -f "$agent"
  rm -rf "$app" "$support"
  say "Removed $label, $app and $support."
  say "Your tasks are still in Chrome's storage for $url; run tool/mac.sh to bring Tada back."
  exit 0
fi
[[ $# -eq 0 ]] || die "usage: tool/mac.sh [uninstall]"

[[ "$(uname)" == Darwin ]] || die "this installs Tada on a Mac"
[[ -x "$python" ]] || die "$python is missing (install the Xcode Command Line Tools)"
[[ -d "/Applications/Google Chrome.app" ]] || die "Tada.app opens Google Chrome, which isn't in /Applications"

# Someone else on the port (tool/dev.sh, an old server)? The agent couldn't take it.
if answers && [[ -z "$(agent_pid)" ]]; then
  die "port $port is busy, and not with $label: stop that server (tool/dev.sh? a tmux one?), then run this again (NO_BUILD=1 skips the build)"
fi

# 1. The release build. --no-web-resources-cdn: CanvasKit comes from the build, not a CDN;
# web/flutter_bootstrap.js does the same for the emoji font. Works offline.
if [[ "${NO_BUILD:-0}" != 1 ]]; then
  # Sync: the real Firebase project's settings, copied in (ARCHITECTURE.md, Sync).
  firebase_options=${FIREBASE_OPTIONS:-"$HOME/Library/Application Support/Tada/firebase/firebase_options.dart"}
  target=lib/main.dart
  if [[ -f $firebase_options ]]; then
    cp "$firebase_options" lib/firebase_options.dart
    target=lib/main_firebase.dart
  else
    say "No $firebase_options: building without sync with Google."
  fi
  say "Building the release web app..."
  flutter build web --release --no-web-resources-cdn -t "$target"
fi
[[ -f build/web/index.html ]] || die "no build/web: run without NO_BUILD=1"
commit=$(git -C "$repo" rev-parse --short HEAD 2>/dev/null || echo unknown)
dirty=$(git -C "$repo" status --porcelain 2>/dev/null | grep -q . && echo ' (with uncommitted changes)' || true)

# 2. A stable copy, swapped in whole, so a reload never mixes two builds.
mkdir -p "$support"
rm -rf "$support/web.new" "$support/web.old"
cp -R build/web "$support/web.new"
printf 'Tada %s%s, installed %s from %s\n' "$commit" "$dirty" "$(date '+%Y-%m-%d %H:%M')" \
  "$repo" >"$support/web.new/build.txt"
cp tool/serve.py "$support/serve.py.new"
mv -f "$support/serve.py.new" "$support/serve.py"
[[ -d "$support/web" ]] && mv "$support/web" "$support/web.old"
mv "$support/web.new" "$support/web"
rm -rf "$support/web.old"
say "Copied the build to $support/web ($commit$dirty)."

# 3. The LaunchAgent: serves the copy from login on; launchd restarts it if it stops.
mkdir -p "$(dirname "$agent")" "$(dirname "$log")"
cat >"$agent.new" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$label</string>
  <key>ProgramArguments</key>
  <array>
    <string>$python</string>
    <string>-I</string>
    <string>$support/serve.py</string>
    <string>--directory</string>
    <string>$support/web</string>
    <string>--port</string>
    <string>$port</string>
  </array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>ThrottleInterval</key><integer>5</integer>
  <key>StandardOutPath</key><string>$log</string>
  <key>StandardErrorPath</key><string>$log</string>
</dict>
</plist>
PLIST
plutil -lint "$agent.new" >/dev/null || die "the LaunchAgent plist doesn't parse"
mv -f "$agent.new" "$agent"
stop_agent
launchctl bootstrap "$domain" "$agent"
for _ in $(seq 50); do # up to 5 s for the server to answer
  if curl -fsS --max-time 1 "${url}build.txt" 2>/dev/null | grep -q "Tada $commit"; then break; fi
  sleep 0.1
done
curl -fsS --max-time 1 "${url}build.txt" 2>/dev/null | grep -q "Tada $commit" ||
  die "$label didn't start serving on $url; see $log and: launchctl print $domain/$label"
say "Serving it on $url ($label, pid $(agent_pid))."

# 4. Tada.app: opens the page in its own Chrome app window at phone size. Chrome keeps the
# data per profile; the window opens in the profile Chrome last used, like the link does.
work=$(mktemp -d "${TMPDIR:-/tmp}/tada-app.XXXXXX")
trap 'rm -rf "$work"' EXIT
bundle="$work/Tada.app"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources" "$work/Tada.iconset"
for size in 16 32 128 256 512; do
  sips -z "$size" "$size" tool/icon/tada-mac-1024.png \
    --out "$work/Tada.iconset/icon_${size}x${size}.png" >/dev/null
  sips -z $((size * 2)) $((size * 2)) tool/icon/tada-mac-1024.png \
    --out "$work/Tada.iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$work/Tada.iconset" -o "$bundle/Contents/Resources/Tada.icns"
cat >"$bundle/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Tada</string>
  <key>CFBundleDisplayName</key><string>Tada</string>
  <key>CFBundleIdentifier</key><string>$label.app</string>
  <key>CFBundleExecutable</key><string>Tada</string>
  <key>CFBundleIconFile</key><string>Tada</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>$commit</string>
  <key>LSMinimumSystemVersion</key><string>11.0</string>
  <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST
cat >"$bundle/Contents/MacOS/Tada" <<SCRIPT
#!/bin/sh
# Tada.app, made by tool/mac.sh in $repo.
# Opens $url (served by the LaunchAgent $label) in its own phone-sized
# Chrome app window, in your normal Chrome profile: the same tasks as the link.
url='$url'
if ! /usr/bin/curl -fsS -o /dev/null --max-time 1 "\$url"; then
  # Not answering (just logged in, or stopped): ask launchd to start it, then wait a moment.
  /bin/launchctl kickstart "gui/\$(/usr/bin/id -u)/$label" >/dev/null 2>&1
  i=0
  while [ \$i -lt 20 ] && ! /usr/bin/curl -fsS -o /dev/null --max-time 1 "\$url"; do
    /bin/sleep 0.25
    i=\$((i + 1))
  done
fi
exec /usr/bin/open -na 'Google Chrome' --args --app="\$url" --window-size=412,915
SCRIPT
chmod +x "$bundle/Contents/MacOS/Tada"
plutil -lint "$bundle/Contents/Info.plist" >/dev/null || die "Tada.app's Info.plist doesn't parse"
mkdir -p "$(dirname "$app")"
rm -rf "$app"
mv "$bundle" "$app"
# Tell Finder, Spotlight and Launchpad about it (and its icon).
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister \
  -f "$app" >/dev/null 2>&1 || true
say "Made $app."
say "Done: open Tada.app (in Finder or Spotlight) or $url in Chrome."
