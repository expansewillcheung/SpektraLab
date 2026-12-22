#![forbid(unsafe_code)]
use crate::gpu::BufferRef;

/// A packed float32 plane on the device. Cloning shares the buffer.
#[derive(Clone, Debug)]
pub struct Image { pub buf: BufferRef, pub h: u32, pub w: u32, pub c: u32 }
impl Default for Image { fn default() -> Self { Image { buf: BufferRef::default(), h: 0, w: 0, c: 3 } } }
impl Image {
    pub fn valid(&self) -> bool { self.buf.is_some() && self.h > 0 && self.w > 0 }
    pub fn pixels(&self) -> usize { self.h as usize * self.w as usize }
    pub fn elements(&self) -> usize { self.pixels() * self.c as usize }
    pub fn bytes(&self) -> usize { self.elements() * 4 }
}

/// Rows `y0 .. y0 + rows` of a plane.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct StripSpan { pub y0: u32, pub rows: u32 }
