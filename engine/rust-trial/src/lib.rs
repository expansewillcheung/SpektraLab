//! Trial port of the two heaviest tables of the engine's setup maths:
//! `build_tc_lut` (hanatos.cpp) and the CAM16 C_max table (cam16.cpp).
//! Same arithmetic in the same order, same split over threads as the C++.
use std::sync::atomic::{AtomicUsize, Ordering};

const NL: usize = 81;

/// `a * b + c`, rounded the way the C++ of the same target rounds it.
#[inline(always)]
fn ma(a: f64, b: f64, c: f64) -> f64 {
    if cfg!(feature = "fused") { a.mul_add(b, c) } else { a * b + c }
}

/// Rows of `out`, handed out one at a time to at most four threads.
fn parallel_rows<F: Fn(usize, &mut [f64]) + Sync>(out: &mut [f64], row_len: usize, f: F) {
    struct Rows(*mut f64);
    unsafe impl Sync for Rows {}
    let n = out.len() / row_len;
    let (next, rows) = (AtomicUsize::new(0), Rows(out.as_mut_ptr()));
    let work = || {
        let rows = &rows;
        loop {
            let i = next.fetch_add(1, Ordering::Relaxed);
            if i >= n { break; }
            // SAFETY: `i` is handed out once, and row `i` is inside `out`.
            f(i, unsafe { std::slice::from_raw_parts_mut(rows.0.add(i * row_len), row_len) });
        }
    };
    let extra = std::thread::available_parallelism().map_or(1, |c| c.get()).min(4).min(n) - 1;
    std::thread::scope(|s| {
        for _ in 0..extra {
            if std::thread::Builder::new().spawn_scoped(s, work).is_err() { break; }
        }
        work();
    });
}

#[inline(always)]
fn half_to_double(b: [u8; 2]) -> f64 {
    let h = u16::from_le_bytes(b) as u64;
    let (sign, exp, man) = ((h >> 15) << 63, (h >> 10) & 0x1f, h & 0x3ff);
    f64::from_bits(sign | match exp {
        0 => (man as f64 * 2f64.powi(-24)).to_bits(),
        31 => if man != 0 { 0x7ff8 << 48 } else { 0x7ff0 << 48 },
        _ => (exp + 1008) << 52 | man << 42,
    })
}

fn contract(half: &[u8], weights: &[f64], side: usize, out: &mut [f64]) {
    parallel_rows(out, side * 3, |i, row| {
        let cells = half[i * side * NL * 2..(i + 1) * side * NL * 2].chunks_exact(NL * 2);
        for (cell, px) in cells.zip(row.chunks_exact_mut(3)) {
            let mut acc = [0.0f64; 3];
            for (h, w) in cell.chunks_exact(2).zip(weights.chunks_exact(3)) {
                let sp = half_to_double([h[0], h[1]]);
                for c in 0..3 { acc[c] = ma(sp, w[c], acc[c]); }
            }
            px.copy_from_slice(&acc);
        }
    });
}

fn reinhard_knee(d: f64, threshold: f64, limit: f64, power: f64) -> f64 {
    if !(d > threshold) { return d; }
    let scale = limit - threshold;
    let x = (d - threshold) / scale;
    let y = x / (1.0 + x.powf(power)).powf(1.0 / power);
    ma(scale, y, threshold)
}

fn ray_polygon_distance(origin: [f64; 2], dir: [f64; 2], polygon: &[f64]) -> f64 {
    let mut t_min = f64::INFINITY;
    for e in polygon.windows(4).step_by(2) {
        let (ax, ay) = (e[0], e[1]);
        let (ex, ey) = (e[2] - ax, e[3] - ay);
        let denom = ma(dir[0], ey, -(dir[1] * ex));
        if denom.abs() <= 1e-12 { continue; }
        let (ox, oy) = (origin[0] - ax, origin[1] - ay);
        let t = ma(-ox, ey, oy * ex) / denom;
        let s = ma(-ox, dir[1], oy * dir[0]) / denom;
        if t > 1e-9 && s >= 0.0 && s <= 1.0 && t < t_min { t_min = t; }
    }
    t_min
}

