#![forbid(unsafe_code)]
//! The render graph (pipeline.hpp). The state is here; the nodes are in the files below, one `impl
//! Pipeline` block each, named after the C++ file (or part of pipeline.cpp) they were ported from.
use std::collections::HashMap;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex, MutexGuard};
use std::time::Instant;

use crate::core::blob::Blob;
use crate::core::cam16::Cam16Setup;
use crate::core::colour::Colour;
use crate::core::digital_intermediate::DiConstants;
use crate::core::negative_hue::NegativeHue;
use crate::core::numeric::Mat3;
use crate::core::params::Params;
use crate::core::printing::PrintConstants;
use crate::core::scan_hdr::ScanHdrModel;
use crate::core::setup_cache::SetupCache;
use crate::gpu::{BufferRef, FrameStats, Gpu};

pub mod blur;
pub mod build;
pub mod contrast_mask;
#[cfg(target_vendor = "apple")]
pub mod disk_checkpoint;
#[cfg(not(target_vendor = "apple"))]
pub mod edge_raster;
pub mod film;
pub mod image;
pub mod lens;
pub mod overscan;
pub mod print;
pub mod run;
pub mod scene_latitude;
pub mod scene_layers;

pub use blur::{Blur, Component, Demand};
pub use image::{Image, StripSpan};
pub use overscan::OverscanLayout;
pub use scene_layers::{SceneLayer, SceneLayerSet};

#[derive(Clone, Copy, Debug)]
pub struct FrameShape {
    pub h: u32,
    pub w: u32,
}

impl Default for FrameShape {
    fn default() -> Self {
        Self {
            h: 0,
            w: 0,
        }
    }
}

#[derive(Clone, Copy, Debug)]
pub struct LensGeom {
    pub pcx: f64,
    pub pcy: f64,
    pub hd: f64,
    pub um_per_px: f64,
    pub row0: u32,
    pub plane_h: u32,
}

impl Default for LensGeom {
    fn default() -> Self {
        Self {
            pcx: 0.0,
            pcy: 0.0,
            hd: 1.0,
            um_per_px: 0.0,
            row0: 0,
            plane_h: 0,
        }
    }
}

#[derive(Clone, Copy, Debug)]
pub struct LensFieldPx {
    pub sfc: f64,
    pub sast: f64,
    pub coma: f64,
    pub var_t1: f64,
    pub var_r1: f64,
    pub tangential: bool,
    pub radial: bool,
    pub lmax: i32,
}

impl Default for LensFieldPx {
    fn default() -> Self {
        Self {
            sfc: 0.0,
            sast: 0.0,
            coma: 0.0,
            var_t1: 0.0,
            var_r1: 0.0,
            tangential: false,
            radial: false,
            lmax: 0,
        }
    }
}

#[derive(Clone, Copy, Debug)]
pub struct LensChunk {
    pub active: bool,
    pub frame_w: u32,
    pub frame_h: u32,
    pub row0: u32,
}

impl Default for LensChunk {
    fn default() -> Self {
        Self {
            active: false,
            frame_w: 0,
            frame_h: 0,
            row0: 0,
        }
    }
}

#[derive(Clone, Debug)]
pub struct Strip {
    pub plane: Image,
    pub y0: u32,
    pub frame_h: u32,
}

impl Default for Strip {
    fn default() -> Self {
        Self {
            plane: Default::default(),
            y0: 0,
            frame_h: 0,
        }
    }
}

#[derive(Clone, Debug)]
pub struct StageRun {
    pub name: String,
    pub stage_class: String,
    pub band_able: bool,
    pub resolution: String,
    pub halo: u32,
    pub swept: Vec<StripSpan>,
    pub launches: u32,
}

impl Default for StageRun {
    fn default() -> Self {
        Self {
            name: Default::default(),
            stage_class: Default::default(),
            band_able: false,
            resolution: Default::default(),
            halo: 0,
            swept: Default::default(),
            launches: 0,
        }
    }
}

#[derive(Clone, Debug)]
pub struct StripRun {
    pub stage: String,
    pub plan: Vec<StripSpan>,
    pub passes: u32,
    pub runs: u32,
    pub crossings: u32,
    pub stages: Vec<StageRun>,
}

