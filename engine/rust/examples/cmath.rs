//! Rust half of oracle/cmath.cpp.
#[path = "../oracle/probe.rs"]
mod probe;
use probe::put;
use spektralab_engine::core::cm::{self, ma, maf};

fn main() {
    for i in 0..4000i32 {
        let x = (1.0 + i as f64 / 4096.0) * 2f64.powi(i % 21 - 12);
        let y = (i % 97) as f64 / 13.0 - 3.0;
        let (xf, yf) = (x as f32, y as f32);
        macro_rules! p { ($($f:ident $g:ident),*) => { $( put(stringify!($f), &cm::$f(x)); put(stringify!($g), &cm::$g(xf)); )* } }
        p!(exp2 exp2f, expm1 expm1f, log logf, log2 log2f, log10 log10f, log1p log1pf, sin sinf, cos cosf, tan tanf);
        put("cbrt", &cm::cbrt(x)); put("sqrt", &x.sqrt()); put("sqrtf", &xf.sqrt());
        put("exp", &cm::exp(y)); put("expf", &cm::expf(yf));
        put("asin", &cm::asin(y / 4.5)); put("acos", &cm::acos(y / 4.5));
        put("pow", &cm::pow(x, y)); put("powf", &cm::powf(xf, yf)); put("pow10", &cm::pow(10.0, y)); put("pow2", &cm::pow(2.0, y)); put("sq", &(y * y));
        put("atan2", &cm::atan2(y, x)); put("hypot", &cm::hypot(x, y)); put("erf", &cm::erf(y)); put("erfc", &cm::erfc(y));
        put("fused", &ma(x, y, 0.1)); put("fused2", &ma(x, y, y * 0.3)); put("fused3", &ma(-x, y, 0.7)); put("fusedf", &maf(xf, yf, 0.1));
    }
}
