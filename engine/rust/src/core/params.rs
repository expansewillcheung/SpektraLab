#![forbid(unsafe_code)]
//! The parameter tree and its wire schema (params.hpp / params.cpp).
use super::json::Json;
use super::profile::Profile;

#[derive(Clone, Debug)]
pub struct GrainParams {
    pub active: bool,
    pub sublayers_active: bool,
    pub particle_area_um2: f64,
    pub particle_scale: [f64; 3],
    pub particle_scale_layers: [f64; 3],
    pub density_min: [f64; 3],
    pub uniformity: [f64; 3],
    pub blur: f64,
    pub blur_dye_clouds_um: f64,
    pub micro_structure: [f64; 2],
    pub n_sub_layers: i32,
    pub amount: f64,
    pub softness_um: f64,
}

impl Default for GrainParams {
    fn default() -> Self {
        Self {
            active: true,
            sublayers_active: true,
            particle_area_um2: 0.2,
            particle_scale: [1.6, 1.6, 3.2],
            particle_scale_layers: [2.0, 1.0, 0.5],
            density_min: [0.03, 0.03, 0.03],
            uniformity: [0.97, 0.99, 0.97],
            blur: 0.65,
            blur_dye_clouds_um: 1.0,
            micro_structure: [0.2, 30.0],
            n_sub_layers: 1,
            amount: 1.0,
            softness_um: 0.0,
        }
    }
}

#[derive(Clone, Debug)]
pub struct HalationParams {
    pub active: bool,
    pub scatter_amount: f64,
    pub scatter_spatial_scale: f64,
    pub halation_amount: f64,
    pub antihalation_removed: bool,
    pub halation_spatial_scale: f64,
    pub scatter_core_um: [f64; 3],
    pub scatter_tail_um: [f64; 3],
    pub scatter_tail_weight: [f64; 3],
    pub boost_ev: f64,
    pub boost_range: f64,
    pub protect_ev: f64,
    pub halation_strength: [f64; 3],
    pub halation_first_sigma_um: [f64; 3],
    pub halation_n_bounces: i32,
    pub halation_bounce_decay: f64,
    pub halation_renormalize: bool,
    pub back_reflection: bool,
    pub base_thickness_um: f64,
    pub headroom_ev: f64,
    pub headroom_from_ev: f64,
    pub headroom_to_ev: f64,
}

impl Default for HalationParams {
    fn default() -> Self {
        Self {
            active: true,
            scatter_amount: 1.0,
            scatter_spatial_scale: 1.0,
            halation_amount: 1.0,
            antihalation_removed: false,
            halation_spatial_scale: 1.0,
            scatter_core_um: [2.2, 2.0, 1.6],
            scatter_tail_um: [9.3, 9.7, 9.1],
            scatter_tail_weight: [0.78, 0.65, 0.67],
            boost_ev: 0.0,
            boost_range: 0.3,
            protect_ev: 4.0,
            halation_strength: [0.05, 0.015, 0.0],
            halation_first_sigma_um: [65.0, 65.0, 65.0],
            halation_n_bounces: 3,
            halation_bounce_decay: 0.5,
            halation_renormalize: true,
            back_reflection: false,
            base_thickness_um: 120.0,
            headroom_ev: 4.0,
            headroom_from_ev: 1.5,
            headroom_to_ev: 2.5,
        }
    }
}

#[derive(Clone, Debug)]
pub struct DirCouplersParams {
    pub active: bool,
    pub amount: f64,
    pub inhibition_samelayer: f64,
    pub inhibition_interlayer: f64,
    pub gamma_samelayer_rgb: [f64; 3],
    pub gamma_interlayer_r_to_gb: [f64; 2],
    pub gamma_interlayer_g_to_rb: [f64; 2],
    pub gamma_interlayer_b_to_rg: [f64; 2],
    pub diffusion_size_um: f64,
    pub diffusion_tail_um: f64,
    pub diffusion_tail_weight: f64,
}

