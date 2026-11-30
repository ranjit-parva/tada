#!/usr/bin/env bash
# Sets up a new Apple-silicon Mac to build, run and release Tada, or checks one that's set up.
# Each step looks first and says "already done" when there's nothing to do, so running it again
# changes nothing.
#
#   tool/setup-mac.sh                    set up what's missing, check the rest, install the Mac app
#   tool/setup-mac.sh --dry-run          only print the plan: what's done and what it would do
#   tool/setup-mac.sh --accept-licenses  accept Google's Android SDK licenses without asking
#   tool/setup-mac.sh --with-emulator    also the Android emulator, its arm64 image, AVD tada_api36
#
# Needs Homebrew (it says how to get it if it's missing). No sudo, never `brew upgrade`, nothing
# outside this user. The steps, in order (ARCHITECTURE.md, New Mac):
#   Flutter         brew install --cask flutter, without updating or upgrading anything else
#   Gatekeeper      Homebrew marks Flutter's files as downloaded from the internet, so macOS holds
#                   the first run of each binary behind an "Are you sure?" dialog and a build hangs;
#                   marks the ones Tada's builds run approved, as clicking Open would
#   analytics       off for flutter and dart (one shared setting)
#   JDK 17          Temurin from Adoptium's API, SHA-256 checked, unpacked as
#                   ~/Library/Java/JavaVirtualMachines/temurin-17.jdk (not Homebrew's openjdk@17)
#   Android SDK     ~/Library/Android/sdk: Google's licenses (asked, or --accept-licenses), then
#                   the packages listed below
#   flutter         config --android-sdk and --jdk-dir, pub get, a doctor summary
#   checks          ~/.android/debug.keystore, the Firebase settings sync needs, the repo's git
#                   email, gh, SSH to GitHub, Chrome
#   Mac app         tool/mac.sh, unless Tada is installed and serving already
# Anything left to do by hand is listed at the end, and the exit status is then 1.
set -euo pipefail

sdk="$HOME/Library/Android/sdk"
jdk="$HOME/Library/Java/JavaVirtualMachines/temurin-17.jdk"
jdk_home="$jdk/Contents/Home"
keystore="$HOME/.android/debug.keystore"
# The real Firebase project's settings for sync with Google, kept out of the public repo; apk.sh
# and mac.sh copy them in (ARCHITECTURE.md, Sync).
firebase_options="$HOME/Library/Application Support/Tada/firebase/firebase_options.dart"
move_dir="$HOME/Downloads/tada-move-to-new-mac"
telemetry="$HOME/.dart-tool/dart-flutter-telemetry.config" # flutter's and dart's analytics
flutter_tested=3.50.1                                         # ARCHITECTURE.md, Stack
noreply=1586527+ranjit-parva@users.noreply.github.com
# The SDK packages Tada's APK builds use, as on the Mac T7 set up (ARCHITECTURE.md, Toolchain
# on this Mac). Gradle would fetch the NDK, CMake and platform 35 itself on the first build.
packages=("cmdline-tools;latest" platform-tools "platforms;android-35" "platforms;android-36"
  "platforms;android-37.0" "build-tools;36.0.0" "ndk;28.2.13676358" "cmake;3.22.1")
avd=tada_api36
avd_image="system-images;android-36;google_apis;arm64-v8a"
emulator_packages=(emulator "$avd_image")
# Google's command-line tools 22.0: the last whose sdkmanager asks for the licenses itself. 23,
# what cmdline-tools;latest installs, hands sdkmanager over to Google's new Android CLI, which
# has no license prompt and sends usage metrics. Used from a temporary folder, then deleted.
# The SHA-1 in Google's repository index is c4e0dbc53f1a4ce04fc2b11d4e2c4675001a95af.
bootstrap_url=https://dl.google.com/android/repository/commandlinetools-mac_arm64-15859902_latest.zip
bootstrap_sha256=835b62a26162b229b441d1f6d4680383815a270809eb33522c0d480fa5002c4e
adoptium="https://api.adoptium.net/v3/assets/latest/17/hotspot?architecture=aarch64&image_type=jdk&os=mac&vendor=eclipse"
brew_env=(HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_UPGRADE=1 HOMEBREW_NO_INSTALLED_DEPENDENTS_CHECK=1)

