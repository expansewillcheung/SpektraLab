// The Rust half of probe.hpp: `#[path = "../oracle/probe.rs"] mod probe;` in an example.
#![allow(dead_code)]
use spektralab_engine::core::cfmt;
use std::io::Write;

pub trait Put { fn text(&self) -> String; }
impl Put for f64 { fn text(&self) -> String { if self.is_nan() { "nan".into() } else { format!("{:016x} {}", self.to_bits(), cfmt::g(*self, 17)) } } }
impl Put for f32 { fn text(&self) -> String { if self.is_nan() { "nan".into() } else { format!("{:08x} {}", self.to_bits(), cfmt::g(*self as f64, 9)) } } }
impl Put for str { fn text(&self) -> String { self.to_string() } }
impl Put for String { fn text(&self) -> String { self.clone() } }
impl Put for bool { fn text(&self) -> String { self.to_string() } }
impl Put for i32 { fn text(&self) -> String { self.to_string() } }
impl Put for u32 { fn text(&self) -> String { self.to_string() } }
impl Put for usize { fn text(&self) -> String { self.to_string() } }
pub fn put<T: Put + ?Sized>(label: &str, v: &T) { writeln!(std::io::stdout().lock(), "{label} {}", v.text()).unwrap(); }
pub fn puts<T: Put>(label: &str, v: &[T]) {
    let mut out = std::io::BufWriter::new(std::io::stdout().lock());
    for (i, x) in v.iter().enumerate() { writeln!(out, "{label}[{i}] {}", x.text()).unwrap(); }
}
