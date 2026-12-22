#![forbid(unsafe_code)]
//! The JSON value both sides of the C interface speak (json.hpp / json.cpp).
use std::collections::BTreeMap;

/// Keys are kept in byte order, as `std::map<std::string, _>` keeps them.
#[derive(Clone, Debug, Default, PartialEq)]
pub enum Json {
    #[default]
    Null,
    Bool(bool),
    Number(f64),
    String(String),
    Array(Vec<Json>),
    Object(BTreeMap<String, Json>),
}

pub static NULL: Json = Json::Null;

impl From<bool> for Json { fn from(v: bool) -> Self { Json::Bool(v) } }
impl From<f64> for Json { fn from(v: f64) -> Self { Json::Number(v) } }
impl From<&str> for Json { fn from(v: &str) -> Self { Json::String(v.to_string()) } }
impl From<String> for Json { fn from(v: String) -> Self { Json::String(v) } }

impl Json {
    pub fn array() -> Json { Json::Array(Vec::new()) }
    pub fn object() -> Json { Json::Object(BTreeMap::new()) }
    pub fn is_null(&self) -> bool { matches!(self, Json::Null) }
    pub fn is_bool(&self) -> bool { matches!(self, Json::Bool(_)) }
    pub fn is_number(&self) -> bool { matches!(self, Json::Number(_)) }
    pub fn is_string(&self) -> bool { matches!(self, Json::String(_)) }
    pub fn is_array(&self) -> bool { matches!(self, Json::Array(_)) }
    pub fn is_object(&self) -> bool { matches!(self, Json::Object(_)) }
    pub fn as_bool(&self, fallback: bool) -> bool { if let Json::Bool(b) = self { *b } else { fallback } }
    pub fn as_double(&self, fallback: f64) -> f64 { if let Json::Number(n) = self { *n } else { fallback } }
    pub fn as_int(&self, fallback: i32) -> i32 {
        if let Json::Number(n) = self { (if *n < 0.0 { n - 0.5 } else { n + 0.5 }) as i32 } else { fallback }
    }
    /// "" when this is not a string.
    pub fn as_str(&self) -> &str { if let Json::String(s) = self { s } else { "" } }
    /// Empty when this is not an array.
    pub fn items(&self) -> &[Json] { if let Json::Array(a) = self { a } else { &[] } }
    /// The fields, `None` when this is not an object.
    pub fn fields(&self) -> Option<&BTreeMap<String, Json>> { if let Json::Object(o) = self { Some(o) } else { None } }
    /// Null when the key is missing.
    pub fn at(&self, key: &str) -> &Json { self.fields().and_then(|o| o.get(key)).unwrap_or(&NULL) }
    pub fn has(&self, key: &str) -> bool { self.fields().is_some_and(|o| o.contains_key(key)) }
    /// Becomes an object if it was not one.
    pub fn set(&mut self, key: &str, value: impl Into<Json>) {
        if !self.is_object() { *self = Json::object(); }
        if let Json::Object(o) = self { o.insert(key.to_string(), value.into()); }
    }
    /// Becomes an array if it was not one.
    pub fn push(&mut self, value: impl Into<Json>) {
        if !self.is_array() { *self = Json::array(); }
        if let Json::Array(a) = self { a.push(value.into()); }
    }
    pub fn path(&self, _dotted: &str) -> &Json { todo!() }
    pub fn dump(&self) -> String { todo!() }
    pub fn parse(_text: &str) -> Result<Json, String> { todo!() }
}

/// Row-major, with its shape.
#[derive(Clone, Debug, Default)]
pub struct Mat { pub data: Vec<f64>, pub rows: usize, pub cols: usize }
#[derive(Clone, Debug, Default)]
pub struct Cube { pub data: Vec<f64>, pub dims: [usize; 3] }

pub fn json_to_vec(_j: &Json) -> Option<Vec<f64>> {
    todo!()
}

pub fn json_to_mat(_j: &Json) -> Option<Mat> {
    todo!()
}

pub fn json_to_3d(_j: &Json) -> Option<Cube> {
    todo!()
}

pub fn json_escape(_s: &str) -> String {
    todo!()
}
