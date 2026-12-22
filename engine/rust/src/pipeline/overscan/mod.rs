#![forbid(unsafe_code)]
//! The film edge, light leaks and the date back: layout and kernels (overscan.cpp, but for the marks).
use super::Pipeline;
#[allow(unused_imports)]
use super::Image;

pub mod marks;
pub mod tables;

#[derive(Clone, Debug)]
pub struct OverscanLayout {
    pub valid: bool,
    pub format: String,
    pub px: f64,
    pub frame_w: u32,
    pub frame_h: u32,
    pub canvas_w: u32,
    pub canvas_h: u32,
    pub vertical: bool,
    pub gate_s0: f64,
    pub gate_t0: f64,
    pub gate_along: f64,
    pub gate_across: f64,
    pub pair_adv: f64,
    pub corner: f64,
    pub penumbra: f64,
    pub wob_a: [[f64; 3]; 4],
    pub wob_ph: [[f64; 3]; 4],
    pub film_w: f64,
    pub a: [f64; 4],
    pub cu: f64,
    pub cv: f64,
    pub cs: f64,
    pub ct: f64,
    pub scan_rot: f64,
    pub perforated: bool,
    pub perf_pitch: f64,
    pub perf_w: f64,
    pub perf_h: f64,
    pub perf_edge: f64,
    pub perf_r: f64,
    pub perf_phase: f64,
    pub fog_amp: f64,
    pub fog_width: f64,
    pub fog_period: f64,
    pub fog_seed: u32,
    pub leaks: Vec<Leak>,
    pub fog_rgb: [f64; 3],
    pub date_rgb: [f64; 3],
    pub edge_rgb: [f64; 3],
    pub hole_cmy: [f64; 3],
    pub flare_amp: f64,
    pub flare_width: f64,
    pub gate_family: String,
    pub gate_r: [f64; 4],
    pub quads: Vec<Quad>,
    pub rough_amp: f64,
    pub rough_period: f64,
    pub rough_seed: u32,
    pub top_recess: f64,
    pub holes_light: bool,
    pub carrier_open: bool,
    pub carrier_none: bool,
    pub light_rgb: [f64; 3],
    pub light_fall: f64,
    pub light_dir: f64,
    pub perf_seed: u32,
    pub wall_t: f64,
    pub wall_tilt: [f64; 2],
    pub wall_parallax: f64,
    pub base_rgb: [f64; 3],
    pub wall_glow: f64,
    pub wall_scatter: f64,
    pub holes: bool,
    pub perf_dt: f64,
    pub cine: bool,
    pub perf_shape: i32,
    pub perf_rows: i32,
    pub perf_rmin: f64,
    pub perf_rmax: f64,
    pub perf_jit: f64,
    pub nb_prev: f64,
    pub nb_next: f64,
    pub falloff: f64,
    pub falloff_f: f64,
    pub falloff_n: f64,
    pub leak: BigLeak,
    pub leak_rear_rgb: [f64; 3],
    pub leak_front_rgb: [f64; 3],
    pub stripes: bool,
    pub stripe_g_rgb: [f64; 3],
    pub stripe_r_rgb: [f64; 3],
}

impl Default for OverscanLayout {
    fn default() -> Self {
        Self {
            valid: false,
            format: Default::default(),
            px: 0.0,
            frame_w: 0,
            frame_h: 0,
            canvas_w: 0,
            canvas_h: 0,
            vertical: false,
            gate_s0: 0.0,
            gate_t0: 0.0,
            gate_along: 0.0,
            gate_across: 0.0,
            pair_adv: 0.0,
            corner: 0.0,
            penumbra: 0.0,
            wob_a: [[0.0; 3]; 4],
            wob_ph: [[0.0; 3]; 4],
            film_w: 0.0,
            a: [1.0, 0.0, 0.0, 1.0],
            cu: 0.0,
            cv: 0.0,
            cs: 0.0,
            ct: 0.0,
            scan_rot: 0.0,
            perforated: false,
            perf_pitch: 0.0,
            perf_w: 0.0,
            perf_h: 0.0,
            perf_edge: 0.0,
            perf_r: 0.0,
            perf_phase: 0.0,
            fog_amp: 0.0,
            fog_width: 0.5,
            fog_period: 8.0,
            fog_seed: 0,
            leaks: Default::default(),
            fog_rgb: [1.0, 1.0, 1.0],
            date_rgb: [1.0, 1.0, 0.0],
            edge_rgb: [1.0, 1.0, 0.0],
            hole_cmy: [0.0, 0.0, 0.0],
            flare_amp: 0.0,
            flare_width: 0.05,
            gate_family: Default::default(),
            gate_r: [0.0, 0.0, 0.0, 0.0],
            quads: Default::default(),
            rough_amp: 0.0,
            rough_period: 0.15,
            rough_seed: 0,
            top_recess: 0.0,
            holes_light: false,
            carrier_open: false,
            carrier_none: false,
            light_rgb: [1.0, 1.0, 1.0],
            light_fall: 0.0,
            light_dir: 0.0,
            perf_seed: 0,
            wall_t: 0.13,
            wall_tilt: [0.0, 0.0],
            wall_parallax: 0.0,
            base_rgb: [1.0, 1.0, 1.0],
            wall_glow: 0.0,
            wall_scatter: 0.02,
            holes: false,
            perf_dt: 0.0,
            cine: false,
            perf_shape: 0,
            perf_rows: 0,
            perf_rmin: 0.0,
            perf_rmax: 0.0,
            perf_jit: 0.0,
            nb_prev: 0.0,
            nb_next: 0.0,
            falloff: 0.0,
            falloff_f: 50.0,
            falloff_n: 4.0,
            leak: Default::default(),
            leak_rear_rgb: [1.0, 0.0, 0.0],
            leak_front_rgb: [1.0, 1.0, 1.0],
            stripes: false,
            stripe_g_rgb: [0.0, 1.0, 0.0],
            stripe_r_rgb: [1.0, 0.0, 0.0],
        }
    }
}

