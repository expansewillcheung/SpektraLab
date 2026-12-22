#![forbid(unsafe_code)]
//! Scan HDR's model of the film (scan_hdr.hpp / scan_hdr.cpp).

#[derive(Clone, Debug)]
pub struct ScanHdrModel {
    pub active: bool,
    pub headroom: f64,
    pub stretch: bool,
    pub output_scale: f64,
    pub y_white: f64,
    pub y_target: f64,
    pub y_reached: f64,
    pub tint: f64,
    pub lift: [f64; 3],
    pub knee: [f64; 3],
    pub delta: [f64; 3],
    pub shifted_ok: [bool; 3],
    pub density_at_knee: [f64; 3],
    pub density_min: [f64; 3],
    pub hdr_min: [f64; 3],
    pub develop: Vec<f64>,
}

impl Default for ScanHdrModel {
    fn default() -> Self {
        Self {
            active: false,
            headroom: 0.0,
            stretch: false,
            output_scale: 1.0,
            y_white: 0.0,
            y_target: 0.0,
            y_reached: 0.0,
            tint: 0.0,
            lift: [0.0, 0.0, 0.0],
            knee: [0.0, 0.0, 0.0],
            delta: [0.0, 0.0, 0.0],
            shifted_ok: [false, false, false],
            density_at_knee: [0.0, 0.0, 0.0],
            density_min: [0.0, 0.0, 0.0],
            hdr_min: [0.0, 0.0, 0.0],
            develop: Default::default(),
        }
    }
}

impl ScanHdrModel {
    pub const VERSION: &'static str = "scan_hdr v1 (family A, kappa 0.8, one-stop blend, per-layer lift in the scan, neutral lamp)";
    pub const KAPPA: f64 = 0.8;
    pub const PAGE_WHITE: f64 = 0.98;
}

pub fn scan_hdr_shift(_log_exposure: &[f64], _curves: &[f64], _model: &mut ScanHdrModel) -> Result<(), String> {
    todo!()
}

pub fn scan_hdr_lift(_curves: &[f64], _scan_xyz: &dyn Fn([f64; 3]) -> [f64; 3], _model: &mut ScanHdrModel) -> Result<(), String> {
    todo!()
}

pub fn scan_hdr_scan_table(_model: &ScanHdrModel) -> [f64; 6] {
    todo!()
}
