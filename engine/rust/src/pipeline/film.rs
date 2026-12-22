#![forbid(unsafe_code)]
//! The film side's nodes and the meter (pipeline.cpp:731-1780).
#[allow(unused_imports)]
use super::*;

impl ExposureEvs {
    pub fn of(&self, _method: &str) -> f64 { todo!() }
}

impl Pipeline {
    pub(crate) fn node_input_cast(&mut self, _input: &Image) -> Result<Image, String> { todo!() }
    pub(crate) fn node_decode_input(&mut self, _input: &Image) -> Result<Image, String> { todo!() }
    pub(crate) fn node_geometry(&mut self, _input: &Image) -> Result<Image, String> { todo!() }
    pub(crate) fn node_auto_exposure(&mut self, _input: &Image) -> Result<Image, String> { todo!() }
    pub(crate) fn node_upsample(&mut self, _input: &Image) -> Result<Image, String> { todo!() }
    pub(crate) fn node_exposure(&mut self, _input: &Image) -> Result<Image, String> { todo!() }
    pub(crate) fn node_upsample_expose(&mut self, _input: &Image) -> Result<Image, String> { todo!() }
    pub(crate) fn node_boost(&mut self, _input: &Image) -> Result<Image, String> { todo!() }
    pub(crate) fn node_headroom(&mut self, _input: &Image) -> Result<Image, String> { todo!() }
    pub(crate) fn node_lens_blur(&mut self, _input: &Image) -> Result<Image, String> { todo!() }
    pub(crate) fn node_halation(&mut self, _input: &Image) -> Result<Image, String> { todo!() }
    pub(crate) fn node_expose_log(&mut self, _input: &Image) -> Result<Image, String> { todo!() }
    pub(crate) fn node_film_curves(&mut self, _input: &Image) -> Result<Image, String> { todo!() }
    pub(crate) fn node_grain(&mut self, _input: &Image) -> Result<Image, String> { todo!() }
    pub(crate) fn grain_realise(&mut self, _input: &Image) -> Result<Image, String> { todo!() }
    /// The constants and the meta (`meta[0..2]` are the output height and width).
    pub(crate) fn geometry_constants(_g: &crate::core::params::GeometryParams, _in_h: u32, _in_w: u32) -> ([f32; 16], [u32; 6]) { todo!() }
    pub fn measure_exposure_ev(&mut self, _input: &Image, _stride: bool) -> Result<f64, String> { todo!() }
    pub fn measure_meter_evs(&mut self, _input: &Image) -> Result<ExposureEvs, String> { todo!() }
    pub(crate) fn lens_blur_sigma(&self) -> f64 { todo!() }
    pub(crate) fn edr_edge_sigma(&self) -> f64 { todo!() }
    pub(crate) fn scanner_blur_sigma(&self) -> f64 { todo!() }
    pub(crate) fn unsharp_sigma(&self) -> f64 { todo!() }
    pub(crate) fn tier_ratio(&self) -> f64 { todo!() }
    pub(crate) fn halation_blurs(&self) -> HalationBlurs { todo!() }
    pub(crate) fn dir_coupler_diffusion(&self) -> Vec<Component> { todo!() }
    pub(crate) fn film_blurs_demand(&self) -> Demand { todo!() }
    pub(crate) fn film_couplers_demand(&self) -> Demand { todo!() }
    pub(crate) fn print_scan_finish_demand(&self) -> Demand { todo!() }
    /// The log exposure and the CMY.
    pub(crate) fn node_log_and_curves(&mut self, _input: &Image) -> Result<(Image, Image), String> { todo!() }
    pub(crate) fn node_dir_couplers(&mut self, _cmy: &Image, _log_raw: &Image) -> Result<Image, String> { todo!() }
}