impl Default for DirCouplersParams {
    fn default() -> Self {
        Self {
            active: true,
            amount: 1.0,
            inhibition_samelayer: 1.0,
            inhibition_interlayer: 1.0,
            gamma_samelayer_rgb: [0.341, 0.324, 0.273],
            gamma_interlayer_r_to_gb: [0.355, 0.305],
            gamma_interlayer_g_to_rb: [0.154, 0.358],
            gamma_interlayer_b_to_rg: [0.171, 0.225],
            diffusion_size_um: 20.0,
            diffusion_tail_um: 200.0,
            diffusion_tail_weight: 0.06,
        }
    }
}

#[derive(Clone, Debug)]
pub struct GlareParams {
    pub active: bool,
    pub percent: f64,
    pub roughness: f64,
    pub blur: f64,
    pub amount: f64,
}

impl Default for GlareParams {
    fn default() -> Self {
        Self {
            active: true,
            percent: 0.03,
            roughness: 0.7,
            blur: 0.5,
            amount: 1.0,
        }
    }
}

#[derive(Clone, Debug)]
pub struct DiffusionFilterParams {
    pub active: bool,
    pub filter_family: String,
    pub strength: f64,
    pub spatial_scale: f64,
    pub halo_warmth: f64,
    pub core_intensity: f64,
    pub core_size: f64,
    pub halo_intensity: f64,
    pub halo_size: f64,
    pub bloom_intensity: f64,
    pub bloom_size: f64,
}

impl Default for DiffusionFilterParams {
    fn default() -> Self {
        Self {
            active: false,
            filter_family: "black_pro_mist".to_string(),
            strength: 0.5,
            spatial_scale: 1.0,
            halo_warmth: 0.0,
            core_intensity: 1.0,
            core_size: 1.0,
            halo_intensity: 1.0,
            halo_size: 1.0,
            bloom_intensity: 1.0,
            bloom_size: 1.0,
        }
    }
}

#[derive(Clone, Debug)]
pub struct PrintCurvesMorphParams {
    pub active: bool,
    pub gamma_factor: f64,
    pub gamma_factor_fast: f64,
    pub gamma_factor_slow: f64,
    pub gamma_factor_red: f64,
    pub gamma_factor_green: f64,
    pub gamma_factor_blue: f64,
    pub developer_exhaustion: f64,
}

impl Default for PrintCurvesMorphParams {
    fn default() -> Self {
        Self {
            active: false,
            gamma_factor: 1.0,
            gamma_factor_fast: 1.0,
            gamma_factor_slow: 1.0,
            gamma_factor_red: 1.0,
            gamma_factor_green: 1.0,
            gamma_factor_blue: 1.0,
            developer_exhaustion: 0.0,
        }
    }
}

#[derive(Clone, Debug)]
pub struct OverscanParams {
    pub active: bool,
    pub format: String,
    pub mode: String,
    pub camera_seed: i32,
    pub frame_seed: i32,
    pub fog: f64,
    pub leaks: f64,
    pub edge_text: String,
    pub f_number: f64,
    pub gate: String,
    pub holes: String,
    pub frame_number: i32,
    pub carrier: String,
    pub pair: bool,
    pub perforation: String,
    pub falloff: f64,
}

impl Default for OverscanParams {
    fn default() -> Self {
        Self {
            active: false,
            format: "135".to_string(),
            mode: "strip".to_string(),
            camera_seed: 1,
            frame_seed: 1,
            fog: 1.0,
            leaks: 0.0,
            edge_text: Default::default(),
            f_number: 0.0,
            gate: "auto".to_string(),
            holes: "white".to_string(),
            frame_number: 0,
            carrier: "none".to_string(),
            pair: false,
            perforation: "none".to_string(),
            falloff: 0.0,
        }
    }
}

#[derive(Clone, Debug)]
pub struct DateImprintParams {
    pub active: bool,
    pub text: String,
    pub text_b: String,
    pub data_text: String,
    pub placement: String,
    pub exposure_ev: f64,
    pub style: String,
    pub size: f64,
    pub corner: String,
    pub inset_x: f64,
    pub inset_y: f64,
    pub data_placement: String,
    pub data_leader: String,
}