#[derive(Clone, Debug)]
pub struct Leak {
    pub s: f64,
    pub side: i32,
    pub amp: f64,
    pub sig_s: f64,
    pub sig_t: f64,
}

impl Default for Leak {
    fn default() -> Self {
        Self {
            s: 0.0,
            side: 0,
            amp: 0.0,
            sig_s: 1.0,
            sig_t: 1.0,
        }
    }
}

#[derive(Clone, Debug)]
pub struct Quad {
    pub pts: [f64; 8],
    pub round: f64,
    pub sign: f64,
}

impl Default for Quad {
    fn default() -> Self {
        Self {
            pts: [0.0; 8],
            round: 0.0,
            sign: 1.0,
        }
    }
}

#[derive(Clone, Debug)]
pub struct BigLeak {
    pub kind: i32,
    pub amp: f64,
    pub sc: f64,
    pub st: f64,
    pub edge: i32,
    pub sig_a: f64,
    pub sig_b: f64,
    pub dir: f64,
    pub tilt: f64,
    pub front: f64,
    pub lambda: f64,
    pub len: f64,
    pub core: f64,
    pub e_amp: f64,
    pub e_front: f64,
    pub e_str: [f64; 2],
    pub e_len: [f64; 2],
    pub e_und: [f64; 2],
    pub e_k: [f64; 2],
    pub e_ph: [f64; 4],
    pub e_jit: f64,
    pub e_core: f64,
    pub e_p0: f64,
    pub e_p1: f64,
    pub e_pa: f64,
    pub e_shift: f64,
}

impl Default for BigLeak {
    fn default() -> Self {
        Self {
            kind: 0,
            amp: 0.0,
            sc: 0.0,
            st: 0.0,
            edge: 0,
            sig_a: 1.0,
            sig_b: 1.0,
            dir: 1.0,
            tilt: 0.0,
            front: 0.0,
            lambda: 30.0,
            len: 10.0,
            core: 1.0,
            e_amp: 0.0,
            e_front: 0.0,
            e_str: [0.0, 0.0],
            e_len: [1.0, 1.0],
            e_und: [0.0, 0.0],
            e_k: [0.0, 0.0],
            e_ph: [0.0, 0.0, 0.0, 0.0],
            e_jit: 0.0,
            e_core: 0.3,
            e_p0: 0.0,
            e_p1: 0.0,
            e_pa: 0.0,
            e_shift: 0.0,
        }
    }
}

impl Pipeline {
    pub(crate) fn node_overscan(&mut self, _input: &Image) -> Result<Image, String> { todo!() }
    pub(crate) fn node_overscan_film_present(&mut self, _input: &Image) -> Result<Image, String> { todo!() }
    pub(crate) fn node_overscan_light(&mut self, _input: &Image) -> Result<Image, String> { todo!() }
    pub(crate) fn overscan_wanted(&self) -> bool { todo!() }
    pub(crate) fn overscan_gate_long_mm(&self) -> f64 { todo!() }
    /// (0, 0) when no canvas was laid out.
    pub fn overscan_frame(&self) -> (u32, u32) { todo!() }
    pub fn set_overscan_frame(&mut self, _frame_w: u32, _frame_h: u32) -> Result<(), String> { todo!() }
    pub fn overscan_geometry_json(&self) -> String { todo!() }
    pub fn overscan_formats_json() -> String { todo!() }
}

