//! The GPU, behind an interface narrow enough to swap (gpu.hpp).
//!
//! A `Gpu` is a cheap clone of a shared backend: Metal on Apple, Vulkan elsewhere. A `BufferRef`
//! is a counted handle; when the last clone drops, the buffer goes back to the backend's pool (or is
//! freed, when it was persistent). Backends name buffers by an opaque id they look up themselves, so
//! no pointer to a buffer ever leaves a backend and a stale handle cannot exist.
use std::ffi::c_void;
use std::sync::Arc;

#[cfg(target_vendor = "apple")]
pub mod metal;
#[cfg(not(target_vendor = "apple"))]
pub mod vulkan;

#[derive(Clone, Copy, Debug)]
pub struct PoolAudit {
    pub allocations: u64,
    pub reuses: u64,
    pub persistent_allocations: u64,
    pub reuse_bytes_requested: u64,
    pub reuse_bytes_taken: u64,
    pub reuse_max_taken: usize,
    pub reuse_max_taken_for_request: usize,
    pub pending_held: u64,
    pub over_releases: u64,
    pub reclaim_while_encoding: u64,
    pub live_underflows: u64,
}

impl Default for PoolAudit {
    fn default() -> Self {
        Self {
            allocations: 0,
            reuses: 0,
            persistent_allocations: 0,
            reuse_bytes_requested: 0,
            reuse_bytes_taken: 0,
            reuse_max_taken: 0,
            reuse_max_taken_for_request: 0,
            pending_held: 0,
            over_releases: 0,
            reclaim_while_encoding: 0,
            live_underflows: 0,
        }
    }
}

#[derive(Clone, Copy, Debug)]
pub struct PoolStats {
    pub total_bytes: usize,
    pub live_bytes: usize,
    pub free_bytes: usize,
    pub pending_bytes: usize,
    pub buffers: usize,
    pub live_buffers: usize,
    pub free_buffers: usize,
    pub pending_buffers: usize,
    pub frame_high_water_bytes: usize,
    pub persistent_bytes: usize,
    pub persistent_buffers: usize,
    pub file_backed_bytes: usize,
    pub file_backed_buffers: usize,
    pub pressure_warn_events: u64,
    pub pressure_critical_events: u64,
    pub pressure_critical_pending: bool,
    pub pressure_monitor: bool,
    pub idle_trim_seconds: f64,
    pub idle_trims: u64,
    pub audit: PoolAudit,
}

impl Default for PoolStats {
    fn default() -> Self {
        Self {
            total_bytes: 0,
            live_bytes: 0,
            free_bytes: 0,
            pending_bytes: 0,
            buffers: 0,
            live_buffers: 0,
            free_buffers: 0,
            pending_buffers: 0,
            frame_high_water_bytes: 0,
            persistent_bytes: 0,
            persistent_buffers: 0,
            file_backed_bytes: 0,
            file_backed_buffers: 0,
            pressure_warn_events: 0,
            pressure_critical_events: 0,
            pressure_critical_pending: false,
            pressure_monitor: false,
            idle_trim_seconds: 0.0,
            idle_trims: 0,
            audit: Default::default(),
        }
    }
}

#[derive(Clone, Copy, Debug)]
pub struct FrameStats {
    pub command_buffers: u32,
    pub gpu_ms: f64,
    pub wait_ms_max: f64,
    pub queue_ms_max: f64,
}

impl Default for FrameStats {
    fn default() -> Self {
        Self {
            command_buffers: 0,
            gpu_ms: 0.0,
            wait_ms_max: 0.0,
            queue_ms_max: 0.0,
        }
    }
}

/// A backend's own name for a buffer. Never reused within one backend.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash, PartialOrd, Ord)]
pub struct BufferId(pub u64);

