#![forbid(unsafe_code)]
//! The minilab's 3D tables (minilab.hpp / minilab.cpp).

pub const MINILAB_TOE_DENSITY_LO: f64 = 0.09;
pub const MINILAB_TOE_DENSITY_HI: f64 = 0.24;

#[derive(Clone, Debug)]
pub struct MinilabTable {
    pub side: u32,
    pub lo: [f32; 3],
    pub inv_span: [f32; 3],
    pub values: Vec<f32>,
}

impl Default for MinilabTable {
    fn default() -> Self {
        Self {
            side: 0,
            lo: [0.0; 3],
            inv_span: [0.0; 3],
            values: Default::default(),
        }
    }
}

/// Interior locking; every method takes `&self`.
pub struct MinilabCatalog { _private: () }

impl MinilabCatalog {
    pub fn new(_resources_dir: &str) -> Result<MinilabCatalog, String> { todo!() }
    pub fn load(&self, _film: &str, _paper: &str, _space: &str) -> Result<MinilabTable, String> { todo!() }
}
