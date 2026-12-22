//! The SpektraLab engine: a Rust and Metal/Vulkan implementation derived from spektrafilm by Andrea
//! Volpato (GPL-3.0-or-later). The interface is C, `engine/include/spektralab/spk_engine.h`.
//!
//! `unsafe` is confined to the C interface (`engine`), the GPU backends (`gpu::metal`, `gpu::vulkan`),
//! the memory-mapped blob, the row splitter, libm (`core::cm`) and Apple's file and text calls; the
//! setup maths and the render graph forbid it.
#![allow(dead_code)] // until every module is ported

pub mod core;
pub mod engine;
pub mod gpu;
pub mod pipeline;
