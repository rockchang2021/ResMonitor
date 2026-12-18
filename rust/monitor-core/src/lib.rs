//! Platform collectors and derived metrics for ResMonitor.
//!
//! This crate is independent from Flutter and FFI. It exposes a serializable
//! snapshot model and a `Monitor` that computes rates from cumulative counters.

pub mod collect;
pub mod gpu;
pub mod model;
pub mod monitor;
pub mod rate;

pub use model::*;
pub use monitor::{validate_sample_interval, Monitor};
