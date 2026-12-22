#![forbid(unsafe_code)]
//! The negative's hue correction (negative_hue.hpp / negative_hue.cpp).
use super::blob::Blob;
use super::colour::Colour;
use super::curves::InterpTables;
use super::numeric::Mat3;
use super::params::Params;
use super::spectral::SpectralConstants;

pub const NEGATIVE_HUE_CHROMA_LO: f64 = 0.005;
pub const NEGATIVE_HUE_CHROMA_HI: f64 = 0.020;
pub const NEGATIVE_HUE_UNRELIABILITY: f64 = 0.5;
pub const NEGATIVE_HUE_WEIGHT_FLOOR: f64 = 0.02;
pub const NEGATIVE_HUE_GAMUT_KNEE: f64 = 0.85;
pub const NEGATIVE_HUE_GAMUT_HUES: u32 = 120;
pub const NEGATIVE_HUE_GAMUT_LEVELS: u32 = 48;
pub const NEGATIVE_HUE_MAP_SIDE: u32 = 160;
pub const NEGATIVE_HUE_LAYER_SAMPLES: u32 = 1024;
pub const NEGATIVE_HUE_LIGHTNESS: f64 = 0.5687;

#[derive(Clone, Debug)]
pub struct NegativeHue {
    pub inverse: InterpTables,
    pub unreliability: Vec<f64>,
    pub layers: Vec<f64>,
    pub layer_lo: [f64; 3],
    pub layer_scale: [f64; 3],
    pub gamma_ref: [f64; 3],
    pub neutral: [f64; 3],
    pub map: Vec<f64>,
    pub scan_to_d65: [f64; 9],
    pub d65_to_scan: [f64; 9],
    pub gamut: Vec<f64>,
    pub gamut_l_lo: f64,
    pub gamut_l_hi: f64,
    pub map_samples: usize,
    pub map_filled: usize,
    pub map_hue_rms_deg: f64,
    pub map_hue_max_deg: f64,
}

impl Default for NegativeHue {
    fn default() -> Self {
        Self {
            inverse: Default::default(),
            unreliability: Default::default(),
            layers: Default::default(),
            layer_lo: [0.0, 0.0, 0.0],
            layer_scale: [1.0, 1.0, 1.0],
            gamma_ref: [1.0, 1.0, 1.0],
            neutral: [1.0, 1.0, 1.0],
            map: Default::default(),
            scan_to_d65: [0.0; 9],
            d65_to_scan: [0.0; 9],
            gamut: Default::default(),
            gamut_l_lo: 0.0,
            gamut_l_hi: 1.0,
            map_samples: 0,
            map_filled: 0,
            map_hue_rms_deg: 0.0,
            map_hue_max_deg: 0.0,
        }
    }
}

#[allow(clippy::too_many_arguments)]
pub fn negative_hue_constants(_colour: &Colour, _blob: &Blob, _params: &Params, _tc_lut: &[f64], _tc_lut_side: usize, _tc_b: &Mat3, _scan: &SpectralConstants, _scan_illuminant_xy: [f64; 2], _paper_curves: &[f64]) -> Result<NegativeHue, String> {
    todo!()
}