/// One dispatch's arguments, in buffer-index order. Small constants go inline as bytes.
#[derive(Clone, Copy)]
pub enum Arg<'a> {
    Buf(&'a BufferRef),
    Bytes(&'a [u8]),
}
impl<'a> Arg<'a> {
    pub fn buf(b: &'a BufferRef) -> Self { Arg::Buf(b) }
    /// `Arg::of(&[w, h])`, `Arg::of(&table)`: any slice of plain numbers.
    pub fn of<T: bytemuck::NoUninit>(v: &'a [T]) -> Self { Arg::Bytes(bytemuck::cast_slice(v)) }
}

/// How `Backend::allocate` should hold the memory.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Kind {
    /// From the pool, and back to it when the last handle drops.
    Pooled,
    /// Its own allocation, freed when the last handle drops.
    Persistent,
    /// Persistent, with its pages in an unlinked file (an ordinary persistent one where that cannot be had).
    FileBacked,
}

/// What Metal and Vulkan each implement. Everything is `&self`: backends lock inside, and two threads
/// may render at once.
pub trait Backend: Send + Sync {
    fn device_name(&self) -> String;
    /// Start and end of a frame, on the thread that renders it.
    fn begin_frame(&self);
    fn end_frame(&self);
    /// Contents undefined. Zero bytes is an error ("zero-length allocation").
    fn allocate(&self, bytes: usize, kind: Kind) -> Result<BufferId, String>;
    /// Called exactly once per id, when its last `BufferRef` drops.
    fn release(&self, id: BufferId);
    fn size_bytes(&self, id: BufferId) -> usize;
    /// Host memory in; the whole of `data` from offset 0. Not ordered against work already encoded on
    /// a buffer other than a fresh one (as the C++: uploads go to buffers just allocated).
    fn write(&self, id: BufferId, data: &[u8]) -> Result<(), String>;
    /// Wrap the caller's `id<MTLBuffer>` (retained until released), or the Vulkan path's host memory.
    ///
    /// # Safety
    /// `buffer` must be what `spk_engine.h` says it is, and valid as long as it says.
    unsafe fn borrow(&self, buffer: *mut c_void, bytes: usize) -> Result<BufferId, String>;
    /// The host mapping, null when there is none. Reading it races with work not yet flushed.
    fn contents(&self, id: BufferId) -> *mut u8;
    /// Complete on return. Ranges were checked by `Gpu::copy`.
    fn copy(&self, dst: BufferId, dst_offset: usize, src: BufferId, src_offset: usize, bytes: usize) -> Result<(), String>;
    /// Flushes first. The range was checked by `Gpu::read`.
    fn read(&self, src: BufferId, src_offset: usize, dst: &mut [u8]) -> Result<(), String>;
    fn dispatch(&self, kernel: &str, args: &[Arg], n_threads: usize) -> Result<(), String>;
    fn flush(&self) -> Result<(), String>;
    /// A +1 `id<MTLTexture>` over the buffer, or on Vulkan an owned CPU copy of its RGBA16 pixels.
    fn texture(&self, b: BufferId, width: u32, height: u32, row_stride_px: u32) -> Result<*mut c_void, String>;
    fn texture_row_alignment_px(&self) -> u32;
    fn max_texture_dimension_2d(&self) -> u32;
    fn pool_stats(&self) -> PoolStats;
    fn trim_pool(&self, keep_bytes: usize) -> usize;
    fn take_critical_pressure(&self) -> bool;
    /// The calling thread's frame.
    fn frame_stats(&self) -> FrameStats { FrameStats::default() }
    /// The fast-math probe: the detail line, or why the kernels cannot be trusted.
    fn check_math_mode(&self) -> Result<String, String>;
}

/// Release a texture `Backend::texture` made, without an engine.
///
/// # Safety
/// `texture` is null or came from `Backend::texture` and was not released yet.
pub unsafe fn release_texture(texture: *mut c_void) {
    #[cfg(target_vendor = "apple")]
    unsafe { metal::release_texture(texture) }
    #[cfg(not(target_vendor = "apple"))]
    unsafe { vulkan::release_texture(texture) }
}

#[derive(Clone)]
pub struct Gpu(Arc<dyn Backend>);

struct Handle { gpu: Gpu, id: BufferId }
impl Drop for Handle { fn drop(&mut self) { self.gpu.0.release(self.id) } }

/// A counted buffer handle, or none (`BufferRef::default()`), as the C++'s null `BufferRef`.
#[derive(Clone, Default)]
pub struct BufferRef(Option<Arc<Handle>>);

impl std::fmt::Debug for BufferRef {
    fn fmt(&self, f: &mut std::fmt::Formatter) -> std::fmt::Result { write!(f, "BufferRef({:?})", self.id()) }
}
impl BufferRef {
    pub fn is_some(&self) -> bool { self.0.is_some() }
    pub fn is_none(&self) -> bool { self.0.is_none() }
    pub fn id(&self) -> Option<BufferId> { self.0.as_ref().map(|h| h.id) }
    /// The same buffer (two null handles are not).
    pub fn same(&self, o: &BufferRef) -> bool { self.id().is_some() && self.id() == o.id() }
    pub fn size_bytes(&self) -> usize { self.0.as_ref().map_or(0, |h| h.gpu.0.size_bytes(h.id)) }
}

impl Gpu {
    pub fn new(backend: Arc<dyn Backend>) -> Gpu { Gpu(backend) }
    fn handle(&self, id: BufferId) -> BufferRef { BufferRef(Some(Arc::new(Handle { gpu: self.clone(), id }))) }
    fn uploaded(&self, data: &[u8], kind: Kind) -> Result<BufferRef, String> {
        let b = self.handle(self.0.allocate(data.len(), kind)?);
        self.0.write(b.id().expect("fresh"), data)?;
        Ok(b)
    }
    pub fn device_name(&self) -> String { self.0.device_name() }
    pub fn begin_frame(&self) { self.0.begin_frame() }
    pub fn end_frame(&self) { self.0.end_frame() }
    pub fn alloc(&self, bytes: usize) -> Result<BufferRef, String> { Ok(self.handle(self.0.allocate(bytes, Kind::Pooled)?)) }
    pub fn alloc_zeroed(&self, bytes: usize) -> Result<BufferRef, String> { self.uploaded(&vec![0u8; bytes], Kind::Pooled) }
    pub fn alloc_persistent(&self, bytes: usize) -> Result<BufferRef, String> { Ok(self.handle(self.0.allocate(bytes, Kind::Persistent)?)) }
    pub fn alloc_file_backed(&self, bytes: usize) -> Result<BufferRef, String> { Ok(self.handle(self.0.allocate(bytes, Kind::FileBacked)?)) }
    pub fn upload<T: bytemuck::NoUninit>(&self, data: &[T]) -> Result<BufferRef, String> { self.uploaded(bytemuck::cast_slice(data), Kind::Pooled) }
    pub fn upload_persistent<T: bytemuck::NoUninit>(&self, data: &[T]) -> Result<BufferRef, String> { self.uploaded(bytemuck::cast_slice(data), Kind::Persistent) }
    pub fn upload_file_backed<T: bytemuck::NoUninit>(&self, data: &[T]) -> Result<BufferRef, String> { self.uploaded(bytemuck::cast_slice(data), Kind::FileBacked) }
    /// float64 narrowed to float32 on the way in.
    pub fn upload_f32(&self, data: &[f64]) -> Result<BufferRef, String> { self.upload(&data.iter().map(|&v| v as f32).collect::<Vec<f32>>()) }
    pub fn upload_persistent_f32(&self, data: &[f64]) -> Result<BufferRef, String> { self.upload_persistent(&data.iter().map(|&v| v as f32).collect::<Vec<f32>>()) }
    /// # Safety
    /// As `Backend::borrow`.
    pub unsafe fn borrow(&self, buffer: *mut c_void, bytes: usize) -> Result<BufferRef, String> {
        // SAFETY: the caller's promise, passed on.
        Ok(self.handle(unsafe { self.0.borrow(buffer, bytes)? }))
    }
    pub fn contents(&self, b: &BufferRef) -> *mut u8 { b.id().map_or(std::ptr::null_mut(), |id| self.0.contents(id)) }
    pub fn copy(&self, dst: &BufferRef, dst_offset: usize, src: &BufferRef, src_offset: usize, bytes: usize) -> Result<(), String> {
        let (Some(d), Some(s)) = (dst.id(), src.id()) else { return Err("copy buffer is null".into()) };
        if (dst_offset | src_offset | bytes) % 4 != 0 { return Err("copy offsets and size must be aligned to four bytes".into()); }
        let in_range = |size: usize, at: usize| at <= size && bytes <= size - at;
        if !in_range(dst.size_bytes(), dst_offset) || !in_range(src.size_bytes(), src_offset) { return Err("copy range exceeds buffer size".into()); }
        if d == s && dst_offset != src_offset && bytes != 0 && dst_offset < src_offset + bytes && src_offset < dst_offset + bytes {
            return Err("copy ranges overlap in the same buffer".into());
        }
        if bytes == 0 || (d == s && dst_offset == src_offset) { return Ok(()); }
        self.0.copy(d, dst_offset, s, src_offset, bytes)
    }
    pub fn read(&self, src: &BufferRef, src_offset: usize, dst: &mut [u8]) -> Result<(), String> {
        let Some(s) = src.id() else { return Err("read buffer is null".into()) };
        if (src_offset | dst.len()) % 4 != 0 { return Err("read offset and size must be aligned to four bytes".into()); }
        let size = src.size_bytes();
        if src_offset > size || dst.len() > size - src_offset { return Err("read range exceeds buffer size".into()); }
        if dst.is_empty() { return Ok(()); }
        self.0.read(s, src_offset, dst)
    }
    /// `count` numbers from the start of `src`.
    pub fn read_vec<T: bytemuck::AnyBitPattern + bytemuck::NoUninit>(&self, src: &BufferRef, count: usize) -> Result<Vec<T>, String> {
        let mut v = vec![T::zeroed(); count];
        self.read(src, 0, bytemuck::cast_slice_mut(&mut v))?;
        Ok(v)
    }
    pub fn dispatch(&self, kernel: &str, args: &[Arg], n_threads: usize) -> Result<(), String> { self.0.dispatch(kernel, args, n_threads) }
    pub fn flush(&self) -> Result<(), String> { self.0.flush() }
    pub fn texture(&self, b: &BufferRef, width: u32, height: u32, row_stride_px: u32) -> Result<*mut c_void, String> {
        self.0.texture(b.id().ok_or("texture buffer is null")?, width, height, row_stride_px)
    }
    pub fn texture_row_alignment_px(&self) -> u32 { self.0.texture_row_alignment_px() }
    pub fn max_texture_dimension_2d(&self) -> u32 { self.0.max_texture_dimension_2d() }
    pub fn pool_stats(&self) -> PoolStats { self.0.pool_stats() }
    pub fn trim_pool(&self, keep_bytes: usize) -> usize { self.0.trim_pool(keep_bytes) }
    pub fn take_critical_pressure(&self) -> bool { self.0.take_critical_pressure() }
    pub fn frame_stats(&self) -> FrameStats { self.0.frame_stats() }
    pub fn check_math_mode(&self) -> Result<String, String> { self.0.check_math_mode() }
}
