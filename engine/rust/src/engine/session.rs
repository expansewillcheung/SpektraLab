#![forbid(unsafe_code)]
//! Making an engine, opening a frame, its parameters and its cached images (engine.cpp:100-1250).
use super::*;

/// The frame at one tier's size, through the lens when it is on.
pub fn tier_image(_engine: &Engine, _st: &mut SessionState, _tier: Tier) -> Result<Image, String> { todo!() }
/// The frame at the meter's size, through the lens.
pub fn meter_frame(_engine: &Engine, _st: &mut SessionState) -> Result<Image, String> { todo!() }
pub fn ensure_meter(_engine: &Engine, _st: &mut SessionState) -> Result<(), String> { todo!() }
pub fn meter_key(_params: &Params) -> String { todo!() }
pub fn lens_key(_params: &Params) -> String { todo!() }
pub fn retire_negative(_state: &mut TierState) { todo!() }
pub fn update_holdings(_session: &Session, _st: &SessionState) { todo!() }
pub fn next_id() -> u32 { todo!() }
pub fn apply_product_defaults(_params: &mut Params, _product_defaults: bool) { todo!() }