impl Default for StripRun {
    fn default() -> Self {
        Self {
            stage: Default::default(),
            plan: Default::default(),
            passes: 0,
            runs: 0,
            crossings: 0,
            stages: Default::default(),
        }
    }
}

#[derive(Clone, Debug)]
pub struct Progress {
    pub progress_id: String,
    pub total_nodes: i32,
    pub fired: i32,
    pub stage: String,
    pub cancelled: bool,
    pub done: bool,
    pub detailed: bool,
    pub node_ms: HashMap<String, f64>,
    pub auto_exposure_ev: Option<f64>,
    pub strips: Vec<StripRun>,
    pub memory_pressure_critical: bool,
    pub awake_ms: f64,
    pub gpu: FrameStats,
}

impl Default for Progress {
    fn default() -> Self {
        Self {
            progress_id: Default::default(),
            total_nodes: 0,
            fired: 0,
            stage: "queued".to_string(),
            cancelled: false,
            done: false,
            detailed: false,
            node_ms: Default::default(),
            auto_exposure_ev: Default::default(),
            strips: Default::default(),
            memory_pressure_critical: false,
            awake_ms: 0.0,
            gpu: Default::default(),
        }
    }
}

#[derive(Clone, Debug)]
pub struct ExposureEvs {
    pub balanced: f64,
    pub center: f64,
    pub protect_highlights: f64,
    pub protect_shadows: f64,
    pub center_weighted: f64,
    pub average: f64,
    pub median: f64,
}

impl Default for ExposureEvs {
    fn default() -> Self {
        Self {
            balanced: 0.0,
            center: 0.0,
            protect_highlights: 0.0,
            protect_shadows: 0.0,
            center_weighted: 0.0,
            average: 0.0,
            median: 0.0,
        }
    }
}

#[derive(Clone, Debug)]
pub struct SceneSample {
    pub present: bool,
    pub e: Vec<f64>,
    pub channels: [Vec<f64>; 3],
}

impl Default for SceneSample {
    fn default() -> Self {
        Self {
            present: false,
            e: Default::default(),
            channels: Default::default(),
        }
    }
}

#[derive(Clone, Debug)]
pub struct LensPyramid {
    pub lv: [Image; 5],
    pub i0: [i32; 5],
    pub lh: [i32; 5],
    pub lw: [i32; 5],
    pub levels: i32,
}

impl Default for LensPyramid {
    fn default() -> Self {
        Self {
            lv: Default::default(),
            i0: [0; 5],
            lh: [0; 5],
            lw: [0; 5],
            levels: 0,
        }
    }
}

#[derive(Clone, Debug)]
pub struct HalationBlurs {
    pub scatter: Vec<Component>,
    pub bounces: Vec<Component>,
}

impl Default for HalationBlurs {
    fn default() -> Self {
        Self {
            scatter: Default::default(),
            bounces: Default::default(),
        }
    }
}

#[derive(Clone, Debug)]
pub struct SpectralRows {
    pub chd: BufferRef,
    pub base: BufferRef,
    pub ixs: BufferRef,
    pub n: u32,
}

impl Default for SpectralRows {
    fn default() -> Self {
        Self {
            chd: Default::default(),
            base: Default::default(),
            ixs: Default::default(),
            n: 0,
        }
    }
}