impl Default for DateImprintParams {
    fn default() -> Self {
        Self {
            active: false,
            text: Default::default(),
            text_b: Default::default(),
            data_text: Default::default(),
            placement: "frame".to_string(),
            exposure_ev: 5.5,
            style: "lcd".to_string(),
            size: 1.0,
            corner: "br".to_string(),
            inset_x: 3.0,
            inset_y: 2.4,
            data_placement: "gap".to_string(),
            data_leader: Default::default(),
        }
    }
}

#[derive(Clone, Debug)]
pub struct LeakParams {
    pub kind: String,
    pub amount: f64,
    pub rate: f64,
    pub front: f64,
    pub seed: i32,
    pub edge: f64,
}

impl Default for LeakParams {
    fn default() -> Self {
        Self {
            kind: "off".to_string(),
            amount: 1.0,
            rate: 1.0,
            front: -1.0,
            seed: 0,
            edge: 0.0,
        }
    }
}

#[derive(Clone, Debug)]
pub struct FilmRenderParams {
    pub density_curve_gamma: f64,
    pub grain: GrainParams,
    pub halation: HalationParams,
    pub dir_couplers: DirCouplersParams,
    pub glare: GlareParams,
    pub overscan: OverscanParams,
    pub date_imprint: DateImprintParams,
    pub leak: LeakParams,
}

impl Default for FilmRenderParams {
    fn default() -> Self {
        Self {
            density_curve_gamma: 1.0,
            grain: Default::default(),
            halation: Default::default(),
            dir_couplers: Default::default(),
            glare: Default::default(),
            overscan: Default::default(),
            date_imprint: Default::default(),
            leak: Default::default(),
        }
    }
}

#[derive(Clone, Debug)]
pub struct ContrastMaskParams {
    pub active: bool,
    pub highlights: f64,
    pub shadows: f64,
    pub core: f64,
    pub scale: f64,
    pub scheme: String,
}

impl Default for ContrastMaskParams {
    fn default() -> Self {
        Self {
            active: false,
            highlights: 0.0,
            shadows: 0.0,
            core: 1.0,
            scale: 0.03,
            scheme: "gaussian".to_string(),
        }
    }
}

#[derive(Clone, Debug)]
pub struct PrintRenderParams {
    pub glare: GlareParams,
    pub contrast_mask: ContrastMaskParams,
    pub density_curves_morph: PrintCurvesMorphParams,
    pub edr_enabled: bool,
}

impl Default for PrintRenderParams {
    fn default() -> Self {
        Self {
            glare: Default::default(),
            contrast_mask: Default::default(),
            density_curves_morph: Default::default(),
            edr_enabled: false,
        }
    }
}

#[derive(Clone, Debug)]
pub struct SceneLatitudeParams {
    pub active: bool,
    pub norm: String,
    pub highlight_knee: f64,
    pub highlight_room: f64,
    pub shadow_knee: f64,
    pub shadow_room: f64,
    pub rolloff: f64,
    pub max_lift: f64,
    pub split: f64,
    pub b_active: bool,
    pub b_highlight_knee: f64,
    pub b_highlight_room: f64,
    pub b_shadow_knee: f64,
    pub b_shadow_room: f64,
}

impl Default for SceneLatitudeParams {
    fn default() -> Self {
        Self {
            active: false,
            norm: "power".to_string(),
            highlight_knee: 2.0,
            highlight_room: 0.0,
            shadow_knee: -2.0,
            shadow_room: 0.0,
            rolloff: 2.0,
            max_lift: 4.0,
            split: 0.0,
            b_active: false,
            b_highlight_knee: 2.0,
            b_highlight_room: 0.0,
            b_shadow_knee: -2.0,
            b_shadow_room: 0.0,
        }
    }
}

#[derive(Clone, Debug)]
pub struct LensAberrationParams {
    pub active: bool,
    pub field_curvature_um: f64,
    pub astigmatism_um: f64,
    pub field_exponent: f64,
    pub sharp_radius: f64,
    pub coma_um: f64,
    pub spherical_amount: f64,
    pub spherical_um: f64,
    pub lateral_ca_r: f64,
    pub lateral_ca_b: f64,
    pub loca_um: f64,
    pub loca_sign: String,
    pub loca_highlight_gate: f64,
}

