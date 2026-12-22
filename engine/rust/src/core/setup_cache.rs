#![forbid(unsafe_code)]
//! Setup tables shared by every pipeline an engine builds (setup_cache.hpp / setup_cache.cpp).
use std::sync::Arc;
use super::blob::Blob;
use super::cam16::Cam16Setup;
use super::colour::Colour;
use super::hanatos::TcLut;
use super::minilab::MinilabCatalog;
use super::params::{GamutCompressSpec, SettingsParams};
use super::profile::Profile;

#[derive(Clone, Copy, Debug, Default)]
pub struct Stats { pub cam16_entries: usize, pub lut_entries: usize, pub hits: usize, pub misses: usize }

/// Interior locking; every method takes `&self`.
pub struct SetupCache { _private: () }

impl SetupCache {
    pub fn new(_resources_dir: &str) -> Result<SetupCache, String> { todo!() }
    pub fn minilab(&self) -> &MinilabCatalog { todo!() }
    pub fn cam16(&self, _colour: &Colour, _output_color_space: &str) -> Result<Arc<Cam16Setup>, String> { todo!() }
    pub fn tc_lut(&self, _colour: &Colour, _blob: &Blob, _film: &Profile, _settings: &SettingsParams, _compress: &GamutCompressSpec, _sensitivity: &[f64]) -> Result<Arc<TcLut>, String> { todo!() }
    pub fn stats(&self) -> Stats { todo!() }
}