#[derive(Clone, Debug)]
pub struct Baked {
    pub tc_lut: BufferRef,
    pub tc_lut_side: usize,
    pub film_curve_x: BufferRef,
    pub film_curve_inv: BufferRef,
    pub film_curve_y: BufferRef,
    pub film_curve_k: usize,
    pub coupler_curve_x: BufferRef,
    pub coupler_curve_inv: BufferRef,
    pub coupler_curve_y: BufferRef,
    pub coupler_matrix: BufferRef,
    pub coupler_dmax: BufferRef,
    pub coupler_shift: BufferRef,
    pub grain_xa: BufferRef,
    pub grain_inv: BufferRef,
    pub grain_ylay: BufferRef,
    pub grain_streams: BufferRef,
    pub print_curve_x: BufferRef,
    pub print_curve_inv: BufferRef,
    pub print_curve_y: BufferRef,
    pub print_curve_k: usize,
    pub scan_chd: BufferRef,
    pub scan_base: BufferRef,
    pub scan_ixs: BufferRef,
    pub scan_hdr_table: BufferRef,
    pub scan_hdr_scale: BufferRef,
    pub glare_illuminant: BufferRef,
    pub tc_b_matrix: BufferRef,
    pub xyz_to_rgb: BufferRef,
    pub output_matrix: BufferRef,
    pub edr_params: BufferRef,
    pub edr_lut: BufferRef,
    pub cam16_m2x: BufferRef,
    pub cam16_m2r: BufferRef,
    pub cam16_cmax: BufferRef,
    pub cam16_k: BufferRef,
    pub cam16_nl: usize,
    pub cam16_nh: usize,
    pub cam16_lightness: bool,
    pub di_chd: BufferRef,
    pub di_zero_base: BufferRef,
    pub di_ixs: BufferRef,
    pub di_curve_x: BufferRef,
    pub di_curve_inv: BufferRef,
    pub di_curve_y: BufferRef,
}

impl Default for Baked {
    fn default() -> Self {
        Self {
            tc_lut: Default::default(),
            tc_lut_side: 0,
            film_curve_x: Default::default(),
            film_curve_inv: Default::default(),
            film_curve_y: Default::default(),
            film_curve_k: 0,
            coupler_curve_x: Default::default(),
            coupler_curve_inv: Default::default(),
            coupler_curve_y: Default::default(),
            coupler_matrix: Default::default(),
            coupler_dmax: Default::default(),
            coupler_shift: Default::default(),
            grain_xa: Default::default(),
            grain_inv: Default::default(),
            grain_ylay: Default::default(),
            grain_streams: Default::default(),
            print_curve_x: Default::default(),
            print_curve_inv: Default::default(),
            print_curve_y: Default::default(),
            print_curve_k: 0,
            scan_chd: Default::default(),
            scan_base: Default::default(),
            scan_ixs: Default::default(),
            scan_hdr_table: Default::default(),
            scan_hdr_scale: Default::default(),
            glare_illuminant: Default::default(),
            tc_b_matrix: Default::default(),
            xyz_to_rgb: Default::default(),
            output_matrix: Default::default(),
            edr_params: Default::default(),
            edr_lut: Default::default(),
            cam16_m2x: Default::default(),
            cam16_m2r: Default::default(),
            cam16_cmax: Default::default(),
            cam16_k: Default::default(),
            cam16_nl: 0,
            cam16_nh: 0,
            cam16_lightness: false,
            di_chd: Default::default(),
            di_zero_base: Default::default(),
            di_ixs: Default::default(),
            di_curve_x: Default::default(),
            di_curve_inv: Default::default(),
            di_curve_y: Default::default(),
        }
    }
}

#[derive(Clone, Debug)]
pub struct Chain {
    pub cur: Image,
    pub log_e_film: Image,
}

impl Default for Chain {
    fn default() -> Self {
        Self {
            cur: Default::default(),
            log_e_film: Default::default(),
        }
    }
}

/// The progress of the session's current call. `spk_progress` and `spk_cancel` reach it from other
/// threads while a render holds the session, so it has a lock of its own.
#[derive(Default)]
pub struct ProgressCell { cancelled: AtomicBool, inner: Mutex<Progress> }
impl ProgressCell {
    pub fn lock(&self) -> MutexGuard<'_, Progress> { self.inner.lock().unwrap_or_else(|e| e.into_inner()) }
    pub fn cancelled(&self) -> bool { self.cancelled.load(Ordering::Relaxed) }
    /// Cancels the current call when `id` is None or names it.
    pub fn cancel(&self, id: Option<&str>) {
        let mut p = self.lock();
        if id.is_none_or(|id| id == p.progress_id) { p.cancelled = true; self.cancelled.store(true, Ordering::Relaxed); }
    }
    /// A new call begins.
    pub fn reset(&self, p: Progress) { let mut g = self.lock(); self.cancelled.store(p.cancelled, Ordering::Relaxed); *g = p; }
}

