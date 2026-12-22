#![forbid(unsafe_code)]
//! HDR's gain curve, family A (hdr_curves.hpp / hdr_curves.cpp).

pub const HDR_KAPPA: f64 = 1.0;
pub const HDR_RHO_MAX: f64 = 2.0;
pub const HDR_DETAIL_CLAMP: f64 = 0.10;
pub const HDR_SMOOTHING_STOPS: f64 = 0.12;
pub const HDR_KNEE_FRACTION: f64 = 0.8;
pub const HDR_BLEND_STOPS: f64 = 1.0;
pub const HDR_EASE_STOPS: f64 = 0.75;
pub const HDR_DEFAULT_HEADROOM: f64 = 4.0;
pub const HDR_MAX_HEADROOM: f64 = 16.0;
pub const HDR_MIN_HEADROOM: f64 = 1.0001;
pub const HDR_MIN_GAMMA0: f64 = 0.1;
pub const HDR_SAMPLES: usize = 256;
pub const HDR_DOMAIN_LO: f64 = -12.0;
pub const HDR_DOMAIN_HI: f64 = 0.0;
pub const HDR_GRID_LO: f64 = -6.0;
pub const HDR_GRID_HI: f64 = 8.0;
pub const HDR_GRID_SAMPLES: usize = 561;
pub const HDR_CURVE_VERSION: &str = "hdr_curve v1 (family A: knee 0.8 gamma0, 1 EV smoothstep, straight bridge Y_w -> H at Y = 1; ease_top 0.75 EV at clip_ev; Ks sigma 0.12 stop, kappa 1.0, rho_max 2.0, tau 0.10)";

#[derive(Clone, Debug)]
pub struct HdrCurve {
    pub domain_log2_y: [f64; 2],
    pub headroom: f64,
    pub log2_gain: Vec<f64>,
}

impl Default for HdrCurve {
    fn default() -> Self {
        Self {
            domain_log2_y: [HDR_DOMAIN_LO, HDR_DOMAIN_HI],
            headroom: 1.0,
            log2_gain: Default::default(),
        }
    }
}

#[derive(Clone, Debug)]
pub struct HdrTables {
    pub ks: Vec<f32>,
    pub slope: Vec<f32>,
    pub lo: f64,
    pub hi: f64,
    pub top: f64,
}

impl Default for HdrTables {
    fn default() -> Self {
        Self {
            ks: Default::default(),
            slope: Default::default(),
            lo: 0.0,
            hi: 0.0,
            top: 0.0,
        }
    }
}

#[derive(Clone, Debug)]
pub struct HdrFamilyA {
    pub y_white: f64,
    pub gamma0: f64,
    pub knee_ev: f64,
    pub knee_log2_y: f64,
    pub delta: f64,
    pub eased: bool,
    pub ev: Vec<f64>,
    pub log2_y: Vec<f64>,
    pub log2_y_hdr: Vec<f64>,
    pub curve: HdrCurve,
}

impl Default for HdrFamilyA {
    fn default() -> Self {
        Self {
            y_white: 0.0,
            gamma0: 0.0,
            knee_ev: 0.0,
            knee_log2_y: 0.0,
            delta: 0.0,
            eased: false,
            ev: Default::default(),
            log2_y: Default::default(),
            log2_y_hdr: Default::default(),
            curve: Default::default(),
        }
    }
}

pub fn hdr_derive_tables(_curve: &HdrCurve, _sigma_stops: f64) -> HdrTables {
    todo!()
}

pub fn hdr_family_a(_ramp_ev: &[f64], _ramp_y: &[f64], _headroom: f64, _clip_ev: Option<f64>) -> Result<HdrFamilyA, String> {
    todo!()
}
