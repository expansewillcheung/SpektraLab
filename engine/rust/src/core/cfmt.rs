#![cfg_attr(not(test), forbid(unsafe_code))]
//! printf's number formats, digit for digit.

/// `%.{prec}f`.
pub fn fixed(v: f64, prec: usize) -> String { special(v).unwrap_or_else(|| format!("{v:.prec$}")) }

/// `%.{prec}g`.
pub fn g(v: f64, prec: usize) -> String {
    if let Some(s) = special(v) { return s; }
    let p = prec.max(1);
    let e = format!("{v:.*e}", p - 1);
    let (mantissa, exp) = e.split_once('e').expect("an exponent");
    let exp: i32 = exp.parse().expect("a number");
    let trim = |s: &str| if s.contains('.') { s.trim_end_matches('0').trim_end_matches('.').to_string() } else { s.to_string() };
    if exp < -4 || exp >= p as i32 {
        format!("{}e{}{:02}", trim(mantissa), if exp < 0 { '-' } else { '+' }, exp.abs())
    } else {
        trim(&format!("{v:.*}", (p as i32 - 1 - exp) as usize))
    }
}

fn special(v: f64) -> Option<String> {
    let sign = if v.is_sign_negative() { "-" } else { "" };
    if v.is_nan() { Some(format!("{sign}nan")) } else if v.is_infinite() { Some(format!("{sign}inf")) } else { None }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::ffi::CString;

    fn c(format: &str, v: f64) -> String {
        let f = CString::new(format).unwrap();
        let mut b = [0u8; 512];
        // SAFETY: the format takes one double and the buffer's size is passed.
        let n = unsafe { libc::snprintf(b.as_mut_ptr().cast(), b.len(), f.as_ptr(), v) };
        String::from_utf8(b[..n as usize].to_vec()).unwrap()
    }

    #[test]
    fn as_printf() {
        let mut values = vec![0.0, -0.0, 0.5, 1.5, 2.5, 0.125, 1e-5, 9.9999e-5, 1e16, 1e17, 123456789.0, 999999.5, 0.1, 1.0 / 3.0,
                              f64::MAX, 5e-324, f64::INFINITY, f64::NEG_INFINITY];
        let mut s = 0x9E3779B97F4A7C15u64;
        for _ in 0..20000 {
            s ^= s << 13; s ^= s >> 7; s ^= s << 17;
            let v = f64::from_bits(s);
            if v.is_finite() { values.push(v); }
            values.push((s as i64 as f64) * 1e-17);
        }
        for v in values {
            for p in [1usize, 6, 9, 17] { assert_eq!(g(v, p), c(&format!("%.{p}g"), v)); }
            if v.abs() < 1e30 { for p in [0usize, 3, 6] { assert_eq!(fixed(v, p), c(&format!("%.{p}f"), v)); } }
        }
    }
}
