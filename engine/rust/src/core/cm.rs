//! The C library's maths, called so that this engine rounds as the C++ one does.
//!
//! * On Linux and Windows the functions are the platform's libm, called as external functions: through
//!   Rust's own methods LLVM may turn `pow(10, x)` into `exp10(x)`, which the C++ build (errno is on
//!   there) never did. On Apple the C++ build has that rewrite, so there Rust's methods are the match.
//! * `ma(a, b, c)` is `a * b + c` with one rounding on arm64 and two elsewhere, which is what clang
//!   makes of `a * b + c` inside one C++ expression (-ffp-contract=on). See PORTING.md.

/// `a * b + c`, as clang compiles it for this target.
#[inline(always)]
pub fn ma(a: f64, b: f64, c: f64) -> f64 { if cfg!(target_arch = "aarch64") { a.mul_add(b, c) } else { a * b + c } }
#[inline(always)]
pub fn maf(a: f32, b: f32, c: f32) -> f32 { if cfg!(target_arch = "aarch64") { a.mul_add(b, c) } else { a * b + c } }

macro_rules! libm {
    ($($name:ident $sym:literal / $namef:ident $symf:literal = $method:ident ( $($arg:ident),* ) ;)*) => {
        #[cfg(not(target_vendor = "apple"))]
        mod c {
            unsafe extern "C" { $( #[link_name = $sym] pub fn $name($($arg: f64),*) -> f64; #[link_name = $symf] pub fn $namef($($arg: f32),*) -> f32; )* }
        }
        $(
            #[inline]
            pub fn $name($($arg: f64),*) -> f64 {
                #[cfg(not(target_vendor = "apple"))]
                // SAFETY: a libm function of plain numbers.
                unsafe { c::$name($($arg),*) }
                #[cfg(target_vendor = "apple")]
                { f64::$method($($arg),*) }
            }
            #[inline]
            pub fn $namef($($arg: f32),*) -> f32 {
                #[cfg(not(target_vendor = "apple"))]
                // SAFETY: as above.
                unsafe { c::$namef($($arg),*) }
                #[cfg(target_vendor = "apple")]
                { f32::$method($($arg),*) }
            }
        )*
    };
}
libm! {
    exp "exp" / expf "expf" = exp(x);
    exp2 "exp2" / exp2f "exp2f" = exp2(x);
    expm1 "expm1" / expm1f "expm1f" = exp_m1(x);
    log "log" / logf "logf" = ln(x);
    log2 "log2" / log2f "log2f" = log2(x);
    log10 "log10" / log10f "log10f" = log10(x);
    log1p "log1p" / log1pf "log1pf" = ln_1p(x);
    sin "sin" / sinf "sinf" = sin(x);
    cos "cos" / cosf "cosf" = cos(x);
    tan "tan" / tanf "tanf" = tan(x);
    asin "asin" / asinf "asinf" = asin(x);
    acos "acos" / acosf "acosf" = acos(x);
    atan2 "atan2" / atan2f "atan2f" = atan2(y, x);
    hypot "hypot" / hypotf "hypotf" = hypot(x, y);
    libm_pow "pow" / libm_powf "powf" = powf(x, y);
}
/// `std::pow`. Where the C++ exponent is a literal 2, write `x * x`: compilers make that of it, and libm's
/// `pow(x, 2)` does not always round the same.
#[inline(always)]
pub fn pow(x: f64, y: f64) -> f64 { libm_pow(x, y) }
#[inline(always)]
pub fn powf(x: f32, y: f32) -> f32 { libm_powf(x, y) }

mod plain {
    unsafe extern "C" { pub fn erf(x: f64) -> f64; pub fn erfc(x: f64) -> f64; }
}
// SAFETY (both): libm functions of plain numbers.
#[inline]
pub fn erf(x: f64) -> f64 { unsafe { plain::erf(x) } }
#[inline]
pub fn erfc(x: f64) -> f64 { unsafe { plain::erfc(x) } }

/// glibc's `cbrt`. Rust's static library brings one of its own, which would be linked in its place (and
/// rounds differently), so on glibc the function is looked up in libm itself.
#[cfg(all(target_os = "linux", target_env = "gnu"))]
pub fn cbrt(x: f64) -> f64 {
    static F: std::sync::OnceLock<extern "C" fn(f64) -> f64> = std::sync::OnceLock::new();
    F.get_or_init(|| {
        // SAFETY: libm.so.6 is glibc's own and is never closed; its `cbrt` has this type.
        unsafe {
            let lib = libc::dlopen(c"libm.so.6".as_ptr(), libc::RTLD_NOW);
            let sym = if lib.is_null() { lib } else { libc::dlsym(lib, c"cbrt".as_ptr()) };
            assert!(!sym.is_null(), "libm.so.6 has no cbrt");
            std::mem::transmute::<*mut libc::c_void, extern "C" fn(f64) -> f64>(sym)
        }
    })(x)
}
#[cfg(not(all(target_os = "linux", target_env = "gnu")))]
pub fn cbrt(x: f64) -> f64 { x.cbrt() }
