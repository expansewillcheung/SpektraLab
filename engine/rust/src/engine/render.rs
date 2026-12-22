//! Rendering a tier: the cached negative, the print, and the 16-bit result (engine.cpp:1214-1535).
use super::*;

pub fn negative_for(_session: &Session, _st: &mut SessionState, _tier: Tier, _progress: Option<Arc<ProgressCell>>) -> Result<Image, String> { todo!() }
pub fn run_film_for(_st: &mut SessionState, _source: &Image, _progress: Option<Arc<ProgressCell>>) -> Result<Image, String> { todo!() }
pub fn run_print_for(_st: &mut SessionState, _negative: &Image, _progress: Option<Arc<ProgressCell>>) -> Result<Image, String> { todo!() }
/// `deferred`: the encode the pipeline left for this pass (`Pipeline::take_pending_encode`). Times and ids are the caller's.
pub fn materialise(_engine: &Engine, _rgb: &Image, _deferred: Option<(BufferRef, u32)>) -> Result<Rendered, String> { todo!() }
pub fn awake_ns() -> u64 { todo!() }
pub fn note_timing(_session: &Session, _awake_started: u64) { todo!() }
