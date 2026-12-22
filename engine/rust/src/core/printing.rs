#![forbid(unsafe_code)]
//! The enlarger's constants (printing.hpp / printing.cpp).
use super::blob::Blob;
use super::colour::Colour;
use super::params::Params;
use super::spectral::SpectralConstants;

#[derive(Clone, Debug)]
pub struct PrintConstants {
    pub spectral: SpectralConstants,
    pub gain: [f64; 3],
    pub offset: [f64; 3],
    pub print_illuminant: Vec<f64>,
    pub paper_sensitivity: Vec<f64>,
    pub log_raw_black: [f64; 3],
    pub log_raw_white: [f64; 3],
    pub density_spectral_midgray: Vec<f64>,
    pub density_spectral_midgray_comp: Vec<f64>,
    pub has_comp: bool,
}

impl Default for PrintConstants {
    fn default() -> Self {
        Self {
            spectral: Default::default(),
            gain: [1.0, 1.0, 1.0],
            offset: [0.0, 0.0, 0.0],
            print_illuminant: Default::default(),
            paper_sensitivity: Default::default(),
            log_raw_black: [0.0, 0.0, 0.0],
            log_raw_white: [0.0, 0.0, 0.0],
            density_spectral_midgray: Default::default(),
            density_spectral_midgray_comp: Default::default(),
            has_comp: false,
        }
    }
}

pub const MIDGRAY_PROBE_COLOUR_SPACE: &str = "sRGB";

pub fn print_constants(_colour: &Colour, _blob: &Blob, _params: &Params, _tc_lut: &[f64], _tc_lut_side: usize) -> Result<PrintConstants, String> {
    todo!()
}

pub fn lut2d_cubic_host(_lut: &[f64], _l: usize, _tc: [f64; 2]) -> [f64; 3] {
    todo!()
}

pub fn print_exposure_bw_gain(_params: &Params, _y_black: f64, _y_white: f64, _black_level: f64, _white_level: f64) -> f64 {
    todo!()
}
