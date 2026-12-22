//! The one pre-grain plane kept on disk, on Apple (disk_checkpoint.cpp).
use super::Image;
use crate::gpu::Gpu;

#[derive(Clone, Debug, Default)]
pub struct CheckpointInfo { pub w: u32, pub h: u32, pub frame_w: u32, pub frame_h: u32, pub exposure: Option<f64>, pub prefix_ms: f64 }

pub struct DiskCheckpoint { _private: () }
impl DiskCheckpoint {
    pub fn shared() -> &'static DiskCheckpoint { todo!() }
    pub fn release(&self, _owner: &str) { todo!() }
    pub fn restore(&self, _owner: &str, _key: &str, _gpu: &Gpu) -> Option<(Image, CheckpointInfo)> { todo!() }
    pub fn save(&self, _owner: &str, _key: &str, _gpu: &Gpu, _image: &Image, _info: &CheckpointInfo) -> bool { todo!() }
}
