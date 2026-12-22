//! The baked constants file, memory-mapped (blob.hpp / blob.cpp). The one `unsafe` is the map itself.

pub struct Blob {
    _private: (),
}

/// An array and its shape.
#[derive(Clone, Debug, Default)]
pub struct Array { pub data: Vec<f64>, pub dims: Vec<usize> }

impl Blob {
    pub fn open(_path: &str) -> Result<Blob, String> { todo!() }
    pub fn has(&self, _name: &str) -> bool { todo!() }
    pub fn get(&self, _name: &str) -> Result<Vec<f64>, String> { todo!() }
    pub fn get_array(&self, _name: &str) -> Result<Array, String> { todo!() }
    /// A float16 array's own bytes in the map, and its shape.
    pub fn half_view(&self, _name: &str) -> Option<(&[u8], Vec<usize>)> { todo!() }
    pub fn names(&self) -> Vec<String> { todo!() }
}

pub fn half_to_double(_b: [u8; 2]) -> f64 {
    todo!()
}
