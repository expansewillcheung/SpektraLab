#!/bin/bash
# auto_analyzer_selftest.sh -- Auto's measuring and its changes of an edit, on this Mac (tools/auto_analyzer_selftest.swift).
#
#   tools/auto_analyzer_selftest.sh [PICTURE ...]
#
# With no picture: the repository's own RAW files and its one JPEG.
set -euo pipefail
here=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
src="$here/Sources"
out="$here/build/tools"
mkdir -p "$out"
files=(Model/Format.swift Model/Localization.swift Model/FeatureFlags.swift Model/FilmParams.swift Model/FrameEdit.swift Model/LocalLayers.swift Model/Watermark.swift
       Model/Adjustments.swift Model/CurveMath.swift Model/Geometry.swift Model/FilmEdge.swift Model/LensEdge.swift Model/Stock.swift
       Model/HalfFramePair.swift Model/DoubleExposure.swift Engine/HostCut.swift Engine/PiecePlacer.swift
       Engine/RawExposure.swift Engine/LibRawDecode.swift Engine/NeutralPick.swift
       Engine/LensProfile.swift Engine/LensProfileReader.swift Engine/LensCorrection.swift Engine/LensResolver.swift Engine/RawBlack.swift Engine/LCPReader.swift Services/LensDatabase.swift
       Mac/Auto/AutoRules.swift Mac/Auto/AutoAnalyzer.swift Mac/Auto/AutoSuggestion.swift)
sources=()
for f in "${files[@]}"; do sources+=("$src/$f"); done
swiftc -O -parse-as-library "${sources[@]}" "$here/tools/selftest_theme_shim.swift" "$here/tools/auto_analyzer_selftest.swift" -o "$out/auto_analyzer_selftest" \
  2> "$out/auto_analyzer_selftest.build.log" || { grep -E "error" "$out/auto_analyzer_selftest.build.log" | head -40; exit 1; }
if [ $# -eq 0 ]; then
  set -- "$here"/../../curated_RAW_test/*.NEF "$here"/../../curated_RAW_test/*.DNG "$here"/../../curated_RAW_test/*.ORF "$here/SampleSources/scene_raw_srgb.jpg"
fi
"$out/auto_analyzer_selftest" "$here/Resources/AutoTone.mlpackage" "$@"
