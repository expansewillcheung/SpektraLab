//! The marks' rasteriser and its fonts, off Apple (edge_raster.cpp, and what it used of stb_truetype).

#[derive(Clone, Copy, Debug)]
pub struct Affine { pub a: f64, pub b: f64, pub c: f64, pub d: f64, pub e: f64, pub f: f64 }
impl Default for Affine { fn default() -> Self { Affine { a: 1.0, b: 0.0, c: 0.0, d: 1.0, e: 0.0, f: 0.0 } } }
impl Affine {
    pub fn apply(&self, _x: f64, _y: f64) -> (f64, f64) { todo!() }
    pub fn then(&self, _o: &Affine) -> Affine { todo!() }
}

pub struct Bitmap { _private: () }
impl Bitmap {
    pub fn new(_w: i32, _h: i32) -> Bitmap { todo!() }
    pub fn fill_polygon(&mut self, _xy: &[f64], _m: &Affine, _gain: f64) { todo!() }
    pub fn fill_ellipse(&mut self, _cx: f64, _cy: f64, _rx: f64, _ry: f64, _m: &Affine, _gain: f64) { todo!() }
    #[allow(clippy::too_many_arguments)]
    pub fn fill_text(&mut self, _font: &str, _size: f64, _text: &str, _tracking: f64, _glyph_x: f64, _m: &Affine, _gain: f64) -> Result<(), String> { todo!() }
    pub fn coverage(&self) -> Vec<f32> { todo!() }
}
pub fn text_width(_font: &str, _size: f64, _text: &str, _tracking: f64) -> f64 { todo!() }
pub fn soften(_img: &mut [f32], _w: i32, _h: i32, _k: &[f32]) { todo!() }