repo="" dry=0 accept=0 with_emulator=0 # set by main
todo=()        # what's left for a person, printed at the end
flutter_root="" # set once Flutter is there
flutter_ok=1    # 0 in a dry run while macOS would still stop Flutter's binaries
work=""        # a temporary folder, made when a download needs one
cleanup() { if [[ -n $work ]]; then rm -rf "$work"; fi; }
trap cleanup EXIT

say() { printf '%s\n' "$*"; }
die() { printf 'setup-mac: %s\n' "$*" >&2; exit 1; }
report() { printf '  %-16s %s\n' "$1" "$2"; }             # report <step> <what happened>
note() { printf '  %-16s %s\n' "" "$*"; }                 # a further line under a step
tilde() { case $1 in "$HOME"/*) printf '~%s' "${1#"$HOME"}" ;; *) printf '%s' "$1" ;; esac; }
need() { todo+=("$1: $2"); report "$1" "TO DO: $2"; }    # need <step> <what to do>
workdir() { [[ -n $work ]] || work=$(mktemp -d "${TMPDIR:-/tmp}/tada-setup.XXXXXX"); }

download() { # download <url> <file>
  local progress=-sS
  [[ -t 2 ]] && progress=--progress-bar
  curl -fL --retry 2 --connect-timeout 20 "$progress" -o "$2" "$1"
}
check_sha256() { # check_sha256 <file> <expected>
  local got
  got=$(shasum -a 256 "$1" | cut -d' ' -f1)
  [[ $got == "$2" ]] || die "$(basename "$1") has SHA-256 $got, not the expected $2: not using it"
}

installed() { [[ -f $sdk/${1//;//}/package.xml ]]; } # an SDK package, by its sdkmanager path
licensed() { [[ -s $sdk/licenses/android-sdk-license ]]; }

# --- Homebrew --------------------------------------------------------------------------------
step_homebrew() {
  local brew="" version on_path=1
  if command -v brew >/dev/null; then
    brew=$(command -v brew)
  elif [[ -x /opt/homebrew/bin/brew ]]; then
    brew=/opt/homebrew/bin/brew on_path=0
  else
    cat >&2 <<'EOF'
setup-mac: Homebrew isn't installed. Install it first; it also brings Apple's Command Line Tools
(git and the stock python3, which Tada's tools use). In Terminal:

  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"

then do the "Next steps" it prints (they put brew on your PATH) and run tool/setup-mac.sh again.
EOF
    exit 1
  fi
  eval "$("$brew" shellenv bash)" # brew's PATH for this run, whatever the shell profile says
  version=$(brew --version 2>/dev/null) || version=Homebrew
  report Homebrew "ok: $(tilde "$brew") (${version%%$'\n'*})"
  if ((!on_path)); then
    need Homebrew "put brew on your PATH (flutter is there too): echo 'eval \"\$(/opt/homebrew/bin/brew shellenv)\"' >> ~/.zprofile, then open a new Terminal window"
  fi
}

# --- Flutter ---------------------------------------------------------------------------------
step_flutter() {
  local version
  if version=$(brew list --cask --versions flutter 2>/dev/null) && [[ -n $version ]]; then
    report Flutter "already done: ${version#flutter } (Homebrew's cask)"
  elif ((dry)); then
    report Flutter "would run: brew install --cask flutter (${brew_env[*]})"
    return
  else
    report Flutter "installing: brew install --cask flutter, no Homebrew update or upgrades..."
    env "${brew_env[@]}" brew install --cask flutter
    version=$(brew list --cask --versions flutter)
    report Flutter "installed ${version#flutter }"
  fi
  command -v flutter >/dev/null || die "brew installed Flutter, but there's no flutter on the PATH"
  flutter_root=$(cd "$(dirname "$(readlink -f "$(command -v flutter)")")/.." && pwd)
  version=$(plutil -extract frameworkVersion raw -o - "$flutter_root/bin/cache/flutter.version.json" \
    2>/dev/null) || version=""
  if [[ -n $version && $version != "$flutter_tested" ]]; then
    note "Flutter $version, not the $flutter_tested ARCHITECTURE.md names: if a build or"
    note "flutter analyze trips over it, that's why"
  fi
}

# --- Gatekeeper ------------------------------------------------------------------------------
# The Flutter binaries Tada's tools run: Dart; the web build's shader compiler and icon font
# subsetter; flutter test's runner; the Android release AOT compilers (tool/apk.sh checks those).
gatekept() {
  local f
  for f in "$flutter_root"/bin/cache/dart-sdk/bin/{dart,dartvm,dartaotruntime} \
    "$flutter_root"/bin/cache/artifacts/engine/darwin-x64/{impellerc,font-subset,flutter_tester} \
    "$flutter_root"/bin/cache/artifacts/engine/android-*-release/darwin-x64/gen_snapshot; do
    if [[ -f $f ]]; then printf '%s\n' "$f"; fi
  done
}

step_gatekeeper() {
  local f q flags rest n=0 waiting=()
  if [[ -z $flutter_root ]]; then
    report Gatekeeper "would approve the Flutter binaries Tada's builds run, once Flutter is there"
    return
  fi
  while IFS= read -r f; do
    n=$((n + 1))
    q=$(xattr -p com.apple.quarantine "$f" 2>/dev/null) || continue # not marked: nothing to do
    flags=${q%%;*}
    [[ $flags =~ ^[0-9a-fA-F]{1,4}$ ]] || continue
    if (((16#$flags & 16#40) == 0)); then waiting+=("$f"); fi # 0x40: the user approved it
  done < <(gatekept)
  if ((${#waiting[@]} == 0)); then
    report Gatekeeper "already done: macOS won't stop any of the $n Flutter binaries Tada's builds run"
    return
  fi
  if ((dry)); then
    flutter_ok=0
    report Gatekeeper "would approve ${#waiting[@]} Flutter binaries macOS would otherwise stop:"
  else
    for f in "${waiting[@]}"; do
      q=$(xattr -p com.apple.quarantine "$f")
      flags=${q%%;*} rest=""
      if [[ $q == *';'* ]]; then rest=";${q#*;}"; fi
      xattr -w com.apple.quarantine "$(printf '%04x' $((16#$flags | 16#40)))$rest" "$f"
    done
    report Gatekeeper "approved ${#waiting[@]} Flutter binaries:"
  fi
  for f in "${waiting[@]}"; do note "${f#"$flutter_root"/bin/cache/}"; done
  note "Homebrew marks Flutter's files as downloaded from the internet, and macOS holds the"
  note "first run of each binary until someone clicks Open in an \"Are you sure you want to"
  note "open it?\" dialog: a build waiting on one just hangs. These are marked approved, as"
  note "that click would (their quarantine flag gets bit 0x40). After a Flutter upgrade, run"
  note "this again for the new ones."
}

# --- Analytics -------------------------------------------------------------------------------
# flutter and dart share one setting, reporting= in $telemetry: flutter --disable-analytics turns
# off both (dart --disable-analytics would only send Google a second "opted out" event).
step_analytics() {
  if grep -qx 'reporting=0' "$telemetry" 2>/dev/null; then
    report Analytics "already done: off for flutter and dart"
  elif ((dry)) || [[ -z $flutter_root ]]; then
    report Analytics "would run: flutter --disable-analytics (off for flutter and dart)"
  else
    flutter --disable-analytics >/dev/null
    grep -qx 'reporting=0' "$telemetry" || die "analytics still on: see $telemetry"
    report Analytics "turned off for flutter and dart (flutter --disable-analytics)"
  fi
}

# --- JDK 17 ----------------------------------------------------------------------------------
step_jdk() {
  local json link sum name dirs
  if [[ -x $jdk_home/bin/java ]] && grep -q '^JAVA_VERSION="17\.' "$jdk_home/release" 2>/dev/null; then
    name=$(sed -n 's/^IMPLEMENTOR_VERSION="\(.*\)"$/\1/p' "$jdk_home/release")
    report "JDK 17" "already done: ${name:-JDK 17} in $(tilde "$jdk")"
    return
  fi
  [[ ! -e $jdk ]] || die "$jdk is there but isn't a JDK 17: move it aside, then run this again"
  if ((dry)); then
    report "JDK 17" "would install Adoptium's latest Temurin 17 (SHA-256 checked) as $(tilde "$jdk")"
    return
  fi
  workdir
  json=$(curl -fsSL --retry 2 --connect-timeout 20 "$adoptium") || die "can't reach $adoptium"
  link=$(plutil -extract 0.binary.package.link raw -o - - <<<"$json")
  sum=$(plutil -extract 0.binary.package.checksum raw -o - - <<<"$json")
  name=$(plutil -extract 0.release_name raw -o - - <<<"$json")
  name=${name#jdk-}
  report "JDK 17" "downloading Temurin $name from Adoptium..."
  download "$link" "$work/jdk.tar.gz"
  check_sha256 "$work/jdk.tar.gz" "$sum"
  mkdir -p "$work/jdk"
  tar -xzf "$work/jdk.tar.gz" -C "$work/jdk"
  dirs=("$work"/jdk/*/Contents/Home/bin/java)
  [[ ${#dirs[@]} -eq 1 && -x ${dirs[0]} ]] || die "Adoptium's tarball doesn't hold one JDK bundle"
  mkdir -p "$(dirname "$jdk")"
  mv "${dirs[0]%/Contents/Home/bin/java}" "$jdk"
  "$jdk_home/bin/java" -version >/dev/null 2>&1 || die "the new JDK doesn't run: $jdk_home/bin/java"
  report "JDK 17" "installed Temurin $name (SHA-256 checked) in $(tilde "$jdk")"
}

# --- Android SDK -----------------------------------------------------------------------------
sdkmanager=""
bootstrap() { # puts Google's classic sdkmanager in the temporary folder
  workdir
  report "Android SDK" "downloading Google's command-line tools 22.0 (156 MB) for sdkmanager..."
  download "$bootstrap_url" "$work/cmdline-tools.zip"
  check_sha256 "$work/cmdline-tools.zip" "$bootstrap_sha256"
  unzip -q "$work/cmdline-tools.zip" -d "$work/bootstrap"
  sdkmanager="$work/bootstrap/cmdline-tools/bin/sdkmanager"
  [[ -x $sdkmanager ]] || die "no sdkmanager in Google's command-line tools zip"
}

step_android() {
  local want=("${packages[@]}") missing=() p
  if ((with_emulator)); then want+=("${emulator_packages[@]}"); fi
  for p in "${want[@]}"; do installed "$p" || missing+=("$p"); done

  if licensed; then
    report "SDK licenses" "already done: accepted, in $(tilde "$sdk")/licenses"
  elif ((dry)); then
    if ((accept)); then
      report "SDK licenses" "would accept Google's Android SDK licenses (--accept-licenses)"
    else
      report "SDK licenses" "would show Google's Android SDK licenses and ask you to accept them"
    fi
  fi
  if ((${#missing[@]} == 0)); then
    report "Android SDK" "already done: ${#want[@]} packages in $(tilde "$sdk")"
    note "${want[*]}"
    if licensed; then return; fi
  elif ((dry)); then
    report "Android SDK" "would install into $(tilde "$sdk"), with Google's sdkmanager 22.0:"
    note "${missing[*]}"
  fi
  if ((dry)); then return; fi
  [[ -x $jdk_home/bin/java ]] || die "no JDK 17 for sdkmanager"
  if ! licensed && ((!accept)) && [[ ! -t 0 ]]; then
    die "Google's Android SDK licenses need accepting first: run this in Terminal to read" \
      "them and answer, or add --accept-licenses"
  fi

  bootstrap
  if ! licensed; then
    if ((accept)); then
      # sdkmanager asks once per license; yes answers them all.
      (yes || true) | JAVA_HOME=$jdk_home "$sdkmanager" --sdk_root="$sdk" --licenses >/dev/null
    else
      say ""
      say "Google's Android SDK comes with license agreements. sdkmanager shows them next: answer y"
      say "to review them, then y to accept each one (n stops here, and nothing is installed)."
      say ""
      JAVA_HOME=$jdk_home "$sdkmanager" --sdk_root="$sdk" --licenses
      say ""
    fi
    licensed || die "the Android SDK licenses weren't accepted, so nothing was installed"
    report "SDK licenses" "accepted Google's Android SDK licenses, in $(tilde "$sdk")/licenses"
  fi
  if ((${#missing[@]})); then
    report "Android SDK" "installing ${missing[*]}..."
    JAVA_HOME=$jdk_home "$sdkmanager" --sdk_root="$sdk" --install "${missing[@]}"
    for p in "${missing[@]}"; do installed "$p" || die "sdkmanager didn't install $p"; done
    report "Android SDK" "installed ${#missing[@]} packages in $(tilde "$sdk")"
  fi
}

step_emulator() {
  local avds="${ANDROID_AVD_HOME:-${ANDROID_USER_HOME:-$HOME/.android}/avd}" p have=1
  for p in "${emulator_packages[@]}"; do installed "$p" || have=0; done
  if ((have)) && [[ -f $avds/$avd.ini ]]; then
    report Emulator "already done: emulator, image android-36 arm64, AVD $avd"
  elif ((!with_emulator)); then
    report Emulator "skipped: --with-emulator adds the emulator, its arm64 image and AVD $avd"
  elif [[ -f $avds/$avd.ini ]]; then
    report Emulator "already done: AVD $avd"
  elif ((dry)); then
    report Emulator "would make AVD $avd: avdmanager create avd -k '$avd_image' -d pixel_7"
  else
    # It asks whether to make a custom hardware profile: no, Pixel 7's.
    if ! JAVA_HOME=$jdk_home "$sdk/cmdline-tools/latest/bin/avdmanager" create avd -n "$avd" \
      -k "$avd_image" -d pixel_7 <<<no >/dev/null || [[ ! -f $avds/$avd.ini ]]; then
      die "avdmanager couldn't make the AVD $avd (above)"
    fi
    report Emulator "made AVD $avd (Pixel 7, API 36); run it headless as ARCHITECTURE.md shows"
  fi
}

# --- Flutter's settings, packages and doctor -------------------------------------------------
step_flutter_config() {
  local list
  if [[ -z $flutter_root ]] || ((!flutter_ok)); then
    report "flutter config" "would run: flutter config --android-sdk $(tilde "$sdk") --jdk-dir $(tilde "$jdk_home")"
    return
  fi
  list=$(flutter config --list 2>/dev/null | sed 's/^[[:space:]]*//') || list=""
  if grep -qxF "android-sdk: $sdk" <<<"$list" && grep -qxF "jdk-dir: $jdk_home" <<<"$list"; then
    report "flutter config" "already done: android-sdk and jdk-dir are the two above"
  elif ((dry)); then
    report "flutter config" "would run: flutter config --android-sdk $(tilde "$sdk") --jdk-dir $(tilde "$jdk_home")"
  else
    flutter config --android-sdk "$sdk" --jdk-dir "$jdk_home" >/dev/null
    report "flutter config" "set android-sdk and jdk-dir to the two above"
  fi
}

step_pub_get() {
  local config=.dart_tool/package_config.json version=""
  if [[ -n $flutter_root ]]; then
    version=$(plutil -extract frameworkVersion raw -o - \
      "$flutter_root/bin/cache/flutter.version.json" 2>/dev/null) || version=""
  fi
  if [[ -f $config && ! pubspec.yaml -nt $config && ! pubspec.lock -nt $config &&
    -n $version && $(cat .dart_tool/version 2>/dev/null) == "$version" ]]; then
    report "flutter pub get" "already done: .dart_tool matches pubspec.lock"
  elif ((dry)) || [[ -z $flutter_root ]]; then
    report "flutter pub get" "would run it in $(tilde "$repo")"
  else
    flutter pub get >/dev/null
    report "flutter pub get" "fetched the packages pubspec.lock names"
  fi
}

step_doctor() {
  local out line
  if ((dry)) || [[ -z $flutter_root ]]; then
    report "flutter doctor" "would run it and show the summary"
    return
  fi
  out=$(flutter doctor 2>&1) || true
  report "flutter doctor" "summary (flutter doctor -v for details):"
  while IFS= read -r line; do
    case $line in
      '[!] Xcode'*) note "$line (fine: Tada builds no iOS or macOS app)" ;;
      '['*) note "$line" ;;
    esac
  done <<<"$out"
  if ! grep -q '^\[✓\] Android toolchain' <<<"$out"; then
    todo+=("flutter doctor: the Android toolchain isn't ready; see flutter doctor -v")
  fi
}

# --- Checks ----------------------------------------------------------------------------------
check_keystore() {
  local copy="$move_dir/debug.keystore"
  if [[ -f $keystore ]]; then
    if [[ -f $copy ]] && ! cmp -s "$keystore" "$copy"; then
      need "Signing key" "$(tilde "$keystore") differs from the one in $(tilde "$move_dir"): if a build made it, replace it: cp -p $(tilde "$copy") ~/.android/"
    elif [[ -f $copy ]]; then
      report "Signing key" "ok: $(tilde "$keystore"), the same as in $(tilde "$move_dir")"
    else
      report "Signing key" "ok: $(tilde "$keystore") (tool/release.sh checks every APK's key)"
    fi
    return
  fi
  if [[ -f $copy ]]; then
    need "Signing key" "before building any APK: mkdir -p ~/.android && cp -p $(tilde "$copy") ~/.android/"
  else
    need "Signing key" "before building any APK, copy debug.keystore from the $(basename "$move_dir") folder (the old Mac's ~/Downloads) to ~/.android/"
  fi
  note "It signed every Tada on the phone, and Android installs an update only if it has the"
  note "same key: an APK built without it gets a new key and won't install over the phone's"
  note "Tada (tool/release.sh refuses it). The first build would make that new key, so copy"
  note "this one first. This script never makes one."
}

check_firebase() {
  local copy="$move_dir/firebase_options.dart"
  if [[ -f $firebase_options ]]; then
    if [[ -f $copy ]] && ! cmp -s "$firebase_options" "$copy"; then
      report Firebase "ok: $(tilde "$firebase_options") (it differs from the copy in $(tilde "$move_dir"))"
    else
      report Firebase "ok: $(tilde "$firebase_options"), for sync with Google"
    fi
  elif [[ -f $copy ]]; then
    need Firebase "mkdir -p '$(tilde "$(dirname "$firebase_options")")' && cp -p $(tilde "$copy") '$(tilde "$firebase_options")'"
    note "Sync with Google needs the Firebase project's settings, which stay out of the"
    note "public repo: without them tool/apk.sh and tool/mac.sh build Tada without sync, and"
    note "tool/release.sh refuses to publish."
  else
    need Firebase "copy firebase_options.dart from the $(basename "$move_dir") folder (the old Mac's ~/Downloads) to $(tilde "$(dirname "$firebase_options")")/"
    note "Sync with Google needs it; without it tool/apk.sh and tool/mac.sh build Tada"
    note "without sync, and tool/release.sh refuses to publish."
  fi
}

check_git_email() {
  local email
  email=$(git -C "$repo" config user.email 2>/dev/null) || email=""
  if [[ $email == *@users.noreply.github.com ]]; then
    report "Git email" "ok: $email"
  else
    need "Git email" "git -C $(tilde "$repo") config user.email $noreply (this public repo's commits use the noreply address; tool/release.sh checks)"
  fi
}

github_up="" # can this Mac reach github.com? Asked once, when a GitHub check fails
reachable() {
  if [[ -z $github_up ]]; then
    github_up=0
    if curl -fsS --max-time 5 -o /dev/null https://github.com 2>/dev/null; then github_up=1; fi
  fi
  ((github_up))
}

check_gh() {
  local out
  if ! command -v gh >/dev/null; then
    need gh "brew install gh, then gh auth login (tool/release.sh makes the GitHub release with it)"
  elif ((dry)); then
    report gh "would check: gh auth status"
  elif out=$(gh auth status --hostname github.com 2>&1); then
    [[ $out =~ account\ ([^ ]+) ]] && out=" as ${BASH_REMATCH[1]}" || out=""
    report gh "ok: signed in to github.com$out"
  elif ! reachable; then
    need gh "couldn't reach github.com (offline?): run this again when it's back"
  else
    need gh "gh auth login (tool/release.sh makes the GitHub release with gh)"
  fi
}

check_ssh() {
  local out
  if ((dry)); then
    report "SSH to GitHub" "would check: ssh -T git@github.com"
    return
  fi
  out=$(ssh -T -o BatchMode=yes -o ConnectTimeout=10 git@github.com </dev/null 2>&1) || true
  if [[ $out =~ Hi\ ([^!]+)!.*successfully\ authenticated ]]; then
    report "SSH to GitHub" "ok: as ${BASH_REMATCH[1]}"
  elif ! reachable; then
    need "SSH to GitHub" "couldn't reach github.com (offline?): run this again when it's back"
  elif [[ $out == *"Host key verification failed"* ]]; then
    need "SSH to GitHub" "github.com's host key isn't known yet: run ssh -T git@github.com, check the fingerprint against GitHub's (docs.github.com, \"GitHub's SSH key fingerprints\") and answer yes"
  else
    need "SSH to GitHub" "no key GitHub accepts (tool/release.sh pushes over SSH): ssh-keygen -t ed25519, add ~/.ssh/id_ed25519.pub at https://github.com/settings/keys"
  fi
}

chrome="/Applications/Google Chrome.app"
check_chrome() {
  if [[ -d $chrome ]]; then
    report Chrome "ok: $chrome"
  else
    need Chrome "install Google Chrome in /Applications (https://www.google.com/chrome/): Tada.app and tool/dev.sh run in it"
  fi
}

# --- The Mac app -----------------------------------------------------------------------------
step_mac_app() {
  local served
  served=$(curl -fsS --max-time 2 http://127.0.0.1:4321/build.txt 2>/dev/null) || served=""
  if [[ -f $HOME/Library/LaunchAgents/local.tada.plist && -d $HOME/Applications/Tada.app &&
    $served == Tada* ]]; then
    report "Mac app" "already done: serving ${served%%, installed*} on 127.0.0.1:4321, and Tada.app"
    note "(tool/mac.sh updates it after a pull)"
  elif [[ ! -d $chrome ]]; then
    report "Mac app" "skipped until Chrome is there; then run tool/mac.sh"
  elif ((dry)); then
    report "Mac app" "would run: tool/mac.sh (web build, LaunchAgent on 127.0.0.1:4321, Tada.app)"
  else
    report "Mac app" "running tool/mac.sh..."
    if tool/mac.sh; then
      report "Mac app" "installed: open Tada.app, or http://127.0.0.1:4321/ in Chrome"
    else
      need "Mac app" "tool/mac.sh failed (above); fix that and run it again"
    fi
  fi
}

# --- Run -------------------------------------------------------------------------------------
main() {
  local arg item mode=""
  for arg in "$@"; do
    case $arg in
      --dry-run) dry=1 ;;
      --accept-licenses) accept=1 ;;
      --with-emulator) with_emulator=1 ;;
      -h | --help) sed -n '2,/^set -euo/{/^set -euo/d;s/^# \{0,1\}//;p;}' "$0"; exit 0 ;;
      *) echo "usage: tool/setup-mac.sh [--dry-run] [--accept-licenses] [--with-emulator]" >&2; exit 2 ;;
    esac
  done
  cd "$(dirname "$0")/.."
  repo=$PWD

  [[ $(uname) == Darwin ]] || die "this sets up a Mac"
  [[ $(uname -m) == arm64 ]] || die "this is for an Apple-silicon Mac (arm64), and this shell isn't one (Rosetta?)"
  ((EUID != 0)) || die "run it as yourself, not with sudo"

  if ((dry)); then mode=" (dry run: nothing changes)"; fi
  say "Setting up Tada's tools for $(id -un), from $(tilde "$repo")$mode"
  step_homebrew
  step_flutter
  step_gatekeeper
  step_analytics
  step_jdk
  step_android
  step_emulator
  step_flutter_config
  step_pub_get
  step_doctor
  check_keystore
  check_firebase
  check_git_email
  check_gh
  check_ssh
  check_chrome
  step_mac_app

  say ""
  if ((${#todo[@]})); then
    say "Still to do by hand:"
    for item in "${todo[@]}"; do say "  - $item"; done
    exit 1
  fi
  if ((dry)); then
    say "Dry run: nothing was changed."
  else
    say "All set: tool/dev.sh, tool/apk.sh and tool/release.sh are ready to run."
  fi
}

# Sourced (for testing a step on its own), it only defines the steps.
if [[ ${BASH_SOURCE[0]} == "$0" ]]; then main "$@"; fi
