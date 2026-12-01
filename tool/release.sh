#!/usr/bin/env bash
# Publishes a new version of Tada for Android. Phones see it at their next daily check (or
# at once from ⋮ > Check for updates) and install it with one tap.
#
#   tool/release.sh "What's new, in a sentence or two"
#   DRY_RUN=1 tool/release.sh "..."   bump and build in the release worktree only: no merge,
#                                      tag, push or release
#
# From any checkout of this repo, it:
#   1. checks: ~/ws/tada on main and clean, main not behind origin/main, commits made with
#      the GitHub noreply address, gh signed in, the next tag free, and the Firebase settings
#      that sync needs (~/Library/Application Support/Tada/firebase/firebase_options.dart,
#      which apk.sh and mac.sh copy in): a phone signed in to sync must never get a build
#      without them
#   2. bumps pubspec.yaml's version, patch +1 and build +1 (0.1.2+3 -> 0.1.3+4), committed as
#      "Version 0.1.3+4" in the release worktree (~/ws/tada-worktrees/release, branch
#      release, reset to main every time), so ~/ws/tada itself is never edited
#   3. builds the APK there with tool/apk.sh, and checks its versionName and versionCode and
#      that it's signed with Tada's key (the one every installed Tada has)
#   4. merges the bump into main (fast-forward), tags it v0.1.3, pushes main and the tag to
#      origin (github.com/ranjit-parva/tada)
#   5. makes the GitHub release "Tada 0.1.3" with the notes and the APK, named
#      tada-0.1.3-build4.apk (the updater reads the build number from that name)
#   6. checks that GitHub's latest release is this one and that its APK downloads intact
#   7. updates the Mac app with tool/mac.sh
#
# The flow, the signing key and how to roll back: ARCHITECTURE.md, Releases and updates.
set -euo pipefail