impl Default for LensAberrationParams {
    fn default() -> Self {
        Self {
            active: false,
            field_curvature_um: 0.0,
            astigmatism_um: 0.0,
            field_exponent: 2.0,
            sharp_radius: 0.0,
            coma_um: 0.0,
            spherical_amount: 0.0,
            spherical_um: 60.0,
            lateral_ca_r: 0.0,
            lateral_ca_b: 0.0,
            loca_um: 0.0,
            loca_sign: "purple".to_string(),
            loca_highlight_gate: 1.0,
        }
    }
}

#[derive(Clone, Debug)]
pub struct CameraParams {
    pub exposure_compensation_ev: f64,
    pub auto_exposure: bool,
    pub auto_exposure_method: String,
    pub lens_blur_um: f64,
    pub film_format_mm: f64,
    pub filter_uv: [f64; 3],
    pub filter_ir: [f64; 3],
    pub filter: String,
    pub diffusion_filter: DiffusionFilterParams,
    pub lens_aberrations: LensAberrationParams,
    pub scene_latitude: SceneLatitudeParams,
    pub scene_curve: String,
    pub scene_layers: String,
}

impl Default for CameraParams {
    fn default() -> Self {
        Self {
            exposure_compensation_ev: 0.0,
            auto_exposure: true,
            auto_exposure_method: "center_weighted".to_string(),
            lens_blur_um: 0.0,
            film_format_mm: 35.0,
            filter_uv: [0.0, 410.0, 8.0],
            filter_ir: [0.0, 675.0, 15.0],
            filter: Default::default(),
            diffusion_filter: Default::default(),
            lens_aberrations: Default::default(),
            scene_latitude: Default::default(),
            scene_curve: Default::default(),
            scene_layers: Default::default(),
        }
    }
}

#[derive(Clone, Debug)]
pub struct EnlargerParams {
    pub illuminant: String,
    pub print_exposure: f64,
    pub print_exposure_compensation: bool,
    pub normalize_print_exposure: bool,
    pub y_filter_shift: f64,
    pub m_filter_shift: f64,
    pub filter_shift_scale: f64,
    pub y_filter_neutral: f64,
    pub m_filter_neutral: f64,
    pub c_filter_neutral: f64,
    pub lens_blur: f64,
    pub diffusion_filter: DiffusionFilterParams,
    pub preflash_exposure: f64,
    pub preflash_y_filter_shift: f64,
    pub preflash_m_filter_shift: f64,
}

impl Default for EnlargerParams {
    fn default() -> Self {
        Self {
            illuminant: "TH-KG3".to_string(),
            print_exposure: 1.0,
            print_exposure_compensation: true,
            normalize_print_exposure: true,
            y_filter_shift: 0.0,
            m_filter_shift: 0.0,
            filter_shift_scale: 1.0,
            y_filter_neutral: 55.0,
            m_filter_neutral: 65.0,
            c_filter_neutral: 0.0,
            lens_blur: 0.0,
            diffusion_filter: Default::default(),
            preflash_exposure: 0.0,
            preflash_y_filter_shift: 0.0,
            preflash_m_filter_shift: 0.0,
        }
    }
}

#[derive(Clone, Debug)]
pub struct ScannerParams {
    pub lens_blur: f64,
    pub white_correction: bool,
    pub black_correction: bool,
    pub white_level: f64,
    pub black_level: f64,
    pub unsharp_mask: [f64; 2],
}

impl Default for ScannerParams {
    fn default() -> Self {
        Self {
            lens_blur: 0.0,
            white_correction: false,
            black_correction: false,
            white_level: 0.98,
            black_level: 0.01,
            unsharp_mask: [0.7, 0.7],
        }
    }
}

#[derive(Clone, Debug)]
pub struct GeometryParams {
    pub crop_x: f64,
    pub crop_y: f64,
    pub crop_w: f64,
    pub crop_h: f64,
    pub rotation_deg: f64,
    pub quarter_turns: i32,
    pub flip_h: bool,
    pub flip_v: bool,
}

