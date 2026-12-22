#![forbid(unsafe_code)]
//! The scene layers (scene_layers.cpp).
#[allow(unused_imports)]
use super::*;

#[derive(Clone, Debug)]
pub struct SceneLayerSet {
    pub layers: Vec<SceneLayer>,
    pub frame_to_source: [f64; 9],
    pub stamp: String,
    pub colour: bool,
    pub plane_bytes: usize,
}

impl Default for SceneLayerSet {
    fn default() -> Self {
        Self {
            layers: Default::default(),
            frame_to_source: [1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0],
            stamp: Default::default(),
            colour: false,
            plane_bytes: 0,
        }
    }
}

#[derive(Clone, Debug)]
pub struct SceneLayer {
    pub plane: BufferRef,
    pub width: u32,
    pub height: u32,
    pub log_gain: [f64; 3],
    pub coverage: f64,
}

impl Default for SceneLayer {
    fn default() -> Self {
        Self {
            plane: Default::default(),
            width: 0,
            height: 0,
            log_gain: [0.0, 0.0, 0.0],
            coverage: 0.0,
        }
    }
}

impl SceneLayerSet { pub const MAX_LAYERS: usize = 8; }

pub fn scene_layer_cone_matrix(_colour: &crate::core::colour::Colour, _colour_space: &str) -> Result<crate::core::numeric::Mat3, String> { todo!() }

impl Pipeline {
    pub(crate) fn node_scene_layers(&mut self, _input: &Image) -> Result<Image, String> { todo!() }
}