fn clip01(v: f64) -> f64 { if v < 0.0 { 0.0 } else if v > 1.0 { 1.0 } else { v } }

fn compress(xy: [f64; 2], white: [f64; 2], locus: &[f64], knee: [f64; 3]) -> [f64; 2] {
    let (dx, dy) = (xy[0] - white[0], xy[1] - white[1]);
    let dist = dx.hypot(dy);
    if dist < 1e-9 { return xy; }
    let safe = dist.max(1e-12);
    let dir = [dx / safe, dy / safe];
    let boundary = ray_polygon_distance(white, dir, locus);
    let d = reinhard_knee(dist / boundary.max(1e-12), knee[0], knee[1], knee[2]);
    [ma(dir[0], d * boundary, white[0]), ma(dir[1], d * boundary, white[1])]
}

fn remap(lut: &[f64], side: usize, white: [f64; 2], locus: &[f64], knee: [f64; 3], out: &mut [f64]) {
    let last = (side - 1) as f64;
    parallel_rows(out, side * 3, |i, row| {
        for (j, px) in row.chunks_exact_mut(3).enumerate() {
            let (tc0, tc1) = (i as f64 / last, j as f64 / last);
            let s = tc0.sqrt();
            let p = compress([1.0 - s, tc1 * s], white, locus, knee);
            let omx = 1.0 - p[0];
            let ci = (clip01(omx * omx) * last).min(last).max(0.0);
            let cj = (clip01(p[1] / omx.max(1e-10)) * last).min(last).max(0.0);
            let (i0, j0) = (ci.floor() as usize, cj.floor() as usize);
            let (i1, j1) = ((i0 + 1).min(side - 1), (j0 + 1).min(side - 1));
            let (ti, tj) = (ci - i0 as f64, cj - j0 as f64);
            for c in 0..3 {
                let at = |a: usize, b: usize| lut[3 * (a * side + b) + c];
                px[c] = ma(at(i1, j1) * ti, tj, ma(at(i1, j0) * ti, 1.0 - tj,
                        ma(at(i0, j0) * (1.0 - ti), 1.0 - tj, at(i0, j1) * (1.0 - ti) * tj)));
            }
        }
    });
}

/// # Safety
/// `half` is side*side*81 little-endian float16, `weights` 81*3, `locus` n_locus (x, y)
/// pairs, `white` 2, `knee` 3, `out` side*side*3. `knee` may be null: no compression.
#[no_mangle]
pub unsafe extern "C" fn spk_rs_tc_lut(half: *const u8, side: usize, weights: *const f64, white: *const f64,
                                       locus: *const f64, n_locus: usize, knee: *const f64, out: *mut f64) {
    use std::slice::from_raw_parts as s;
    let out = std::slice::from_raw_parts_mut(out, side * side * 3);
    let (half, weights) = (s(half, side * side * NL * 2), s(weights, NL * 3));
    if knee.is_null() { return contract(half, weights, side, out); }
    let mut plain = vec![0.0; out.len()];
    contract(half, weights, side, &mut plain);
    let (w, k) = (s(white, 2), s(knee, 3));
    remap(&plain, side, [w[0], w[1]], s(locus, n_locus * 2), [k[0], k[1], k[2]], out);
}

fn spow(v: f64, p: f64) -> f64 {
    (if v < 0.0 { -1.0 } else if v > 0.0 { 1.0 } else { 0.0 }) * v.abs().powf(p)
}

/// The scalars of `Cam16Setup`, in its own order.
#[repr(C)]
pub struct Cam16 {
    pub n: f64, pub f_l: f64, pub n_bb: f64, pub n_cb: f64, pub z: f64, pub a_w: f64, pub c: f64, pub n_c: f64,
    pub d_rgb: [f64; 3], pub m16_inv: [f64; 9], pub to_rgb: [f64; 9],
}

