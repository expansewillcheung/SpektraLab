#![forbid(unsafe_code)]
//! The Digital Intermediate's constants (digital_intermediate.hpp / digital_intermediate.cpp).
use super::blob::Blob;
use super::colour::Colour;
use super::curves::InterpTables;
use super::numeric::Mat3;
use super::params::Params;

pub const DI_CINEON_WHITE: f64 = 685.0;
pub const DI_CINEON_BLACK: f64 = 95.0;
pub const DI_CINEON_PER_DECADE: f64 = 300.0;
pub const DI_CINEON_MAX: f64 = 1023.0;
pub const DI_CINEON_NEGATIVE_GAMMA: f64 = 0.002 * DI_CINEON_PER_DECADE;
pub const DI_BLUE_HUE_CENTRE: f64 = 280.0;
pub const DI_BLUE_HUE_HALF_WIDTH: f64 = 55.0;
pub const DI_BLUE_CHROMA_LO: f64 = 0.02;
pub const DI_BLUE_CHROMA_HI: f64 = 0.08;

#[derive(Clone, Debug)]
pub struct DiConstants {
    pub paper: String,
    pub chd: Vec<f64>,
    pub ixs: Vec<f64>,
    pub curve: InterpTables,
    pub matrix: [f64; 9],
    pub matrix_fit_rms: f64,
    pub positive_floor: f64,
    pub gamma_green: f64,
    pub density_green_mid: f64,
    pub blue_delta_deg: f64,
    pub blue_kappa: f64,
    pub to_lms: [f64; 9],
    pub from_lms: [f64; 9],
}

impl Default for DiConstants {
    fn default() -> Self {
        Self {
            paper: Default::default(),
            chd: Default::default(),
            ixs: Default::default(),
            curve: Default::default(),
            matrix: [1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0],
            matrix_fit_rms: 0.0,
            positive_floor: 0.0,
            gamma_green: 0.0,
            density_green_mid: 0.0,
            blue_delta_deg: 0.0,
            blue_kappa: 1.0,
            to_lms: [1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0],
            from_lms: [1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0],
        }
    }
}

pub fn di_cineon_black_offset() -> f64 {
    todo!()
}

pub fn di_cineon_decode(_code01: f64) -> f64 {
    todo!()
}

#[allow(clippy::too_many_arguments)]
pub fn di_constants(_colour: &Colour, _blob: &Blob, _params: &Params, _tc_lut: &[f64], _side: usize, _tc_b: &Mat3, _film_sensitivity: &[f64], _log_positive_only: bool) -> Result<DiConstants, String> {
    todo!()
}

pub fn di_live_offsets(_params: &Params) -> [f64; 3] {
    todo!()
}

pub fn di_inside_pointer(_x: f64, _y: f64) -> bool {
    todo!()
}

/// `rgb` and the result are packed triples.
pub fn film_host_develop(_params: &Params, _tc_lut: &[f64], _side: usize, _tc_b: &Mat3, _rgb: &[f64]) -> Vec<f64> {
    todo!()
}
