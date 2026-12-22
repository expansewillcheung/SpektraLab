#![forbid(unsafe_code)]
//! The baked print+scan tables (print_lut.hpp / print_lut.cpp).
use std::sync::Arc;
use super::blob::Blob;

#[derive(Clone, Debug)]
pub struct PrintLut {
    pub stock: String,
    pub paired_film: String,
    pub declared_pairing: bool,
    pub size: u32,
    pub table: Vec<f32>,
    pub lo: [f32; 3],
    pub hi: [f32; 3],
    pub inv_span: [f32; 3],
}

impl Default for PrintLut {
    fn default() -> Self {
        Self {
            stock: Default::default(),
            paired_film: Default::default(),
            declared_pairing: false,
            size: 0,
            table: Default::default(),
            lo: [0.0, 0.0, 0.0],
            hi: [1.0, 1.0, 1.0],
            inv_span: [1.0, 1.0, 1.0],
        }
    }
}

pub struct PrintLutLibrary { _private: () }

impl PrintLutLibrary {
    pub fn new(_resources_dir: &str) -> Result<PrintLutLibrary, String> { todo!() }
    pub fn has(&self, _stock: &str) -> bool { todo!() }
    pub fn available(&self) -> String { todo!() }
    pub fn catalog_json(&self) -> &str { todo!() }
    /// Read on first use and kept: the C interface hands out a pointer into `table`.
    pub fn get(&self, _blob: &Blob, _stock: &str) -> Result<Arc<PrintLut>, String> { todo!() }
}
