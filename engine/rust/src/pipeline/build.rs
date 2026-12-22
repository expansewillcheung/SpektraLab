#![forbid(unsafe_code)]
//! What a parameter set turns into before a frame runs, and the helpers every node uses (pipeline.cpp:1-730, 1781-1880).
#[allow(unused_imports)]
use super::*;

/// Which transfer function a kernel runs for a colour space.
pub fn cctf_mode_for(_colour_space: &str) -> u32 { todo!() }

impl Pipeline {
    pub fn build(&mut self, _params: &Params) -> Result<(), String> { todo!() }
    pub(crate) fn fresh_seed(&mut self) -> u32 { todo!() }
    pub fn set_source_long_edge(&mut self, _long_edge: u32, _frame_long_edge: u32) { todo!() }
    pub(crate) fn alloc_like(&self, _img: &Image) -> Result<Image, String> { todo!() }
    pub(crate) fn spectral_rows_for(&self, _chd: &[f64], _base: &[f64], _ixs: &[f64]) -> Result<SpectralRows, String> { todo!() }
    pub(crate) fn curve_interp(&self, _x: &Image, _xa: &BufferRef, _inv: &BufferRef, _y: &BufferRef, _k: usize) -> Result<Image, String> { todo!() }
    pub(crate) fn matmul3(&self, _x: &Image, _m: &BufferRef) -> Result<Image, String> { todo!() }
    #[allow(clippy::too_many_arguments)]
    pub(crate) fn spectral(&self, _cmy: &Image, _chd: &BufferRef, _base: &BufferRef, _ixs: &BufferRef, _gain: [f64; 3], _offset: [f64; 3], _log_out: bool, _n_lambda: usize) -> Result<Image, String> { todo!() }
    #[allow(clippy::too_many_arguments)]
    pub(crate) fn lognormal_field(&self, _h: u32, _w: u32, _mean: f64, _std: f64, _seed: u32, _stream0: u32, _per_channel: bool) -> Result<Image, String> { todo!() }
    pub(crate) fn device_max(&self, _img: &Image) -> Result<f64, String> { todo!() }
    pub(crate) fn read_back(&self, _img: &Image) -> Result<Vec<f32>, String> { todo!() }
    pub(crate) fn refresh_print_constants(&mut self) -> Result<(), String> { todo!() }
    /// m, q, midgray_corrected.
    pub(crate) fn correction_line(&self) -> (f64, f64, f64) { todo!() }
    pub(crate) fn update_bw_references(&mut self) -> Result<(), String> { todo!() }
}
