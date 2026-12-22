#![forbid(unsafe_code)]
//! Scene Latitude: the mapping and its fit (latitude_fit.hpp / latitude_fit.cpp).
use super::params::SceneLatitudeParams;

pub const MIDGRAY: f64 = 0.184;
pub const DOMAIN_STOPS: f64 = 24.0;
pub const MIN_ROOM: f64 = 0.5;

#[derive(Clone, Debug)]
pub struct Medium {
    pub ev: Vec<f64>,
    pub y: Vec<f64>,
    pub y_black: f64,
    pub y_white: f64,
    pub shadow_ev: f64,
    pub highlight_ev: f64,
    pub valid: bool,
}

impl Default for Medium {
    fn default() -> Self {
        Self {
            ev: Default::default(),
            y: Default::default(),
            y_black: 0.0,
            y_white: 0.0,
            shadow_ev: 0.0,
            highlight_ev: 0.0,
            valid: false,
        }
    }
}

#[derive(Clone, Debug)]
pub struct SceneStats {
    pub p01: f64,
    pub p1: f64,
    pub p50: f64,
    pub p99: f64,
    pub p999: f64,
    pub histogram: Vec<f64>,
    pub channel_histogram: [Vec<f64>; 3],
    pub samples: usize,
}

impl Default for SceneStats {
    fn default() -> Self {
        Self {
            p01: 0.0,
            p1: 0.0,
            p50: 0.0,
            p99: 0.0,
            p999: 0.0,
            histogram: Default::default(),
            channel_histogram: Default::default(),
            samples: 0,
        }
    }
}

#[derive(Clone, Debug)]
pub struct Side {
    pub on: bool,
    pub pull_back: f64,
    pub minimum: f64,
    pub extreme: f64,
    pub boundary: f64,
    pub knee: f64,
    pub room: f64,
    pub landing: f64,
    pub slope: f64,
}

impl Default for Side {
    fn default() -> Self {
        Self {
            on: false,
            pull_back: 0.0,
            minimum: 0.0,
            extreme: 0.0,
            boundary: 0.0,
            knee: 0.0,
            room: 0.0,
            landing: 0.0,
            slope: 0.0,
        }
    }
}

#[derive(Clone, Debug)]
pub struct FitIssue {
    pub code: String,
    pub side: String,
    pub message: String,
}

impl Default for FitIssue {
    fn default() -> Self {
        Self {
            code: Default::default(),
            side: Default::default(),
            message: Default::default(),
        }
    }
}

#[derive(Clone, Debug)]
pub struct Fit {
    pub params: SceneLatitudeParams,
    pub highlight: Side,
    pub shadow: Side,
    pub core: Option<f64>,
    pub issues: Vec<FitIssue>,
    pub warnings: Vec<FitIssue>,
}

impl Default for Fit {
    fn default() -> Self {
        Self {
            params: Default::default(),
            highlight: Default::default(),
            shadow: Default::default(),
            core: Default::default(),
            issues: Default::default(),
            warnings: Default::default(),
        }
    }
}

#[derive(Clone, Debug)]
pub struct Extremes {
    pub shadow_p1: bool,
    pub highlight_p99: bool,
}

impl Default for Extremes {
    fn default() -> Self {
        Self {
            shadow_p1: false,
            highlight_p99: false,
        }
    }
}

#[derive(Clone, Debug)]
pub struct Suggestion {
    pub highlight_pull_back: f64,
    pub shadow_pull_back: f64,
    pub margin_used: f64,
    pub found: bool,
}

impl Default for Suggestion {
    fn default() -> Self {
        Self {
            highlight_pull_back: 0.0,
            shadow_pull_back: 0.0,
            margin_used: 0.0,
            found: false,
        }
    }
}

impl SceneStats {
    pub const BINS: usize = 128;
    pub const LO: f64 = -16.0;
    pub const HI: f64 = 16.0;
}
impl Fit {
    pub fn valid(&self) -> bool { self.issues.is_empty() }
}

pub fn mapped(e: f64, p: &SceneLatitudeParams) -> f64 { e + delta(e, p) }

pub fn delta(_e: f64, _p: &SceneLatitudeParams) -> f64 {
    todo!()
}

pub fn slope(_e: f64, _p: &SceneLatitudeParams) -> f64 {
    todo!()
}

pub fn solve_knee(_a: f64, _c: f64, _n: f64, _m: f64) -> Option<f64> {
    todo!()
}

pub fn read_boundaries(_m: &mut Medium) -> Result<(), String> {
    todo!()
}

pub fn scene_stats(_e: Vec<f64>) -> SceneStats {
    todo!()
}

pub fn stop_histogram(_e: &[f64]) -> Vec<f64> {
    todo!()
}

pub fn placed_histogram(_scene: &SceneStats, _p: &SceneLatitudeParams) -> Vec<f64> {
    todo!()
}

pub fn fit(_medium: &Medium, _scene: &SceneStats, _highlight_pull_back: f64, _shadow_pull_back: f64, _base: &SceneLatitudeParams, _at: Extremes) -> Fit {
    todo!()
}

pub fn suggest(_medium: &Medium, _scene: &SceneStats, _margin: f64, _base: &SceneLatitudeParams, _at: Extremes) -> Suggestion {
    todo!()
}
