#![forbid(unsafe_code)]
//! Gaussians and their sums (blur.hpp / blur.cpp).
use std::sync::{Arc, Mutex};
use super::{Image, StripSpan};
use crate::gpu::Gpu;

/// `out = a * x + b * blurred`, per channel, folded into the blur's last pass.
#[derive(Clone, Debug)]
pub struct Mix<'a> { pub x: &'a Image, pub a: [f64; 3], pub b: [f64; 3] }
#[derive(Clone, Debug, Default)]
pub struct SweepReport { pub bands: Vec<StripSpan>, pub launches: u32 }
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Component { pub weight: [f64; 3], pub sigma: [f64; 3] }
/// How much a stage reads outside its band; `carried`: a recursive sweep over the whole plane.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Demand { pub carried: bool, pub halo: u32 }

#[derive(Clone)]
pub struct Blur { pub(crate) gpu: Gpu, pub(crate) sweep_report: Option<Arc<Mutex<SweepReport>>> }

impl Blur {
    pub fn new(gpu: Gpu) -> Blur { Blur { gpu, sweep_report: None } }
    pub fn set_sweep_report(&mut self, report: Option<Arc<Mutex<SweepReport>>>) { self.sweep_report = report; }
    /// `acc`/`weight`: accumulate `weight * blurred` onto `acc`. Truncate is 3.0 unless a caller says otherwise.
    pub fn gaussian(&self, _img: &Image, _sigma: [f64; 3], _truncate: f64, _acc: Option<(&Image, [f64; 3])>, _mix: Option<&Mix>) -> Result<Image, String> { todo!() }
    pub fn mixture(&self, _img: &Image, _components: &[Component], _truncate: f64, _mix: Option<&Mix>) -> Result<Image, String> { todo!() }
    pub fn is_fir(sigma: f64) -> bool { sigma > 0.0 && sigma < crate::core::numeric::SMALL_SIGMA_MAX }
    pub fn fir_radius(_sigma: f64, _truncate: f64) -> u32 { todo!() }
    pub fn demand(_sigma: [f64; 3], _truncate: f64) -> Demand { todo!() }
    pub fn demand_of(_components: &[Component], _truncate: f64) -> Demand { todo!() }
    pub fn merge(_a: Demand, _b: Demand) -> Demand { todo!() }
    pub fn exponential_components(_decay: [f64; 3], _weight: [f64; 3], _n_gaussians: i32) -> Vec<Component> { todo!() }
    pub fn lincomb(&self, _x: &Image, _y: &Image, _a: [f64; 3], _b: [f64; 3]) -> Result<Image, String> { todo!() }
    pub fn affine(&self, _x: &Image, _s: [f64; 3], _t: [f64; 3]) -> Result<Image, String> { todo!() }
}
