pub mod cpu;
pub mod disk;
pub mod memory;
pub mod network;
pub mod process;
pub mod system;

/// 把有限数值夹取到百分比范围；NaN/无穷返回 `None`。
pub(crate) fn finite_percent(value: f64) -> Option<f64> {
    value.is_finite().then(|| value.clamp(0.0, 100.0))
}
