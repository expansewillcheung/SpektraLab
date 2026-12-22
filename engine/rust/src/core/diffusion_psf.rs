#![forbid(unsafe_code)]
//! The diffusion filters' point spread and its pyramid fit (diffusion_psf.hpp / diffusion_psf.cpp).
use super::params::DiffusionFilterParams;

#[derive(Clone, Debug)]
pub struct GroupShape {
    pub lambda_um: f64,
    pub spread: f64,
    pub n_components: i32,
    pub alpha: f64,
}

impl Default for GroupShape {
    fn default() -> Self {
        Self {
            lambda_um: 0.0,
            spread: 1.0,
            n_components: 1,
            alpha: 3.0,
        }
    }
}

#[derive(Clone, Debug)]
pub struct FamilyShape {
    pub core: GroupShape,
    pub halo: GroupShape,
    pub bloom: GroupShape,
    pub w_c: f64,
    pub w_h: f64,
    pub w_b: f64,
    pub halo_warmth_base: f64,
}

impl Default for FamilyShape {
    fn default() -> Self {
        Self {
            core: Default::default(),
            halo: Default::default(),
            bloom: Default::default(),
            w_c: 0.0,
            w_h: 0.0,
            w_b: 0.0,
            halo_warmth_base: 0.0,
        }
    }
}

#[derive(Clone, Debug)]
pub struct Exponential {
    pub lambda_um: f64,
    pub weight: [f64; 3],
    pub group: i32,
}

impl Default for Exponential {
    fn default() -> Self {
        Self {
            lambda_um: 0.0,
            weight: [0.0, 0.0, 0.0],
            group: 0,
        }
    }
}

#[derive(Clone, Debug)]
pub struct Psf {
    pub p_s: f64,
    pub exps: Vec<Exponential>,
}

impl Default for Psf {
    fn default() -> Self {
        Self {
            p_s: 0.0,
            exps: Default::default(),
        }
    }
}

#[derive(Clone, Debug)]
pub struct PyramidFit {
    pub levels: i32,
    pub a: Vec<[f64; 3]>,
    pub lsf_rms: [f64; 3],
    pub fir_r: i32,
    pub fir: Vec<[f64; 3]>,
}

impl Default for PyramidFit {
    fn default() -> Self {
        Self {
            levels: 0,
            a: Default::default(),
            lsf_rms: [0.0, 0.0, 0.0],
            fir_r: 0,
            fir: Default::default(),
        }
    }
}

#[derive(Clone, Debug)]
pub struct MassHold {
    pub value: [f64; 3],
    pub total: [f64; 3],
    pub inside: Vec<f64>,
}

impl Default for MassHold {
    fn default() -> Self {
        Self {
            value: [0.0, 0.0, 0.0],
            total: [0.0, 0.0, 0.0],
            inside: Default::default(),
        }
    }
}

pub fn family_shape(_family: &str) -> Option<&'static FamilyShape> {
    todo!()
}

pub fn family_gain(_family: &str) -> f64 {
    todo!()
}

pub fn families() -> &'static [&'static str] {
    todo!()
}

pub fn strength_to_scatter(_strength: f64, _family: &str) -> f64 {
    todo!()
}

/// Lambdas, weights.
pub fn expand_group(_group: &GroupShape, _bloom: bool) -> (Vec<f64>, Vec<f64>) {
    todo!()
}

pub fn halo_channel_weights(_weights: &[f64], _warmth: f64) -> [Vec<f64>; 3] {
    todo!()
}

pub fn resolve_family(_base: &FamilyShape, _p: &DiffusionFilterParams) -> FamilyShape {
    todo!()
}

pub fn build_psf(_p: &DiffusionFilterParams) -> Result<Psf, String> {
    todo!()
}

pub fn exp_lsf_cell(_x: f64, _lambda_px: f64) -> f64 {
    todo!()
}

pub fn gauss_lsf_cell(_x: f64, _sigma_px: f64) -> f64 {
    todo!()
}

pub fn pyramid_basis(_k: i32) -> &'static [f64] {
    todo!()
}

pub fn fit_pyramid(_target: &[Vec<f64>; 3], _max_levels: i32, _min_level: i32, _inner: i32, _hold: Option<&MassHold>) -> PyramidFit {
    todo!()
}

pub fn pyramid_response_2d(_fit: &PyramidFit, _c: usize, _dx: i32, _dy: i32) -> f64 {
    todo!()
}

pub fn exp_cell_2d(_dx: i32, _dy: i32, _lambda_px: f64) -> f64 {
    todo!()
}