#[inline(always)]
fn mat(m: &[f64; 9], v: [f64; 3]) -> [f64; 3] {
    std::array::from_fn(|i| ma(m[3 * i + 2], v[2], ma(m[3 * i], v[0], m[3 * i + 1] * v[1])))
}

/// # Safety
/// `l_grid` nl, `h_grid` nh, `out` nl*nh.
#[no_mangle]
pub unsafe extern "C" fn spk_rs_cam16_cmax(st: &Cam16, l_grid: *const f64, nl: usize, h_grid: *const f64,
                                           nh: usize, out: *mut f64) {
    let l_grid = std::slice::from_raw_parts(l_grid, nl);
    let h_grid = std::slice::from_raw_parts(h_grid, nh);
    let out = std::slice::from_raw_parts_mut(out, nl * nh);
    let fl_quarter = st.f_l.powf(0.25);
    let e_c = (1.64 - 0.29f64.powf(st.n)).powf(0.73);
    parallel_rows(out, nh, |li, row| {
        let l = l_grid[li];
        let j = l / (1.7 - 0.007 * l);
        let a_resp = st.a_w * spow(j / 100.0, 1.0 / (st.c * st.z));
        let sq = (j.abs() / 100.0).sqrt();
        for (cell, &hue) in row.iter_mut().zip(h_grid) {
            let (cosh, sinh) = (hue.cos(), hue.sin());
            let (mut lo, mut hi) = (0.0f64, 150.0f64);
            for _ in 0..18 {
                let mid = (lo + hi) * 0.5;
                let (ja, jb) = (mid * cosh, mid * sinh);
                let mp = ja.hypot(jb);
                let h = jb.atan2(ja);
                let m = ((mp * 0.0228).exp() - 1.0) / 0.0228;
                let c = m / fl_quarter;
                let t = if sq > 0.0 && c > 0.0 { (c / (sq * e_c)).powf(1.0 / 0.9) } else { 0.0 };
                let e_t = 0.25 * ((h + 2.0).cos() + 3.8);
                let (ca, sa) = (h.cos(), h.sin());
                let p2 = a_resp / st.n_bb + 0.305;
                const P3: f64 = 21.0 / 20.0;
                let (a2, b2);
                if t == 0.0 { a2 = 0.0; b2 = 0.0; } else {
                    let p1 = ((50000.0 / 13.0) * st.n_c * st.n_cb * e_t) / t;
                    let num = p2 * (2.0 + P3) * (460.0 / 1403.0);
                    if sa.abs() >= ca.abs() {
                        b2 = num / (p1 / sa + (2.0 + P3) * (220.0 / 1403.0) * (ca / sa) - (27.0 / 1403.0) + P3 * (6300.0 / 1403.0));
                        a2 = b2 * (ca / sa);
                    } else {
                        a2 = num / (p1 / ca + (2.0 + P3) * (220.0 / 1403.0) - ((27.0 / 1403.0) - P3 * (6300.0 / 1403.0)) * (sa / ca));
                        b2 = a2 * (sa / ca);
                    }
                }
                let rgb_a = [(460.0 * p2 + 451.0 * a2 + 288.0 * b2) / 1403.0,
                             (460.0 * p2 - 891.0 * a2 - 261.0 * b2) / 1403.0,
                             (460.0 * p2 - 220.0 * a2 - 6300.0 * b2) / 1403.0];
                let rgb_c: [f64; 3] = std::array::from_fn(|i| {
                    let vm = rgb_a[i] - 0.1;
                    let sign = if vm < 0.0 { -1.0 } else if vm > 0.0 { 1.0 } else { 0.0 };
                    let base = (27.13 * vm.abs()) / (400.0 - vm.abs());
                    (100.0 / st.f_l) * sign * spow(base, 1.0 / 0.42) / st.d_rgb[i]
                });
                let xyz = mat(&st.m16_inv, rgb_c).map(|v| v / 100.0);
                let rgb = mat(&st.to_rgb, xyz);
                if rgb.iter().all(|&v| v >= -1e-6 && v <= 1.0 + 1e-6) { lo = mid } else { hi = mid }
            }
            *cell = lo;
        }
    });
}
