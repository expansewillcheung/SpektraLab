#!/usr/bin/env bash
# The engine's setup tables three ways: C++ at <old ref>, C++ here, and Rust.
#   engine/rust-trial/run.sh <old ref> <work dir>
# Compares every table byte for byte, then times the heavy ones, interleaved.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; repo="$(cd "$here/../.." && pwd)"
old="$1"; w="$2"; rm -rf "$w"; mkdir -p "$w"/{old,rs,res}
git -C "$repo" archive "$old" engine/src/core | tar -x -C "$w/old" --strip-components=3
cp -R "$repo/engine/src/core" "$w/rs/core"; python3 "$here/shim.py" "$w/rs/core"
cp -R "$repo/engine/resources/." "$w/res/"; cp "$repo"/engine/resources_product/profiles/*.json "$w/res/profiles/"
cp "$repo/engine/resources_product/neutral_print_filters_colour.json" "$w/res/"
features=(); [[ "$(uname -m)" == x86_64 ]] || features=(--features fused)
cargo build --release --manifest-path "$here/Cargo.toml" --target-dir "$w/cargo" ${features[@]+"${features[@]}"}
if [[ "$(uname -s)" == Darwin ]]; then lib=("$w/cargo/release/libspk_setup.a")
else lib=("$w/cargo/release/libspk_setup.so" "-Wl,-rpath,$w/cargo/release"); fi   # the archive would replace glibc's cbrt
cc=(clang++ -std=c++20 -O2 -w)
for t in tables bench; do
  "${cc[@]}" -I"$w/old" "$here/$t.cpp" "$w"/old/*.cpp -lpthread -o "$w/$t-old" &
  "${cc[@]}" -I"$repo/engine/src/core" "$here/$t.cpp" "$repo"/engine/src/core/*.cpp -lpthread -o "$w/$t-new" &
  "${cc[@]}" -I"$w/rs/core" "$here/$t.cpp" "$w"/rs/core/*.cpp "${lib[@]}" -lpthread -o "$w/$t-rust" &
  wait
done
uname -a; "${cc[0]}" --version | head -1
for k in old new rust; do "$w/tables-$k" "$w/res" "$w/$k.bin"; done
bad=0
for k in new rust; do if cmp "$w/old.bin" "$w/$k.bin"; then echo "$k: every byte is old's"; else bad=1; fi; done
for i in 1 2 3; do for k in old new rust; do echo "-- $k"; "$w/bench-$k" "$w/res"; done; done
exit $bad
