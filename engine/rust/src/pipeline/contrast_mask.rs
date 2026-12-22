#![forbid(unsafe_code)]
//! The contrast mask (contrast_mask.cpp).
#[allow(unused_imports)]
use super::*;

impl Pipeline {
    pub(crate) fn node_contrast_mask_epilogue(&mut self, _input: &Image) -> Result<Image, String> { todo!() }
    pub(crate) fn contrast_mask_wanted(&self) -> bool { todo!() }
    pub(crate) fn release_contrast_mask(&mut self) { todo!() }
    /// `delta_out`: also the field itself, for `contrast_mask_field`.
    pub(crate) fn prepare_contrast_mask(&mut self, _cmy: &Image, _delta_out: Option<&mut Vec<f32>>) -> Result<(), String> { todo!() }
    /// The field and its grid (width, height).
    pub fn contrast_mask_field(&mut self, _cmy: &Image) -> Result<(Vec<f32>, u32, u32), String> { todo!() }
}