impl Default for GeometryParams {
    fn default() -> Self {
        Self {
            crop_x: 0.0,
            crop_y: 0.0,
            crop_w: 1.0,
            crop_h: 1.0,
            rotation_deg: 0.0,
            quarter_turns: 0,
            flip_h: false,
            flip_v: false,
        }
    }
}

#[derive(Clone, Debug)]
pub struct IOParams {
    pub input_color_space: String,
    pub input_cctf_decoding: bool,
    pub output_color_space: String,
    pub output_cctf_encoding: bool,
    pub input_gamut_compress: GamutCompressSpec,
    pub output_gamut_compress: GamutCompressSpec,
    pub crop: bool,
    pub crop_center: [f64; 2],
    pub crop_size: [f64; 2],
    pub geometry: GeometryParams,
    pub upscale_factor: f64,
    pub scan_film: bool,
    pub digital_intermediate: bool,
    pub digital_intermediate_blue_compensation: bool,
    pub scan_hdr_headroom: f64,
    pub scan_hdr_stretch: bool,
    pub scan_hdr_output_scale: f64,
    pub preview_long_edge: i32,
}

impl Default for IOParams {
    fn default() -> Self {
        Self {
            input_color_space: "ProPhoto RGB".to_string(),
            input_cctf_decoding: false,
            output_color_space: "ProPhoto RGB".to_string(),
            output_cctf_encoding: true,
            input_gamut_compress: GamutCompressSpec::input_default(),
            output_gamut_compress: GamutCompressSpec::output_default(),
            crop: false,
            crop_center: [0.5, 0.5],
            crop_size: [0.1, 0.1],
            geometry: Default::default(),
            upscale_factor: 1.0,
            scan_film: false,
            digital_intermediate: false,
            digital_intermediate_blue_compensation: false,
            scan_hdr_headroom: 0.0,
            scan_hdr_stretch: false,
            scan_hdr_output_scale: 1.0,
            preview_long_edge: 1600,
        }
    }
}

#[derive(Clone, Debug)]
pub struct SettingsParams {
    pub rgb_to_raw_method: String,
    pub apply_hanatos2025_adaptation_window: bool,
    pub apply_hanatos2025_adaptation_surface: bool,
    pub spectral_gaussian_blur: f64,
    pub use_enlarger_lut: bool,
    pub use_scanner_lut: bool,
    pub lut_resolution: i32,
    pub grain_sampler: String,
    pub working_precision: String,
    pub preview_max_size: i32,
    pub preview_mode: bool,
    pub neutral_print_filters_from_database: bool,
    pub film_seed: i32,
    pub striped: bool,
    pub strip_rows: i32,
    pub strip_budget_bytes: i32,
}

impl Default for SettingsParams {
    fn default() -> Self {
        Self {
            rgb_to_raw_method: "hanatos2025".to_string(),
            apply_hanatos2025_adaptation_window: true,
            apply_hanatos2025_adaptation_surface: false,
            spectral_gaussian_blur: 0.0,
            use_enlarger_lut: false,
            use_scanner_lut: false,
            lut_resolution: 17,
            grain_sampler: "stochastic".to_string(),
            working_precision: "float32".to_string(),
            preview_max_size: 640,
            preview_mode: false,
            neutral_print_filters_from_database: true,
            film_seed: 0,
            striped: false,
            strip_rows: 0,
            strip_budget_bytes: 0,
        }
    }
}

#[derive(Clone, Debug)]
pub struct DebugParams {
    pub deactivate_spatial_effects: bool,
    pub deactivate_stochastic_effects: bool,
    pub lut_mode: bool,
}

impl Default for DebugParams {
    fn default() -> Self {
        Self {
            deactivate_spatial_effects: false,
            deactivate_stochastic_effects: false,
            lut_mode: false,
        }
    }
}

#[derive(Clone, Debug)]
pub struct GamutCompressSpec {
    pub active: bool,
    pub algorithm: String,
    pub knee: [f64; 3],
    pub lightness_compression_active: bool,
    pub lightness_compression: [f64; 3],
}

