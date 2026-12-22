#![forbid(unsafe_code)]
//! Illuminants, filters and the spectral constants a kernel reads (spectral.hpp / spectral.cpp).
use super::blob::Blob;
use super::colour::Colour;

#[derive(Clone, Debug)]
pub struct SpectralConstants {
    pub channel_density: Vec<f64>,
    pub base_density: Vec<f64>,
    pub illum_x_sens: Vec<f64>,
}

impl Default for SpectralConstants {
    fn default() -> Self {
        Self {
            channel_density: Default::default(),
            base_density: Default::default(),
            illum_x_sens: Default::default(),
        }
    }
}

pub fn standard_illuminant(_colour: &Colour, _blob: &Blob, _type: &str) -> Result<Vec<f64>, String> {
    todo!()
}

pub fn illuminant_to_xy(_colour: &Colour, _illuminant: &[f64]) -> [f64; 2] {
    todo!()
}

pub fn custom_dichroic_filters(_wavelengths: &[f64]) -> Vec<f64> {
    todo!()
}

pub fn color_enlarger(_light: &[f64], _dichroics: &[f64], _cc: [f64; 3]) -> Vec<f64> {
    todo!()
}

pub fn band_pass_filter(_wavelengths: &[f64], _uv: [f64; 3], _ir: [f64; 3]) -> Vec<f64> {
    todo!()
}

pub fn prepare_spectral_constants(_channel_density: &[f64], _base_density: &[f64], _illuminant: &[f64], _sensitivity: &[f64], _normalization: f64) -> SpectralConstants {
    todo!()
}
