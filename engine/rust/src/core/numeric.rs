#![forbid(unsafe_code)]
//! Small linear algebra, interpolation and filter coefficients (numeric.hpp / numeric.cpp).
use super::cm::ma;

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Mat3 { pub m: [[f64; 3]; 3] }

impl Default for Mat3 { fn default() -> Self { Self::identity() } }

impl std::ops::Mul for Mat3 {
    type Output = Mat3;
    fn mul(self, o: Mat3) -> Mat3 {
        let mut r = Mat3::identity();
        for i in 0..3 { for j in 0..3 {
            let mut s = 0.0;
            for k in 0..3 { s = ma(self.m[i][k], o.m[k][j], s); }
            r.m[i][j] = s;
        } }
        r
    }
}

impl Mat3 {
    pub const fn identity() -> Mat3 { Mat3 { m: [[1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, 1.0]] } }
    pub fn diag(a: f64, b: f64, c: f64) -> Mat3 { Mat3 { m: [[a, 0.0, 0.0], [0.0, b, 0.0], [0.0, 0.0, c]] } }
    pub fn from_row_major(p: &[f64]) -> Mat3 {
        Mat3 { m: std::array::from_fn(|i| std::array::from_fn(|j| p[3 * i + j])) }
    }
    pub fn to_row_major(&self) -> [f64; 9] { std::array::from_fn(|i| self.m[i / 3][i % 3]) }
    pub fn apply(&self, v: [f64; 3]) -> [f64; 3] {
        std::array::from_fn(|i| ma(self.m[i][2], v[2], ma(self.m[i][0], v[0], self.m[i][1] * v[1])))
    }
    pub fn transposed(&self) -> Mat3 { Mat3 { m: std::array::from_fn(|i| std::array::from_fn(|j| self.m[j][i])) } }
    pub fn inverse(&self) -> Mat3 { todo!() }
}

pub const SMALL_SIGMA_MAX: f64 = 3.0;

/// Over `p[0], p[stride], ...`, `n` of them.
pub fn nanmin(_p: &[f64], _n: usize, _stride: usize) -> f64 {
    todo!()
}

pub fn nanmax(_p: &[f64], _n: usize, _stride: usize) -> f64 {
    todo!()
}

pub fn nanmean(_p: &[f64], _n: usize, _stride: usize) -> f64 {
    todo!()
}

pub fn searchsorted_right(_a: &[f64], _stride: usize, _n: usize, _v: f64) -> usize {
    todo!()
}

pub fn interp(_v: f64, _x: &[f64], _y: &[f64]) -> f64 {
    todo!()
}

pub fn interp_many(_v: &[f64], _x: &[f64], _y: &[f64]) -> Vec<f64> {
    todo!()
}

/// The kernel and its radius (0: an empty or one-tap kernel, exactly as the C++ returns it).
pub fn gaussian_kernel_1d(_sigma: f64, _truncate: f64) -> (Vec<f64>, usize) {
    todo!()
}

pub fn yvv_coeffs(_sigma: f64) -> [f64; 4] {
    todo!()
}

pub fn exponential_gaussian_fit(_n: i32) -> Vec<(f64, f64)> {
    todo!()
}
