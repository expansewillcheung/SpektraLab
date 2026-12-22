#!/bin/bash
# raw9_decode_check.sh -- Settings' Apple RAW 9: the app's decode (Engine/RawExposure.swift) by RAW 9 against the same
# decode by the version Core Image opens the file with, over curated_RAW_test/ or the folder given. The bars are in
# tools/raw9_decode_check.swift. On a system without RAW 9 (a virtual machine
# has no Neural Engine, so no CI runner) it says so and passes.
#
#   tools/raw9_decode_check.sh [samples folder]
set -euo pipefail
here=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
src="$here/Sources"
out="$here/build/raw9-decode-check"
mkdir -p "$out"
files=(Model/Format.swift Model/Localization.swift Model/FeatureFlags.swift Model/FilmParams.swift Model/FrameEdit.swift Model/LocalLayers.swift Model/Watermark.swift
       Model/Adjustments.swift Model/CurveMath.swift Model/Geometry.swift Model/FilmEdge.swift Model/LensEdge.swift Model/ExportRecipe.swift
       Model/SettingsClipboard.swift Model/Stock.swift Scheduler/DevicePolicy.swift Features/Develop/DevelopLayout.swift
       Engine/SceneLatitude.swift Engine/ScenePlacement.swift Model/HalfFramePair.swift Engine/PrintLayers.swift
       Engine/RawExposure.swift Engine/LibRawDecode.swift Engine/NeutralPick.swift
       Engine/DigitalDecode.swift Engine/LensProfile.swift Engine/LensProfileReader.swift Engine/LensCorrection.swift
       Engine/LCPReader.swift Services/LensDatabase.swift Engine/LensResolver.swift Engine/RawBlack.swift)
sources=()
for file in "${files[@]}"; do sources+=("$src/$file"); done
swiftc -O -parse-as-library "${sources[@]}" "$here/tools/raw9_decode_check.swift" -lsqlite3 -o "$out/raw9_decode_check" \
  2> "$out/build.log" || { grep -E "error" "$out/build.log" | head -30; exit 1; }
source "$here/tools/gate/fixtures.sh"
samples="${1:-$(spk_raw_folder)}"
"$out/raw9_decode_check" "$samples" | tee "$out/raw9-decode-check.md"
exit "${PIPESTATUS[0]}"
