#![forbid(unsafe_code)]
//! The print and scan side's nodes (pipeline.cpp:1881-2410).
#[allow(unused_imports)]
use super::*;

impl Pipeline {
    pub(crate) fn node_enlarger_spectral(&mut self, _input: &Image) -> Result<Image, String> { todo!() }
    pub(crate) fn node_print_exposure(&mut self, _input: &Image) -> Result<Image, String> { todo!() }
    pub(crate) fn node_print_curves(&mut self, _input: &Image) -> Result<Image, String> { todo!() }
    pub(crate) fn node_scan_spectral(&mut self, _input: &Image) -> Result<Image, String> { todo!() }
    pub(crate) fn node_digital_intermediate(&mut self, _input: &Image) -> Result<Image, String> { todo!() }
    pub(crate) fn node_bw_correction(&mut self, _input: &Image) -> Result<Image, String> { todo!() }
    pub(crate) fn node_glare(&mut self, _input: &Image) -> Result<Image, String> { todo!() }
    pub(crate) fn node_xyz_gamut(&mut self, _input: &Image) -> Result<Image, String> { todo!() }
    pub(crate) fn node_minilab(&mut self, _input: &Image) -> Result<Image, String> { todo!() }
    pub(crate) fn node_xyz_to_rgb(&mut self, _input: &Image) -> Result<Image, String> { todo!() }
    pub(crate) fn node_edr(&mut self, _input: &Image) -> Result<Image, String> { todo!() }
    pub(crate) fn node_gamut_compress(&mut self, _input: &Image) -> Result<Image, String> { todo!() }
    pub(crate) fn node_scan_hdr_scale(&mut self, _input: &Image) -> Result<Image, String> { todo!() }
    pub(crate) fn node_scanner_blur(&mut self, _input: &Image) -> Result<Image, String> { todo!() }
    pub(crate) fn node_unsharp(&mut self, _input: &Image) -> Result<Image, String> { todo!() }
    pub(crate) fn node_cctf(&mut self, _input: &Image) -> Result<Image, String> { todo!() }
    pub(crate) fn node_print_fused(&mut self, _input: &Image) -> Result<Image, String> { todo!() }
    pub(crate) fn minilab_enlarger(&mut self) -> Result<[f32; 6], String> { todo!() }
    pub(crate) fn negative_hue_offsets(&mut self) -> Result<[f64; 3], String> { todo!() }
    pub(crate) fn negative_hue_params(&mut self) -> Result<[f32; 60], String> { todo!() }
    pub(crate) fn node_negative_hue(&mut self, _negative: &Image, _input: &Image) -> Result<Image, String> { todo!() }
    pub(crate) fn print_fused_wanted(&self) -> bool { todo!() }
}
