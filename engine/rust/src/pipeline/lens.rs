#![forbid(unsafe_code)]
//! The lens: diffusion filters and aberrations, on the source (lens.cpp).
#[allow(unused_imports)]
use super::*;

impl Pipeline {
    pub(crate) fn film_lens_wanted(&self) -> bool { todo!() }
    /// Developed on the source, before the film chain. `reuse`: a buffer whose pixels may be overwritten.
    pub fn lens_source(&mut self, _params: &Params, _src: &Image, _file_backed: bool, _exact: bool, _reuse: Option<&Image>) -> Result<Image, String> { todo!() }
    #[allow(clippy::too_many_arguments)]
    pub fn lens_probe(&mut self, _params: &Params, _pixel_um: f64, _input: &Image, _exact: bool, _chunk_rows: u32, _fit_info: Option<&mut Vec<f64>>, _reuse: Option<&Image>) -> Result<Image, String> { todo!() }
    pub(crate) fn lens_pitch_um(&self, _w: u32, _h: u32) -> f64 { todo!() }
}
