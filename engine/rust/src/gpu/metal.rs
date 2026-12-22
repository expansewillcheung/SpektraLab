//! The Metal backend (metal_gpu.cpp).
use std::ffi::c_void;
use super::Gpu;

/// # Safety
/// `device` is null or a valid `id<MTLDevice>`.
pub unsafe fn create(_device: *mut c_void, _metallib_path: &str) -> Result<Gpu, String> { todo!() }

/// # Safety
/// See `super::release_texture`.
pub unsafe fn release_texture(_texture: *mut c_void) { todo!() }