impl Default for GamutCompressSpec {
    fn default() -> Self {
        Self {
            active: true,
            algorithm: "xy".to_string(),
            knee: [0.0, 1.0, 6.0],
            lightness_compression_active: false,
            lightness_compression: [0.7, 1.0, 2.2],
        }
    }
}

impl GamutCompressSpec {
    pub fn input_default() -> Self { Self::default() }
    pub fn output_default() -> Self {
        Self { algorithm: "cam16ucs".to_string(), lightness_compression_active: true, ..Self::default() }
    }
}

impl GeometryParams {
    pub fn is_identity(&self) -> bool {
        self.crop_x == 0.0 && self.crop_y == 0.0 && self.crop_w == 1.0 && self.crop_h == 1.0
            && self.rotation_deg == 0.0 && self.quarter_turns % 4 == 0 && !self.flip_h && !self.flip_v
    }
}

#[derive(Clone, Debug)]
pub struct Params {
    pub film: Profile,
    pub print: Profile,
    pub di_paper: Profile,
    pub film_stock: String,
    pub print_stock: String,
    pub film_render: FilmRenderParams,
    pub print_render: PrintRenderParams,
    pub camera: CameraParams,
    pub enlarger: EnlargerParams,
    pub scanner: ScannerParams,
    pub io: IOParams,
    pub settings: SettingsParams,
    pub debug: DebugParams,
}

impl Default for Params {
    fn default() -> Self {
        Self {
            film: Default::default(),
            print: Default::default(),
            di_paper: Default::default(),
            film_stock: "kodak_portra_400".to_string(),
            print_stock: "kodak_portra_endura".to_string(),
            film_render: Default::default(),
            print_render: Default::default(),
            camera: Default::default(),
            enlarger: Default::default(),
            scanner: Default::default(),
            io: Default::default(),
            settings: Default::default(),
            debug: Default::default(),
        }
    }
}

pub const SCENE_CURVE_STOPS: f64 = 8.0;
pub const SCENE_CURVE_ROWS: usize = 5;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum FieldType { Float, Bool, Str, Int }
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Layer { Shoot, Print }
#[derive(Clone, Copy, Debug)]
pub struct SchemaField {
    pub name: &'static str,
    pub path: &'static str,
    pub type_: FieldType,
    pub layer: Layer,
    pub has_range: bool,
    pub lo: f64,
    pub hi: f64,
    pub live: bool,
}
/// Why a delta was refused: the message, and the wire field it names ("" for none).
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct DeltaError { pub message: String, pub param: String }

pub fn is_known_contrast_mask_scheme(_scheme: &str) -> bool {
    todo!()
}

pub fn is_known_scene_latitude_norm(_norm: &str) -> bool {
    todo!()
}

pub fn is_known_camera_filter(_name: &str) -> bool {
    todo!()
}

/// The table and `n`, its number of samples.
pub fn parse_scene_curve(_text: &str) -> Result<(Vec<f32>, usize), String> {
    todo!()
}

pub fn schema_fields() -> &'static [SchemaField] {
    todo!()
}

pub fn transport_schema() -> Json {
    todo!()
}

pub fn validate_delta(_delta: &Json) -> Result<(), DeltaError> {
    todo!()
}

pub fn is_known_exposure_method(_method: &str) -> bool {
    todo!()
}

pub fn delta_needs_rebuild(_delta: &Json) -> bool {
    todo!()
}

pub fn delta_touches_shoot(_delta: &Json) -> bool {
    todo!()
}

pub fn apply_delta(_params: &mut Params, _delta: &Json) {
    todo!()
}

pub fn read_params(_params: &Params) -> Json {
    todo!()
}

pub fn digest(_params: &mut Params, _neutral_filters: &Json) -> Result<(), String> {
    todo!()
}

pub fn apply_halation_preset(_params: &mut Params) {
    todo!()
}

pub fn init_params(_resources_dir: &str, _film_stock: &str, _print_stock: &str, _neutral_filters: &Json) -> Result<Params, String> {
    todo!()
}
