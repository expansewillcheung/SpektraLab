#![forbid(unsafe_code)]
//! The stage lists and the runs, whole-frame and in strips (pipeline.cpp:2410-3184).
#[allow(unused_imports)]
use super::*;

/// "" when the wire's stamp names what the session holds.
pub fn scene_layers_mismatch(_wire: &str, _held: Option<&SceneLayerSet>) -> String { todo!() }

impl Pipeline {
    pub fn run_film(&mut self, _input: &Image, _progress: Option<Arc<ProgressCell>>) -> Result<Image, String> { todo!() }
    /// `restored`: the pre-grain plane to start from, with the exposure it was made at.
    pub fn run_film_checkpoint(&mut self, _input: &Image, _restored: Option<&Image>, _cached_ev: Option<f64>, _observe: &mut dyn FnMut(&mut Pipeline, &Image, f64), _progress: Option<Arc<ProgressCell>>) -> Result<Image, String> { todo!() }
    pub fn run_print(&mut self, _cmy: &Image, _progress: Option<Arc<ProgressCell>>) -> Result<Image, String> { todo!() }
    pub fn run_film_striped(&mut self, _input: &Image, _progress: Option<Arc<ProgressCell>>) -> Result<Image, String> { todo!() }
    pub fn run_print_striped(&mut self, _cmy: &Image, _progress: Option<Arc<ProgressCell>>) -> Result<Image, String> { todo!() }
    pub fn set_defer_encode(&mut self, _on: bool) { todo!() }
    /// The matrix and the transfer function `run_print` left for the caller's last pass.
    pub fn take_pending_encode(&mut self) -> Option<(BufferRef, u32)> { todo!() }
    pub(crate) fn draw_film_seed(&mut self) -> u32 { todo!() }
    pub(crate) fn scene_layers_wanted(&self) -> bool { todo!() }
}
