# The engine in Rust: how it is ported, and held to the C++

The C++ in `engine/src` is the reference until this crate replaces it. The target is the **same bytes**: every
table, every GPU constant, every pixel, every JSON reply and every error message. The Metal and GLSL kernels do
not change. The skeleton gave every module its types and signatures first, so that modules could be ported side
by side; a signature may change when it has to, but its other users change with it.

## Rules

1. **Translate, do not redesign.** Same algorithm, same order of operations, same constants, same messages. No new
   features, no "improvements" to the maths. A bug found in the C++ is kept and reported, unless it is a memory or
   thread fault, which the Rust must not have.
2. **`unsafe` only where `lib.rs` says.** Other modules carry `#![forbid(unsafe_code)]`. Every `unsafe` block says
   why it is sound.
3. **No panics on input.** What can fail on data returns `Err`. Index arithmetic that C++ lets wrap (`uint32_t`,
   hashes, random generators) uses `wrapping_*`; signed-to-unsigned casts are checked by eye.
4. **Floating point:**
   - libm goes through `core::cm` (`cm::pow`, `cm::exp`, ...), never `f64::powf` and friends. `sqrt`, `abs`,
     `floor`, `ceil`, `round` (away from zero, as `std::round`) are exact and may be methods.
   - `std::pow(x, 2.0)` with a **literal** 2 is `x * x`. A literal 0.5 is `cm::pow(x, 0.5)`.
   - `a * b + c` **inside one C++ expression** is `cm::ma(a, b, c)` (`maf` for float): clang fuses it on arm64, and
     Rust never does by itself. The rule is clang's -ffp-contract=on: for `x + y` it looks for a multiplication on
     the left first, then on the right. So `a*b + c*d` is `ma(a, b, c * d)`; `a*b + c*d + e*f` is
     `ma(e, f, ma(a, b, c * d))`; `a*b - c` is `ma(a, b, -c)`; `c - a*b` is `ma(-a, b, c)`; `a*b - c*d` is
     `ma(a, b, -(c * d))`; `s += a * b` is `s = ma(a, b, s)`. A product stored in a variable first, or returned by
     a function (inlined or not), is **not** fused. Parentheses do not stop it. `a * (b + c * d)` fuses the inner sum.
     Constant expressions the compiler folds in C++ (`constexpr`, literals only) are not fused.
   - `float` stays `f32`; follow C++'s promotions (`float * double` is computed in double).
   - `std::max(a, b)` is `if a < b { b } else { a }` and `std::min(a, b)` is `if b < a { b } else { a }`, which differ
     from `f64::max` on NaN and signed zero: write what matters there. `std::fmax` is `f64::max`.
   - `float(x)` / `int(x)` / `uint32_t(x)` are `as`. `std::lround` is `x.round() as i64`.
   - `snprintf("%.17g")` is `cfmt::g(x, 17)`; `%.3f` is `cfmt::fixed(x, 3)`; `std::to_string(double)` is `cfmt::fixed(x, 6)`.
5. **Order.** `std::map` is `BTreeMap`; where C++ iterates an `unordered_map` the order must not matter, and if it
   does, say so.
6. **Comments.** Keep a short note where the C++ explains something a reader needs (why, not what); leave its
   history out, the C++ stays in git. Match the density of the skeleton.
7. **Names** are the C++ ones, without the trailing `_` and the `k`.

## Checking a module

`oracle/oracle.sh <name> [x86|arm|both]` compiles `oracle/<name>.cpp` against the C++ core and
`examples/<name>.rs` against this crate, runs both, and compares their output byte for byte: on x86-64, and on
arm64 under qemu, which is where fused multiplications show. `oracle/cmath.*` is the smallest example.
Cover every function and every branch that data can reach: all shipped films and papers where it is cheap, and odd
inputs (NaN, empty, out of range, malformed JSON).

GPU code runs on Linux through Mesa's lavapipe. The C++ engine to compare with is
`build/linux/engine/spektralab_engine.so` (`engine/build-linux.sh`), its resources `build/linux/engine/resources`.
Apple code is type-checked here with `cargo check --target aarch64-apple-darwin` and run on a Mac runner.
