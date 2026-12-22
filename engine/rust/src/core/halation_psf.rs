#![forbid(unsafe_code)]
//! The back-reflection PSF's fitted components (halation_psf.hpp; the fit is engine/tests/halation_psf_fit.py).

pub const BACK_REFLECTION_COMPONENTS: usize = 4;
pub const BACK_REFLECTION_SIGMA_OVER_BASE: [[f64; 3]; BACK_REFLECTION_COMPONENTS] = [
    [0.184586, 0.178469, 0.170237],
    [1.121207, 1.000078, 0.546805],
    [1.651048, 1.581389, 0.808738],
    [4.677567, 9.448921, 1.340598],
];
pub const BACK_REFLECTION_WEIGHT: [[f64; 3]; BACK_REFLECTION_COMPONENTS] = [
    [0.041510, 0.106789, 0.202791],
    [-0.500000, -0.500000, 0.156578],
    [1.034500, 1.384389, -0.500000],
    [0.423990, 0.008822, 1.140631],
];
pub const BACK_REFLECTION_STRENGTH: [f64; 3] = [0.30, 0.03, 0.003];
pub const HEADROOM_CLIP_FROM_EV: f64 = -1.0;
pub const HEADROOM_CLIP_TO_EV: f64 = -0.25;
