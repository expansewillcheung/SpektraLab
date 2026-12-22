#![forbid(unsafe_code)]
//! A film or paper profile (profile.hpp / profile.cpp).
use super::json::Json;

#[derive(Clone, Debug)]
pub struct DensityCurvesModel {
    pub model_type: String,
    pub n_channels: usize,
    pub n_layers: usize,
    pub centers: Vec<f64>,
    pub amplitudes: Vec<f64>,
    pub sigmas: Vec<f64>,
}

impl Default for DensityCurvesModel {
    fn default() -> Self {
        Self {
            model_type: "cdfs".to_string(),
            n_channels: 0,
            n_layers: 0,
            centers: Default::default(),
            amplitudes: Default::default(),
            sigmas: Default::default(),
        }
    }
}

#[derive(Clone, Debug)]
pub struct EdrToneMap {
    pub version: i32,
    pub domain_log2_y: [f64; 2],
    pub toe_y: f64,
    pub shoulder_y: f64,
    pub target_log2_y: Vec<f64>,
}

impl Default for EdrToneMap {
    fn default() -> Self {
        Self {
            version: 0,
            domain_log2_y: [0.0, 0.0],
            toe_y: 0.0,
            shoulder_y: 1.0,
            target_log2_y: Default::default(),
        }
    }
}

#[derive(Clone, Debug)]
pub struct ProfileInfo {
    pub stock: String,
    pub name: String,
    pub type_: String,
    pub support: String,
    pub stage: String,
    pub use_: String,
    pub antihalation: String,
    pub target_print: String,
    pub channel_model: String,
    pub densitometer: String,
    pub log_sensitivity_density_over_min: f64,
    pub reference_illuminant: String,
    pub viewing_illuminant: String,
    pub base_stock: String,
}

impl Default for ProfileInfo {
    fn default() -> Self {
        Self {
            stock: Default::default(),
            name: Default::default(),
            type_: "negative".to_string(),
            support: "film".to_string(),
            stage: "filming".to_string(),
            use_: "still".to_string(),
            antihalation: "weak".to_string(),
            target_print: Default::default(),
            channel_model: "color".to_string(),
            densitometer: "status_M".to_string(),
            log_sensitivity_density_over_min: 0.2,
            reference_illuminant: "D55".to_string(),
            viewing_illuminant: "D50".to_string(),
            base_stock: Default::default(),
        }
    }
}

#[derive(Clone, Debug)]
pub struct ProfileData {
    pub wavelengths: Vec<f64>,
    pub log_sensitivity: Vec<f64>,
    pub adaptation_window_params: Vec<f64>,
    pub adaptation_surface_params: Vec<f64>,
    pub adaptation_surface_rows: usize,
    pub adaptation_surface_cols: usize,
    pub channel_density: Vec<f64>,
    pub base_density: Vec<f64>,
    pub midscale_neutral_density: Vec<f64>,
    pub log_exposure: Vec<f64>,
    pub density_curves: Vec<f64>,
    pub density_curves_layers: Vec<f64>,
    pub n_exposure: usize,
    pub model: DensityCurvesModel,
    pub edr_tone_map: EdrToneMap,
}

impl Default for ProfileData {
    fn default() -> Self {
        Self {
            wavelengths: Default::default(),
            log_sensitivity: Default::default(),
            adaptation_window_params: Default::default(),
            adaptation_surface_params: Default::default(),
            adaptation_surface_rows: 0,
            adaptation_surface_cols: 0,
            channel_density: Default::default(),
            base_density: Default::default(),
            midscale_neutral_density: Default::default(),
            log_exposure: Default::default(),
            density_curves: Default::default(),
            density_curves_layers: Default::default(),
            n_exposure: 0,
            model: Default::default(),
            edr_tone_map: Default::default(),
        }
    }
}

#[derive(Clone, Debug)]
pub struct Profile {
    pub info: ProfileInfo,
    pub data: ProfileData,
    pub normalized_curves: Vec<f64>,
    pub density_min: [f64; 3],
    pub density_max: [f64; 3],
}

impl Default for Profile {
    fn default() -> Self {
        Self {
            info: Default::default(),
            data: Default::default(),
            normalized_curves: Default::default(),
            density_min: [0.0, 0.0, 0.0],
            density_max: [0.0, 0.0, 0.0],
        }
    }
}

impl EdrToneMap {
    pub fn available(&self) -> bool { self.version == 1 && self.target_log2_y.len() >= 2 }
}
impl ProfileInfo {
    pub fn is_positive(&self) -> bool { self.type_ == "positive" }
}
impl Profile {
    pub fn load(_path: &str) -> Result<Profile, String> { todo!() }
    pub fn from_json(_root: &Json) -> Result<Profile, String> { todo!() }
}

pub fn load_profile(_resources_dir: &str, _stock: &str) -> Result<Profile, String> {
    todo!()
}
