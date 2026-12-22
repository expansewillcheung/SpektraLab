//! What the edge print, the DX code and the date back draw, and its coverage (overscan.cpp's
//! `imprint_groups`, the dot faces, `rasterise`; Apple's half draws with Core Text).
use super::OverscanLayout;
use crate::core::params::Params;

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum OpKind { #[default] Text, Poly, Circle }

/// One drawing op, in film millimetres (s along, t across, t down). `Circle`: `pts` = {s, t}, radius = `size_mm`.
#[derive(Clone, Debug)]
pub struct Op {
    pub kind: OpKind,
    pub text: String,
    pub font: &'static str,
    pub size_mm: f64,
    pub s: f64,
    pub t: f64,
    pub rot_deg: f64,
    pub tracking_mm: f64,
    pub skew: f64,
    pub hscale: f64,
    pub scale_advances: bool,
    pub pts: Vec<f64>,
    pub gain: f64,
}
impl Default for Op {
    fn default() -> Self {
        Op { kind: OpKind::Text, text: String::new(), font: "HelveticaNeue-Bold", size_mm: 1.0, s: 0.0, t: 0.0, rot_deg: 0.0,
             tracking_mm: 0.0, skew: 0.0, hscale: 1.0, scale_advances: false, pts: Vec::new(), gain: 1.0 }
    }
}
#[derive(Clone, Debug)]
pub struct Group {
    pub factory: bool,
    pub ops: Vec<Op>,
    pub exposure: [f64; 3],
    pub blur_mm: f64,
    pub tail_mm: f64,
    pub tail_w: f64,
}
impl Default for Group {
    fn default() -> Self { Group { factory: true, ops: Vec::new(), exposure: [0.0; 3], blur_mm: 0.0, tail_mm: 0.0, tail_w: 0.0 } }
}

/// A group's coverage on the part of the canvas it touches.
#[derive(Clone, Debug, Default)]
pub struct Raster { pub cov: Vec<f32>, pub x0: i32, pub y0: i32, pub w: i32, pub h: i32 }

pub fn imprint_groups(_l: &OverscanLayout, _params: &Params, _frame_w_mm: f64, _frame_h_mm: f64) -> Vec<Group> { todo!() }
/// `None` when the group touches nothing of the canvas, where the C++ says so that way.
pub fn rasterise(_l: &OverscanLayout, _g: &Group) -> Result<Option<Raster>, String> { todo!() }
