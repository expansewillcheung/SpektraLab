#![forbid(unsafe_code)]
//! Scene Latitude and the scene curve (scene_latitude.cpp).
#[allow(unused_imports)]
use super::*;

impl Pipeline {
    pub(crate) fn node_scene_latitude(&mut self, _input: &Image) -> Result<Image, String> { todo!() }
    pub(crate) fn node_scene_curve(&mut self, _input: &Image) -> Result<Image, String> { todo!() }
    pub(crate) fn scene_latitude_wanted(&self) -> bool { todo!() }
    pub(crate) fn scene_curve_wanted(&self) -> bool { todo!() }
    /// E, and as asked the three channels and the curved scene.
    pub fn scene_latitude_sample(&mut self, _input: &Image, _ev: f64, _region: Option<[f64; 4]>, _channels: Option<&mut [Vec<f64>; 3]>, _curved: Option<&mut SceneSample>) -> Result<Vec<f64>, String> { todo!() }
}
