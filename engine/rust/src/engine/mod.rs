//! The engine and its sessions behind the C interface (engine.cpp).
//!
//! `ffi.rs` holds every `extern "C"` entry point and nothing else: it checks pointers, catches panics,
//! keeps the per-thread error and calls the safe functions in the other files.
use std::collections::HashMap;
use std::ffi::{CString, c_void};
use std::sync::{Arc, Mutex, MutexGuard, Weak};

use crate::core::blob::Blob;
use crate::core::colour::Colour;
use crate::core::json::Json;
use crate::core::latitude_fit::{Medium, SceneStats};
use crate::core::params::Params;
use crate::core::print_lut::PrintLutLibrary;
use crate::core::setup_cache::SetupCache;
use crate::gpu::{BufferRef, Gpu};
use crate::pipeline::{ExposureEvs, Image, Pipeline, ProgressCell, SceneLayerSet};

pub mod analysis;
pub mod ffi;
pub mod lut;
pub mod render;
pub mod report;
pub mod session;

/// `spk_status`, but for `SPK_OK`.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(i32)]
pub enum Status { InvalidArg = -1, User = -2, Resource = -3, Unsupported = -4, Gpu = -5, Io = -6, Cancelled = -7, Internal = -8 }
/// A failed call: what `spk_last_error` says, and the status.
#[derive(Clone, Debug)]
pub struct Failure { pub status: Status, pub message: String }
impl Failure {
    pub fn new(status: Status, message: impl Into<String>) -> Failure { Failure { status, message: message.into() } }
}
pub type Reply<T> = Result<T, Failure>;

#[derive(Clone, Copy, Debug)]
pub struct Tier { pub name: &'static str, pub long_edge: u32 }
pub const TIERS: [Tier; 3] = [Tier { name: "live", long_edge: 1600 }, Tier { name: "preview", long_edge: 3400 }, Tier { name: "full", long_edge: 0 }];
pub fn find_tier(name: &str) -> Option<Tier> { TIERS.into_iter().find(|t| t.name == name) }
/// The live tier's size is the session's `preview_long_edge`. 0: the frame's own.
pub fn tier_long_edge(params: &Params, tier: Tier) -> u32 {
    if tier.name == "live" && params.io.preview_long_edge > 0 { params.io.preview_long_edge as u32 } else { tier.long_edge }
}
pub const METER_LONG_EDGE: u32 = 1600;
pub const MAX_FRAME_PIXELS: u32 = 14204 * 10652;
/// The open delta's key that picks the product's defaults.
pub const PRODUCT_DEFAULTS_KEY: &str = "product_defaults";

pub struct Engine {
    pub resources_dir: String,
    pub blob: Arc<Blob>,
    pub colour: Arc<Colour>,
    pub gpu: Gpu,
    pub neutral_filters: Json,
    pub print_luts: PrintLutLibrary,
    pub setup_cache: Arc<SetupCache>,
    pub math_mode: String,
    pub schema: CString,
    pub print_lut_buffers: Mutex<HashMap<String, BufferRef>>,
    /// Boxed: `spk_output_transform` hands out pointers that stay good for the engine's lifetime.
    pub cam16_cmax_f32: Mutex<HashMap<String, Box<[f32]>>>,
    pub sessions: Mutex<Vec<Weak<Session>>>,
    /// The frame the pool's buffers were made for.
    pub pool_frame: Mutex<Option<(u32, u32)>>,
    /// The strings `spk_capabilities` and `spk_memory_report` last returned.
    pub capabilities_text: Mutex<CString>,
    pub memory_report_text: Mutex<CString>,
}

/// What `spk_memory_report` says of a session. Kept beside the state, so that a report never waits for a render.
#[derive(Clone, Copy, Debug, Default)]
pub struct Holdings { pub source: usize, pub negatives: usize, pub lensed: usize, pub negative_count: usize }

pub struct Session {
    pub engine: Arc<Engine>,
    pub id: String,
    pub progress: Arc<ProgressCell>,
    pub holdings: Mutex<Holdings>,
    pub state: Mutex<SessionState>,
}
impl Session {
    pub fn lock(&self) -> MutexGuard<'_, SessionState> { self.state.lock().unwrap_or_else(|e| e.into_inner()) }
}

/// Everything a session's own calls take the lock for.
pub struct SessionState {
    pub source: Image,
    pub params: Params,
    pub pipeline: Pipeline,
    pub product_defaults: bool,
    pub tiers: HashMap<&'static str, TierState>,
    pub meter: Option<Meter>,
    pub scene_latitude: SceneLatitude,
    pub hdr_curves: HashMap<String, String>,
    /// The caller's pointer from `spk_contrast_mask_field` is into this.
    pub mask_field: Vec<f32>,
    pub scene_layers: Option<Arc<SceneLayerSet>>,
    /// Apple's disk checkpoint (`negative_for`).
    pub observed_prefix_key: String,
    pub checkpoint_after_grain_edit: bool,
}
#[derive(Clone, Debug, Default)]
pub struct TierState {
    pub image: Image,
    pub image_long_edge: u32,
    pub negative: Option<Image>,
    pub spare: Option<Image>,
    pub overscan_frame: (u32, u32),
    pub applied_ev: Option<f64>,
    pub lensed: Option<Image>,
    pub lens_key: String,
}
#[derive(Clone, Debug)]
pub struct Meter { pub key: String, pub evs: ExposureEvs }
#[derive(Clone, Debug, Default)]
pub struct SceneLatitude {
    pub medium_key: String,
    pub scene_key: String,
    pub medium: Medium,
    pub scene: SceneStats,
    pub curved_present: bool,
    pub curved_histogram: Vec<f64>,
    pub curved_channel_histogram: [Vec<f64>; 3],
}

/// A rendered tier on its way to `spk_result`: the caller owns `texture`.
pub struct Rendered {
    pub rgba16: *const u16,
    pub texture: *mut c_void,
    pub width: u32,
    pub height: u32,
    pub row_stride_px: u32,
    pub elapsed_ms: f64,
    pub reprint: bool,
    pub negative_was_cached: bool,
    pub progress_id: String,
}
