#![forbid(unsafe_code)]
//! Colour spaces, illuminants and transfer functions (colour.hpp / colour.cpp).
use super::blob::Blob;
use super::numeric::Mat3;

pub const NUM_WAVELENGTHS: usize = 81;

#[derive(Clone, Debug, Default)]
pub struct Colourspace {
    pub primaries: Vec<f64>,
    pub whitepoint: [f64; 2],
    pub rgb_to_xyz: Mat3,
    pub xyz_to_rgb: Mat3,
}

pub struct Colour { _private: () }

impl Colour {
    pub fn new(_blob: &Blob) -> Result<Colour, String> { todo!() }
    pub fn wavelengths(&self) -> &[f64] { todo!() }
    pub fn cmfs_1931_2deg(&self) -> &[f64] { todo!() }
    pub fn matrix_16(&self) -> &[f64] { todo!() }
    pub fn mallett_srgb_basis(&self) -> &[f64] { todo!() }
    pub fn illuminant_values(&self, _name: &str) -> Result<Vec<f64>, String> { todo!() }
    pub fn colourspace(&self, _name: &str) -> Result<&Colourspace, String> { todo!() }
    pub fn has_colourspace(&self, _name: &str) -> bool { todo!() }
    pub fn matrix_chromatic_adaptation(&self, _xy_source: [f64; 2], _xy_target: [f64; 2], _transform: &str) -> Result<Mat3, String> { todo!() }
    #[allow(non_snake_case)]
    pub fn RGB_to_XYZ(&self, _rgb: [f64; 3], _cs: &str, _decode: bool, _illuminant_xy: Option<[f64; 2]>, _cat: &str) -> Result<[f64; 3], String> { todo!() }
    #[allow(non_snake_case)]
    pub fn XYZ_to_RGB(&self, _xyz: [f64; 3], _cs: &str, _encode: bool, _illuminant_xy: Option<[f64; 2]>, _cat: &str) -> Result<[f64; 3], String> { todo!() }
    pub fn cat_matrix(&self, _name: &str) -> Result<Mat3, String> { todo!() }
    #[allow(non_snake_case)]
    pub fn matrix_RGB_to_XYZ(&self, _cs: &str, _illuminant_xy: Option<[f64; 2]>, _cat: &str) -> Result<Mat3, String> { todo!() }
    #[allow(non_snake_case)]
    pub fn matrix_XYZ_to_RGB(&self, _cs: &str, _illuminant_xy: Option<[f64; 2]>, _cat: &str) -> Result<Mat3, String> { todo!() }
    #[allow(non_snake_case)]
    pub fn matrix_RGB_to_RGB(&self, _src: &str, _dst: &str, _cat: &str) -> Result<Mat3, String> { todo!() }
    pub fn known_cctf(&self, _cs: &str) -> bool { todo!() }
    pub fn cctf_decode(&self, _v: f64, _cs: &str) -> f64 { todo!() }
    pub fn cctf_encode(&self, _v: f64, _cs: &str) -> f64 { todo!() }
}

#[allow(non_snake_case)]
pub fn xy_to_XYZ(_xy: [f64; 2]) -> [f64; 3] {
    todo!()
}

#[allow(non_snake_case)]
pub fn XYZ_to_xy(_xyz: [f64; 3]) -> [f64; 2] {
    todo!()
}

pub fn blackbody_spectral_radiance(_wavelength_m: f64, _temperature: f64) -> f64 {
    todo!()
}
