#!/bin/bash
# export_overlap_check.sh -- an export batch whose files are written beside the next render (Sources/Engine/FileWrites.swift)
# writes the files a batch in line does, byte for byte, and how long each took (Sources/Mac/Export/MacExportOverlapCheck.swift).
#
#   tools/export_overlap_check.sh [--out DIR] [--app PATH]
#
# The RAWs are the fixtures' (tools/gate/fixtures.sh), copied: a develop writes a sidecar. The app is a copy under a
# scratch home (tools/check_app.sh). Seconds are printed, not graded. Silent for 600 s: killed and red.
set -euo pipefail
here=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
out="$here/build/export-overlap-check"; app="$here/build/DerivedData/Build/Products/Debug-maccatalyst/SpektraLab.app"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --out) out=$2; shift 2 ;;
    --app) app=$2; shift 2 ;;
    *) echo "unknown: $1"; exit 2 ;;
  esac
done
mkdir -p "$out"; out=$(CDPATH= cd -- "$out" && pwd)
[[ -x "$app/Contents/MacOS/SpektraLab" ]] || { echo "no app at $app (build Debug first)"; exit 2; }
source "$here/tools/check_app.sh"; check_app_isolate "$app"
source "$here/tools/gate/fixtures.sh"
home=$(mktemp -d "${TMPDIR:-/tmp}/export-overlap-home.XXXXXX"); suite="spk.export-overlap-check.$(basename "$home")"; pid=""
cleanup() {
  [[ -n "$pid" ]] && kill "$pid" 2> /dev/null || true
  defaults delete "$suite" > /dev/null 2>&1 || true
  rm -f "$HOME/Library/Preferences/$suite.plist"; rm -rf "$home"
  check_app_cleanup
}
trap cleanup EXIT INT TERM
mkdir -p "$home/in"
n=0
while IFS= read -r raw; do cp "$raw" "$home/in/"; n=$((n + 1)); [[ $n -lt 4 ]] || break; done < <(spk_raws)
[[ $n -ge 2 ]] || { echo "export-overlap-check: FAIL two RAWs are needed; $n in $(spk_raw_folder)"; exit 2; }
log="$out/run.log"
CFFIXED_USER_HOME="$home" "$bin" --library real --defaults-suite "$suite" --import "$home/in" \
  --export-overlap-check "$out" --export-overlap-pictures "$n" > "$log" 2>&1 &
pid=$!
size=0; quiet=0
while kill -0 "$pid" 2> /dev/null; do
  sleep 1
  now=$(wc -c < "$log")
  if [[ $now -ne $size ]]; then size=$now; quiet=0; else quiet=$((quiet + 1)); fi
  if [[ $quiet -ge 600 ]]; then echo "export-overlap-check: FAIL silent for 600 s: killed"; kill "$pid" 2> /dev/null || true; fi
done
code=0; wait "$pid" || code=$?
pid=""
grep "^export-overlap-check:" "$log" || { echo "export-overlap-check: FAIL it left without an answer"; code=1; }
exit $code
