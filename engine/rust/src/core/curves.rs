#![forbid(unsafe_code)]
//! Density curves, their interpolation tables and the DIR couplers (curves.hpp / curves.cpp).
use super::params::{DirCouplersParams, PrintCurvesMorphParams};
use super::profile::DensityCurvesModel;

#[derive(Clone, Debug)]
pub struct InterpTables {
    pub x: Vec<f64>,
    pub inv: Vec<f64>,
    pub y: Vec<f64>,
    pub k: usize,
}

impl Default for InterpTables {
    fn default() -> Self {
        Self {
            x: Default::default(),
            inv: Default::default(),
            y: Default::default(),
            k: 0,
        }
    }
}

pub fn build_interp_tables(_log_exposure: &[f64], _gamma: [f64; 3], _curves: &[f64]) -> InterpTables {
    todo!()
}

pub fn dir_couplers_matrix(_p: &DirCouplersParams) -> [f64; 9] {
    todo!()
}

pub fn density_curves_before_dir_couplers(_curves: &[f64], _log_exposure: &[f64], _matrix: &[f64; 9], _positive: bool) -> Vec<f64> {
    todo!()
}

pub fn print_curves_morph(_log_exposure: &[f64], _model: &DensityCurvesModel, _morph: &PrintCurvesMorphParams, _positive: bool) -> Result<Vec<f64>, String> {
    todo!()
}
