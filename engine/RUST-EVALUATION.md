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

Medians, 4-core Xeon 2.3 GHz, clang 18, three interleaved rounds:

| | C++ before | C++ now | Rust |
|---|---:|---:|---:|
| Spectral upsampling table | 29-47 ms | 4.9-5.6 ms | 5.6-6.5 ms |
| CAM16 table, when it is not read from its file | 44 ms | 36-40 ms | 36-37 ms |

- **Same picture.** On x86-64, the tables of 121 films are byte-identical across all three.
- **On arm64 that took extra work.** clang fuses `a * b + c` into one rounding there and Rust does not.
  A plain port differed in 452,959 of 4.85 million doubles (up to 1.4e-11 relative; none after rounding to
  the float32 the GPU gets). Writing each `mul_add` where clang would fuse made it byte-identical, over
  six films under qemu with glibc. The compiler does not keep the two in step: any later edit can part them.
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

## Not measured

No Mac timing yet, and no Metal render of this change. The C++ change was checked by nine whole renders on
Vulkan/lavapipe, byte-identical before and after, because it touches only the tables that both backends share.
