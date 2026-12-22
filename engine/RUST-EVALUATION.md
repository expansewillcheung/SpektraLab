# Moving the engine from C++ to Rust: evaluated 2026-12-22

**Decision: the engine stays C++.** The two heaviest host-side tables were ported to Rust and gave the
same bytes, at the same speed as C++ given the same algorithm. The speed that the trial found came from
the algorithm, so that part was applied to the C++.

## Where the time goes

Every pixel is computed by the Metal kernels, which stay Metal either way. The C++ builds tables when a
film is opened, encodes GPU work, and parses JSON. Another language for it cannot make a render faster.

## What the trial measured

Ported: `build_tc_lut` (`hanatos.cpp`) and the CAM16 C_max table (`cam16.cpp`), about 250 lines of Rust
behind a C ABI. The code, the harness and its script are in commit `a62c9ec`, directory `engine/rust-trial/`.

Medians of three interleaved rounds, on a virtual Apple M1 (GitHub `macos-15`, Xcode 26) and on a 4-core
Xeon 2.3 GHz (clang 18). The virtual Mac is shared and noisy; read factors, not milliseconds.

| | C++ before | C++ now | Rust |
|---|---:|---:|---:|
| Spectral upsampling table, M1 | 29-32 ms | 8.7-9.5 ms | 6.7-8.1 ms |
| the same, Xeon | 29-47 ms | 4.9-5.6 ms | 5.6-6.5 ms |
| CAM16 table computed, M1 | 64-70 ms | 69-72 ms | 59-86 ms |
| the same, Xeon | 44 ms | 36-40 ms | 36-37 ms |

The CAM16 table is read from its file on Apple silicon (0.7 ms), so its row does not count there. Rust was
1-3 ms ahead on the M1 for the first table, once per film, and level on the Xeon.

- **Same picture.** The tables of 121 films are byte-identical across all three, on x86-64 and on the M1.
- **On arm64 that took extra work.** clang fuses `a * b + c` into one rounding there and Rust does not.
  A plain port differed in 452,959 of 4.85 million doubles (up to 1.4e-11 relative; none after rounding to
  the float32 the GPU gets). Writing each `mul_add` where clang would fuse made it byte-identical, over
  six films under qemu with glibc, then all 121 on the M1. The compiler does not keep the two in step: any later edit can part them.
- **A link trap.** On Linux the Rust static library brings its own `cbrt`, which replaced glibc's for the
  C++ as well and moved the last bits of the paper-gamut table. A shared library avoids it. The Mac
  Catalyst standard library defines no such symbol.

## What a full move would cost

- About 25,000 lines: 8,600 in `src/core`, 13,700 in `src/pipeline`, 2,900 in `src/gpu`. Pipeline and
  GPU code can only be proven on a Mac's GPU, against the parity harnesses.
- metal-cpp would be replaced by Rust bindings, and its explicit buffer ownership (traps 18 and 19) redone.
- Rust would join every build: both Catalyst architectures, Linux, MSVC and MinGW.

## What Rust would have given: memory safety

This is the real argument for it. Fuzzing the two parsers with AddressSanitizer found one out-of-bounds
read, in the resource blob reader, which only a damaged app bundle could reach. It is fixed, with a test
(`tests/blob_checks.cpp`). The JSON parser ran 1.1 million inputs without a finding. RAW files, the input
from outside, are decoded by Apple, or by LibRaw in a separate process.

Worth another look if the engine gains a new, self-contained parser of files from outside.

## The C++ change on a Mac

On the M1's Metal, 13 parameter sets at 682x512, four renders each, are byte-identical between this engine
and the one before PR 7, and between it and `9eb06d8`, before PR 1's blur kernel as well. On lavapipe, nine
whole renders are. Other tables that changed, on the M1: negative hue 9-10 ms to 7 ms; the Portra 400 /
Portra Endura calibration on a rebuild 8-9 ms to 0.3 ms.

Not measured: an M4, frames of camera size, and the time from click to picture in the app.
