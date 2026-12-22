#!/usr/bin/env bash
# oracle.sh -- one probe, written twice, compared byte for byte.
#
#   engine/rust/oracle/oracle.sh <name> [x86|arm|both] [args...]
#
# <name>.cpp prints every number of a C++ module with probe.hpp; examples/<name>.rs prints the same with
# oracle/probe.rs. Both write "label value-as-hex" lines, so a difference names its quantity. arm runs under qemu, with
# clang's fused a*b+c (PORTING.md). Arguments after the resources directory are passed to both.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; crate="$(cd "$here/.." && pwd)"; repo="$(cd "$crate/../.." && pwd)"
name="$1"; arch="${2:-both}"; shift $(( $# > 1 ? 2 : 1 ))
work="${SPK_ORACLE_DIR:-/tmp/spk-oracle}"; mkdir -p "$work"
res="$work/resources"
( flock 9
  if [[ ! -d "$res/profiles" ]]; then
    cp -R "$repo/engine/resources/." "$res.partial/" 2>/dev/null || { mkdir -p "$res.partial"; cp -R "$repo/engine/resources/." "$res.partial/"; }
    cp "$repo"/engine/resources_product/profiles/*.json "$res.partial/profiles/"
    cp "$repo/engine/resources_product/neutral_print_filters_colour.json" "$res.partial/"
    mv "$res.partial" "$res"
  fi ) 9> "$work/lock"
one() {
  local a="$1"; shift
  local cc=(clang++) run=() target=x86_64-unknown-linux-gnu
  if [[ $a == arm ]]; then cc=(clang++ --target=aarch64-linux-gnu); run=(qemu-aarch64 -L /usr/aarch64-linux-gnu); target=aarch64-unknown-linux-gnu
    export CARGO_TARGET_AARCH64_UNKNOWN_LINUX_GNU_LINKER=aarch64-linux-gnu-gcc; fi
  local src="$repo/engine/src" lib="$work/core-$a"
  ( flock 9
    if [[ ! -f "$lib/done" ]]; then
      mkdir -p "$lib"
      # only the C++ core: no GPU
      printf '%s\n' "$src"/core/*.cpp "$src"/pipeline/edge_raster.cpp | xargs -P 4 -I{} sh -c \
        "${cc[*]} -std=c++20 -O2 -w -I$src -I$src/core -I$repo/engine/include -I$repo/engine/third_party/stb -c {} -o $lib/\$(basename {} .cpp).o"
      touch "$lib/done"
    fi ) 9> "$work/lock-$a"
  "${cc[@]}" -std=c++20 -O2 -w -I"$here" -I"$src" -I"$src/core" -I"$repo/engine/include" -I"$repo/engine/third_party/stb" \
    "$here/$name.cpp" "$lib"/*.o -lpthread -o "$work/$name-$a-cpp"
  (cd "$crate" && cargo build -q --release --target "$target" --example "$name")
  local td="${CARGO_TARGET_DIR:-$crate/target}"
  "${run[@]}" "$work/$name-$a-cpp" "$res" "$@" > "$work/$name-$a-cpp.txt"
  "${run[@]}" "$td/$target/release/examples/$name" "$res" "$@" > "$work/$name-$a-rust.txt"
  if cmp -s "$work/$name-$a-cpp.txt" "$work/$name-$a-rust.txt"; then echo "$name $a: identical, $(wc -l < "$work/$name-$a-cpp.txt") lines"
  else echo "$name $a: DIFFERENT: $(diff "$work/$name-$a-cpp.txt" "$work/$name-$a-rust.txt" | grep -c '^<') of $(wc -l < "$work/$name-$a-cpp.txt") lines"
    diff "$work/$name-$a-cpp.txt" "$work/$name-$a-rust.txt" | head -20 || true; return 1; fi
}
bad=0
if [[ $arch != arm ]]; then one x86 "$@" || bad=1; fi
if [[ $arch != x86 ]]; then one arm "$@" || bad=1; fi
exit $bad
