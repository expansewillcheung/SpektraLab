#![forbid(unsafe_code)]
//! The spectral upsampling table (hanatos.hpp / hanatos.cpp).
use super::blob::Blob;
use super::colour::Colour;
use super::numeric::Mat3;
use super::params::{CameraParams, GamutCompressSpec, SettingsParams};
use super::profile::Profile;

/// `side * side * 3`, row-major.
#[derive(Clone, Debug, Default)]
pub struct TcLut { pub data: Vec<f64>, pub side: usize }

pub fn tri2quad(_xy: [f64; 2]) -> [f64; 2] {
    todo!()
}

pub fn quad2tri(_tc: [f64; 2]) -> [f64; 2] {
    todo!()
}

pub fn spectral_locus_xy(_colour: &Colour) -> Vec<f64> {
    todo!()
}

pub fn compress_xy_radial(_xy: [f64; 2], _white_xy: [f64; 2], _locus: &[f64], _threshold: f64, _limit: f64, _power: f64) -> [f64; 2] {
    todo!()
}

pub fn film_sensitivity(_colour: &Colour, _blob: &Blob, _film: &Profile, _camera: &CameraParams) -> Result<Vec<f64>, String> {
    todo!()
}

pub fn tc_lut_weights(_colour: &Colour, _blob: &Blob, _film: &Profile, _settings: &SettingsParams, _sensitivity: &[f64]) -> Result<Vec<f64>, String> {
    todo!()
}

pub fn build_tc_lut(_colour: &Colour, _blob: &Blob, _film: &Profile, _settings: &SettingsParams, _compress: &GamutCompressSpec, _sensitivity: &[f64]) -> Result<TcLut, String> {
    todo!()
}

pub fn tc_b_matrix(_colour: &Colour, _blob: &Blob, _color_space: &str, _reference_illuminant: &str) -> Result<Mat3, String> {
    todo!()
}
