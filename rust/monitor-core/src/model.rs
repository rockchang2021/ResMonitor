//! Pure samples and derived values exposed to the UI.
//!
//! Field names and semantics follow `specs/001-resource-monitor/data-model.md`.

use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct SystemInfo {
    pub hostname: String,
    pub os_name: String,
    pub os_version: String,
    pub kernel_version: String,
    pub physical_cores: Option<u32>,
    pub logical_cores: u32,
    pub total_memory_bytes: u64,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Snapshot {
    pub sampled_at_unix_ms: u64,
    pub monotonic_ms: u64,
    pub uptime_seconds: u64,
    pub cpu: CpuSnapshot,
    pub memory: MemorySnapshot,
    pub disks: Vec<DiskSnapshot>,
    pub networks: Vec<NetworkSnapshot>,
    pub gpus: GpuSection,
    pub processes: Vec<ProcessSnapshot>,
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
pub struct CpuSnapshot {
    pub usage_percent: Option<f64>,
    pub per_core_usage_percent: Vec<f64>,
    pub frequency_mhz: Option<u64>,
    pub load_avg_1: Option<f64>,
    pub load_avg_5: Option<f64>,
    pub load_avg_15: Option<f64>,
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
pub struct MemorySnapshot {
    pub total_bytes: Option<u64>,
    pub used_bytes: Option<u64>,
    pub available_bytes: Option<u64>,
    pub swap_total_bytes: Option<u64>,
    pub swap_used_bytes: Option<u64>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct DiskSnapshot {
    pub id: String,
    pub name: String,
    pub mount_point: String,
    pub file_system: String,
    pub kind: String,
    pub is_removable: bool,
    pub is_read_only: bool,
    pub is_pseudo: bool,
    pub is_duplicate: bool,
    pub total_bytes: u64,
    pub used_bytes: u64,
    pub available_bytes: u64,
    pub read_bytes_per_sec: Option<f64>,
    pub write_bytes_per_sec: Option<f64>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct NetworkSnapshot {
    pub name: String,
    pub is_up: Option<bool>,
    pub is_loopback: bool,
    pub mac_address: String,
    pub ipv4_addresses: Vec<String>,
    pub ipv6_addresses: Vec<String>,
    pub received_bytes_per_sec: Option<f64>,
    pub transmitted_bytes_per_sec: Option<f64>,
    pub total_received_bytes: u64,
    pub total_transmitted_bytes: u64,
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
pub struct GpuSection {
    pub providers: Vec<GpuProviderStatus>,
    pub devices: Vec<GpuDeviceSnapshot>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum GpuProviderState {
    Available,
    NoDevice,
    DriverUnavailable,
    PermissionDenied,
    Unsupported,
    Error,
}

impl GpuProviderState {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Available => "available",
            Self::NoDevice => "no_device",
            Self::DriverUnavailable => "driver_unavailable",
            Self::PermissionDenied => "permission_denied",
            Self::Unsupported => "unsupported",
            Self::Error => "error",
        }
    }
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct GpuProviderStatus {
    pub provider_id: String,
    pub display_name: String,
    pub state: GpuProviderState,
    pub detail: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct GpuDeviceSnapshot {
    pub id: String,
    pub provider_id: String,
    pub name: String,
    pub vendor: String,
    pub utilization_percent: Option<f64>,
    pub memory_total_bytes: Option<u64>,
    pub memory_used_bytes: Option<u64>,
    pub temperature_celsius: Option<f64>,
    pub power_watts: Option<f64>,
    pub power_limit_watts: Option<f64>,
    pub fan_percent: Option<f64>,
    pub fan_rpm: Option<u32>,
    pub stale: bool,
    pub note: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ProcessSnapshot {
    pub pid: u32,
    pub name: String,
    pub cpu_percent: Option<f64>,
    pub memory_bytes: Option<u64>,
}

impl GpuDeviceSnapshot {
    /// 整卡失败且没有历史成功读数时使用的空指标设备。
    pub fn unreadable(
        id: String,
        provider_id: &str,
        name: String,
        vendor: &str,
        note: String,
    ) -> Self {
        Self {
            id,
            provider_id: provider_id.to_string(),
            name,
            vendor: vendor.to_string(),
            utilization_percent: None,
            memory_total_bytes: None,
            memory_used_bytes: None,
            temperature_celsius: None,
            power_watts: None,
            power_limit_watts: None,
            fan_percent: None,
            fan_rpm: None,
            stale: false,
            note: Some(note),
        }
    }

    /// 整卡失败时沿用最近一次成功读数并标记过期。
    pub fn mark_stale(&mut self, note: String) {
        self.stale = true;
        self.note = Some(note);
    }
}
