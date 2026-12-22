//! The Vulkan backend (vulkan_gpu.cpp).
use std::ffi::c_void;
use super::Gpu;

pub fn create(_shader_dir: &str) -> Result<Gpu, String> { todo!() }

/// # Safety
/// See `super::release_texture`.
pub unsafe fn release_texture(_texture: *mut c_void) { todo!() }
