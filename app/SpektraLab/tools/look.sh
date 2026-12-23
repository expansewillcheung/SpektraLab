#!/bin/bash
# look.sh -- a built app's pages as pictures: the tour (App/Tour.swift) and a few launches of their own.
#
#   tools/look.sh APP OUT
#
# Any build does, Release too. It runs a copy with a bundle identifier of its own under a scratch home
# (tools/check_app.sh), on the demo library. For setting two builds side by side: run it on each. Exit 0 when the
# tour came to its end.
set -uo pipefail
here=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
[[ $# == 2 && -d "$1" ]] || { echo "usage: look.sh APP OUT"; exit 2; }
mkdir -p "$2"; out=$(cd "$2" && pwd); given=$1
source "$here/tools/check_app.sh"; check_app_isolate "$given" || exit 2
bin="$app/Contents/MacOS/$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$app/Contents/Info.plist")"
home=$(mktemp -d "${TMPDIR:-/tmp}/spk-look.XXXXXX"); mkdir -p "$home/Library/Preferences"

# launch SECONDS NAME ARGS...: ended after SECONDS if it has not left by itself; its exit code, 143 when ended.
launch() {
  local seconds=$1 name=$2; shift 2
  CFFIXED_USER_HOME="$home" "$bin" "$@" > "$out/$name.log" 2>&1 &
  local pid=$! t=0
  while kill -0 $pid 2>/dev/null && (( t < seconds )); do sleep 1; t=$((t + 1)); done
  kill $pid 2>/dev/null; wait $pid 2>/dev/null; local code=$?
  echo "$name: exit $code after ${t}s"; return $code
}

launch 240 tour --demo home --tour "$out/tour"; toured=$?
grep -hE '^tour' "$out/tour.log" || true
# One launch a page, at rest: the first capture comes 4 s in.
launch 9 library --demo home --capture-window "$out/library"
launch 14 develop --demo home --develop --capture-window "$out/develop"
launch 9 settings --demo home --settings --capture-window "$out/settings"
defaults write "$check_bundle_id" ui.appearance light
launch 9 library-light --demo home --capture-window "$out/library-light"
launch 14 develop-light --demo home --develop --capture-window "$out/develop-light"
defaults delete "$check_bundle_id" ui.appearance
launch 9 library-zh --demo home --capture-window "$out/library-zh" -AppleLanguages '(zh-Hans)'
# A folder of real pictures: the grid, its cells, the sidebar's tree.
if [ -d "$here/../../curated_RAW_test" ]; then
  cp -R "$here/../../curated_RAW_test" "$home/Pictures-look"
  launch 14 folder --open-catalog "$home/Pictures-look" --capture-window "$out/folder"
fi
rm -rf "$home"
exit $toured
