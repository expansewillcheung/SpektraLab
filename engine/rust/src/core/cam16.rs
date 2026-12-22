#![forbid(unsafe_code)]
//! CAM16-UCS and the C_max table the gamut kernel reads (cam16.hpp, cam16_bake.hpp / cam16.cpp).
use super::colour::Colour;
use super::numeric::Mat3;

pub const CAM16_LA: f64 = 64.0;
pub const CAM16_YB: f64 = 20.0;
pub const CAM16_F: f64 = 1.0;
pub const CAM16_C: f64 = 0.69;
pub const CAM16_NC: f64 = 1.0;
pub const CMAX_NL: usize = 64;
pub const CMAX_NH: usize = 720;
pub const CMAX_N_BISECT: i32 = 18;

#[derive(Clone, Debug)]
pub struct Cam16Setup {
    pub n: f64,
    pub f_l: f64,
    pub n_bb: f64,
    pub n_cb: f64,
    pub z: f64,
    pub a_w: f64,
    pub c: f64,
    pub n_c: f64,
    pub d_rgb: [f64; 3],
    pub m_to_xyz: Mat3,
    pub m_to_rgb: Mat3,
    pub white_jp: f64,
    pub l_grid: Vec<f64>,
    pub h_grid: Vec<f64>,
    pub c_max_table: Vec<f64>,
}

impl Default for Cam16Setup {
    fn default() -> Self {
        Self {
            n: 0.0,
            f_l: 0.0,
            n_bb: 0.0,
            n_cb: 0.0,
            z: 0.0,
            a_w: 0.0,
            c: CAM16_C,
            n_c: CAM16_NC,
            d_rgb: [1.0, 1.0, 1.0],
            m_to_xyz: Default::default(),
            m_to_rgb: Default::default(),
            white_jp: 0.0,
            l_grid: Default::default(),
            h_grid: Default::default(),
            c_max_table: Default::default(),
        }
    }
}

pub fn cam16_setup(_xyz_w: [f64; 3], _l_a: f64, _y_b: f64) -> Cam16Setup {
    todo!()
}

pub fn xyz_to_cam16ucs(_st: &Cam16Setup, _xyz: [f64; 3]) -> [f64; 3] {
    todo!()
}

pub fn cam16ucs_to_xyz(_st: &Cam16Setup, _jab: [f64; 3]) -> [f64; 3] {
    todo!()
}

/// `baked_dir` "" when there is none.
pub fn cam16_setup_for(_colour: &Colour, _output_color_space: &str, _baked_dir: &str) -> Result<Cam16Setup, String> {
    todo!()
}

pub fn reinhard_knee(_d: f64, _threshold: f64, _limit: f64, _power: f64) -> f64 {
    todo!()
}