/// Names the running node for `spk_progress`; when dropped, counts it (and times it, flushing, when detailed).
pub struct Timer { progress: Option<Arc<ProgressCell>>, gpu: Gpu, label: &'static str, start: Option<Instant> }
impl Timer {
    pub fn new(p: &Pipeline, label: &'static str) -> Timer {
        let mut start = None;
        if let Some(cell) = &p.progress {
            let mut g = cell.lock();
            g.stage = label.to_string();
            if g.detailed { start = Some(Instant::now()); }
        }
        Timer { progress: p.progress.clone(), gpu: p.gpu.clone(), label, start }
    }
}
impl Drop for Timer {
    fn drop(&mut self) {
        let Some(cell) = &self.progress else { return };
        if let Some(start) = self.start {
            let _ = self.gpu.flush();
            let ms = start.elapsed().as_secs_f64() * 1e3;
            *cell.lock().node_ms.entry(self.label.to_string()).or_insert(0.0) += ms;
        }
        cell.lock().fired += 1;
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum StageClass { Pointwise, Neighbourhood, Whole }

/// One entry of the film's or the print's stage list.
#[derive(Clone, Copy)]
pub struct Stage {
    pub name: &'static str,
    pub klass: StageClass,
    pub run: fn(&mut Pipeline, &Chain) -> Result<Chain, String>,
    pub demand: Option<fn(&Pipeline) -> Demand>,
}

pub struct Pipeline {
    pub(crate) gpu: Gpu,
    pub(crate) colour: Arc<Colour>,
    pub(crate) blob: Arc<Blob>,
    pub(crate) cache: Arc<SetupCache>,
    pub(crate) blur: Blur,
    pub(crate) progress: Option<Arc<ProgressCell>>,
    pub(crate) frame_long_edge: u32,
    pub(crate) print_rows: SpectralRows,
    pub(crate) scan_rows: SpectralRows,
    pub(crate) di_rows: SpectralRows,
    pub(crate) minilab_table: BufferRef,
    pub(crate) minilab_side: u32,
    pub(crate) minilab_lo: [f32; 3],
    pub(crate) minilab_inv: [f32; 3],
    pub(crate) minilab_active: bool,
    pub(crate) negative_hue: NegativeHue,
    pub(crate) negative_hue_active: bool,
    pub(crate) negative_hue_layers: BufferRef,
    pub(crate) negative_hue_gamut: BufferRef,
    pub(crate) negative_hue_map: BufferRef,
    pub(crate) params: Params,
    pub(crate) built: bool,
    pub(crate) node_count: i32,
    pub(crate) pixel_size_um: f64,
    pub(crate) source_long_edge: u32,
    pub(crate) injected_ev: Option<f64>,
    pub(crate) last_ae_ev: Option<f64>,
    pub(crate) scene_layers: Option<Arc<SceneLayerSet>>,
    pub(crate) geometry_in_h: u32,
    pub(crate) geometry_in_w: u32,
    pub(crate) film_seed: u32,
    pub(crate) print_seed: u32,
    pub(crate) scan_hdr: ScanHdrModel,
    pub(crate) factory_exposure: Image,
    pub(crate) overscan: OverscanLayout,
    pub(crate) frame_w_mm: f64,
    pub(crate) frame_h_mm: f64,
    pub(crate) baked: Baked,
    pub(crate) di_active: bool,
    pub(crate) di: DiConstants,
    pub(crate) film_sensitivity: Vec<f64>,
    pub(crate) film_sensitivity_edge: Vec<f64>,
    pub(crate) tc_lut_host: Vec<f64>,
    pub(crate) tc_b_host: Mat3,
    pub(crate) print_constants: PrintConstants,
    pub(crate) cam16: Cam16Setup,
    pub(crate) rgb_to_xyz_ae: Mat3,
    pub(crate) output_cctf_mode: u32,
    pub(crate) defer_encode: bool,
    pub(crate) encode_pending: bool,
    pub(crate) input_cctf_mode: u32,
    pub(crate) print_chd: BufferRef,
    pub(crate) print_base: BufferRef,
    pub(crate) print_ixs: BufferRef,
    pub(crate) print_gain: [f64; 3],
    pub(crate) print_offset: [f64; 3],
    pub(crate) print_exposure_gain: [f64; 3],
    pub(crate) mask_on: bool,
    pub(crate) mask_coef: BufferRef,
    pub(crate) mask_gw: u32,
    pub(crate) mask_gh: u32,
    pub(crate) mask_frame_w: u32,
    pub(crate) mask_frame_h: u32,
    pub(crate) mask_params: [f32; 16],
    pub(crate) band_row0: u32,
    pub(crate) lens_um_per_px: f64,
    pub(crate) lens_chunk_rows: u32,
    pub(crate) lens_chunk: LensChunk,
    pub(crate) strip_plane_h: u32,
    pub(crate) bw_active: bool,
    pub(crate) y_black: f64,
    pub(crate) y_white: f64,
    pub(crate) black_level: f64,
    pub(crate) white_level: f64,
    pub(crate) log_raw_print_black: Vec<f64>,
    pub(crate) log_raw_print_white: Vec<f64>,
    pub(crate) have_print_references: bool,
    pub(crate) rng_state: u64,
}

impl Pipeline {
    pub fn new(gpu: Gpu, colour: Arc<Colour>, blob: Arc<Blob>, cache: Arc<SetupCache>) -> Pipeline {
        Pipeline {
            blur: Blur::new(gpu.clone()),
            gpu, colour, blob, cache,
            progress: None,
            frame_long_edge: 0,
            print_rows: Default::default(),
            scan_rows: Default::default(),
            di_rows: Default::default(),
            minilab_table: Default::default(),
            minilab_side: 0,
            minilab_lo: [0.0; 3],
            minilab_inv: [0.0; 3],
            minilab_active: false,
            negative_hue: Default::default(),
            negative_hue_active: false,
            negative_hue_layers: Default::default(),
            negative_hue_gamut: Default::default(),
            negative_hue_map: Default::default(),
            params: Default::default(),
            built: false,
            node_count: 0,
            pixel_size_um: 0.0,
            source_long_edge: 0,
            injected_ev: Default::default(),
            last_ae_ev: Default::default(),
            scene_layers: Default::default(),
            geometry_in_h: 0,
            geometry_in_w: 0,
            film_seed: 0,
            print_seed: 0,
            scan_hdr: Default::default(),
            factory_exposure: Default::default(),
            overscan: Default::default(),
            frame_w_mm: 0.0,
            frame_h_mm: 0.0,
            baked: Default::default(),
            di_active: false,
            di: Default::default(),
            film_sensitivity: Default::default(),
            film_sensitivity_edge: Default::default(),
            tc_lut_host: Default::default(),
            tc_b_host: Default::default(),
            print_constants: Default::default(),
            cam16: Default::default(),
            rgb_to_xyz_ae: Default::default(),
            output_cctf_mode: 4,
            defer_encode: false,
            encode_pending: false,
            input_cctf_mode: 4,
            print_chd: Default::default(),
            print_base: Default::default(),
            print_ixs: Default::default(),
            print_gain: [1.0, 1.0, 1.0],
            print_offset: [0.0, 0.0, 0.0],
            print_exposure_gain: [1.0, 1.0, 1.0],
            mask_on: false,
            mask_coef: Default::default(),
            mask_gw: 0,
            mask_gh: 0,
            mask_frame_w: 0,
            mask_frame_h: 0,
            mask_params: [0.0; 16],
            band_row0: 0,
            lens_um_per_px: 0.0,
            lens_chunk_rows: 0,
            lens_chunk: Default::default(),
            strip_plane_h: 0,
            bw_active: false,
            y_black: 0.0,
            y_white: 1.0,
            black_level: 0.0,
            white_level: 1.0,
            log_raw_print_black: Default::default(),
            log_raw_print_white: Default::default(),
            have_print_references: false,
            rng_state: 0x243F6A8885A308D3,
        }
    }
    pub(crate) fn cancelled(&self) -> bool { self.progress.as_ref().is_some_and(|p| p.cancelled()) }
}