notes=${1:-}
if [[ -z ${notes// /} ]]; then
  echo "usage: tool/release.sh \"<what's new>\"" >&2
  exit 2
fi

slug=${RELEASE_REPO:-ranjit-parva/tada}
# SHA-256 of the certificate of ~/.android/debug.keystore, which signed every Tada so far.
# Android installs an update only over an app signed with the same key.
cert=b57e94779bbebd2a3dceda98f76f4854eabaa051966d283291a2fd5bfec3aa2f

here=$(cd "$(dirname "$0")/.." && pwd)
main=$(dirname "$(git -C "$here" rev-parse --path-format=absolute --git-common-dir)")
wt=${RELEASE_WORKTREE:-"$main-worktrees/release"}
apk_dir=${APK_DIR:-"$HOME/Library/Application Support/Tada/apk"}
export ANDROID_HOME=${ANDROID_HOME:-"$HOME/Library/Android/sdk"}
# apksigner runs `java`: use the JDK the APK builds use, never the macOS stub (which would
# open an "install Java" dialog).
export JAVA_HOME=${JAVA_HOME:-"$HOME/Library/Java/JavaVirtualMachines/temurin-17.jdk/Contents/Home"}
export PATH="$JAVA_HOME/bin:$PATH"
build_tools="$ANDROID_HOME/build-tools/$(ls "$ANDROID_HOME/build-tools" | tail -1)"

say() { printf 'release: %s\n' "$*"; }
die() { printf 'release: %s\n' "$*" >&2; exit 1; }

# 1. Checks.
[[ $(git -C "$main" symbolic-ref --short HEAD) == main ]] || die "$main isn't on main"
[[ -z $(git -C "$main" status --porcelain --untracked-files=no) ]] ||
  die "$main has uncommitted changes"
email=$(git -C "$main" config user.email || true)
[[ $email == *@users.noreply.github.com ]] ||
  die "commits would carry '$email'; this public repo uses the GitHub noreply address" \
    "(ARCHITECTURE.md, Working in this repo)"
[[ -x $build_tools/apksigner && -x $build_tools/aapt2 ]] || die "no apksigner or aapt2 in $build_tools"
firebase_options=${FIREBASE_OPTIONS:-"$HOME/Library/Application Support/Tada/firebase/firebase_options.dart"}
[[ -f $firebase_options ]] ||
  die "no $firebase_options: without it the release would have no sync with Google, and a" \
    "phone signed in to sync would fall back to its old copy (ARCHITECTURE.md, Sync)"
grep -q "^const String? googleServerClientId = '" "$firebase_options" ||
  die "$firebase_options has no googleServerClientId, so phones couldn't sign in: switch on" \
    "Google sign-in in the Firebase console, then run tool/firebase_options.py again"
if [[ -z ${DRY_RUN:-} ]]; then
  git -C "$main" remote get-url origin >/dev/null 2>&1 || die "$main has no origin remote"
  gh repo view "$slug" --json name >/dev/null || die "gh can't see $slug (gh auth status?)"
  git -C "$main" fetch --quiet origin
  git -C "$main" merge-base --is-ancestor origin/main main ||
    die "origin/main has commits that main doesn't; merge them into main first"
fi

current=$(sed -n 's/^version: *//p' "$main/pubspec.yaml")
[[ $current =~ ^([0-9]+)\.([0-9]+)\.([0-9]+)\+([0-9]+)$ ]] ||
  die "can't read pubspec.yaml's version '$current' (want x.y.z+n)"
name="${BASH_REMATCH[1]}.${BASH_REMATCH[2]}.$((BASH_REMATCH[3] + 1))"
build=$((BASH_REMATCH[4] + 1))
tag="v$name"
if git -C "$main" rev-parse -q --verify "refs/tags/$tag" >/dev/null; then
  die "tag $tag exists already"
fi
if [[ -z ${DRY_RUN:-} ]] &&
  git -C "$main" ls-remote --exit-code --tags origin "refs/tags/$tag" >/dev/null 2>&1; then
  die "origin has tag $tag already"
fi
say "$current -> $name+$build"

# 2. The bump, committed in the release worktree.
if [[ -d $wt ]]; then
  [[ -z $(git -C "$wt" status --porcelain --untracked-files=no) ]] ||
    die "$wt has uncommitted changes"
  git -C "$wt" checkout --quiet -B release main
else
  git -C "$main" worktree add --quiet -B release "$wt" main
fi
sed -i '' -E "s/^version: .*/version: $name+$build/" "$wt/pubspec.yaml"
grep -q "^version: $name+$build\$" "$wt/pubspec.yaml" || die "couldn't bump $wt/pubspec.yaml"
git -C "$wt" commit --quiet -m "Version $name+$build" -- pubspec.yaml

# 3. The APK, built and checked.
(cd "$wt" && tool/apk.sh)
apk="$apk_dir/tada-$name-$(git -C "$wt" rev-parse --short HEAD).apk"
[[ -f $apk ]] || die "no $apk after the build"
# The first line only, without `| head -1`, which kills aapt2 with SIGPIPE under pipefail.
badging=$("$build_tools/aapt2" dump badging "$apk")
badging=${badging%%$'\n'*}
[[ $badging == *"versionCode='$build'"* && $badging == *"versionName='$name'"* ]] ||
  die "the APK isn't $name+$build: $badging"
signer=$("$build_tools/apksigner" verify --print-certs "$apk" |
  sed -n 's/^Signer #1 certificate SHA-256 digest: //p')
[[ $signer == "$cert" ]] ||
  die "the APK is signed with certificate $signer, not Tada's $cert, so phones couldn't" \
    "install it over Tada (ARCHITECTURE.md, Releases and updates)"
mkdir -p "$apk_dir/release"
asset="$apk_dir/release/tada-$name-build$build.apk"
cp "$apk" "$asset"
say "built $asset"

if [[ -n ${DRY_RUN:-} ]]; then
  say "dry run: stopping before the merge; would tag $tag, push and release it"
  exit 0
fi

# 4. Merge, tag, push.
git -C "$main" merge --quiet --ff-only release
git -C "$main" tag -a "$tag" -m "Tada $name"
git -C "$main" push --quiet --atomic origin main "refs/tags/$tag"
say "pushed main and $tag"

# 5. The release. From here on main and the tag are on GitHub: if something fails, finish
# by hand rather than running this again (that would bump once more).
trap 'say "stopped after pushing $tag. Finish by hand:" >&2
  printf "  gh release create %s %q --repo %s --title %q --notes %q --verify-tag\n" \
    "$tag" "$asset" "$slug" "Tada $name" "$notes" >&2' ERR
gh release create "$tag" "$asset" --repo "$slug" --title "Tada $name" --notes "$notes" \
  --verify-tag >/dev/null

# 6. What phones see: the latest release (the endpoint Tada asks, here through gh, so the
# unauthenticated 60-an-hour quota this network shares can't fail a release), and its APK.
latest=""
for _ in 1 2 3 4 5 6; do
  latest=$(gh api "repos/$slug/releases/latest" --jq '[.tag_name,
    (first(.assets[] | select(.name | endswith(".apk"))) | .browser_download_url, .size)]
    | map(tostring) | join(" ")' 2>/dev/null) || latest=""
  [[ ${latest%% *} == "$tag" ]] && break
  sleep 5
done
read -r latest_tag url size <<<"${latest:-- - 0}"
[[ $latest_tag == "$tag" ]] || die "GitHub's latest release is '$latest_tag', not $tag"
local_size=$(stat -f %z "$asset")
[[ $size == "$local_size" ]] || die "GitHub has $size bytes for the APK, not $local_size"
status=$(curl -sIL "$url" | awk '/^HTTP/ { code = $2 } END { print code }')
[[ $status == 200 ]] || die "$url answers HTTP $status"
got=$(curl -fsSL "$url" | shasum -a 256 | cut -d' ' -f1)
[[ $got == "$(shasum -a 256 "$asset" | cut -d' ' -f1)" ]] || die "the APK from $url differs"
say "the APK downloads intact from $url"
trap - ERR

# 7. The Mac app.
(cd "$main" && tool/mac.sh)
say "done: Tada $name ($build) is out: https://github.com/$slug/releases/tag/$tag"
