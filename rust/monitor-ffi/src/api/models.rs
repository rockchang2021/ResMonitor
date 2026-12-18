//! Bridge DTOs mirroring `monitor_core::model` so Flutter Rust Bridge exposes
//! plain Dart classes with fields instead of opaque handles.

use monitor_core::{
    CpuSnapshot as CoreCpu, DiskSnapshot as CoreDisk, GpuDeviceSnapshot as CoreGpuDevice,
    GpuProviderState as CoreGpuProviderState, GpuProviderStatus as CoreGpuProviderStatus,
    GpuSection as CoreGpuSection, MemorySnapshot as CoreMemory, NetworkSnapshot as CoreNetwork,
    ProcessSnapshot as CoreProcess, Snapshot as CoreSnapshot, SystemInfo as CoreSystemInfo,
};

#[derive(Debug, Clone, PartialEq)]
pub struct SystemInfo {
    pub hostname: String,
    pub os_name: String,
    pub os_version: String,
    pub kernel_version: String,
    pub physical_cores: Option<u32>,
    pub logical_cores: u32,
    pub total_memory_bytes: u64,
}

impl From<CoreSystemInfo> for SystemInfo {
    fn from(value: CoreSystemInfo) -> Self {
        Self {
            hostname: value.hostname,
            os_name: value.os_name,
            os_version: value.os_version,
            kernel_version: value.kernel_version,
            physical_cores: value.physical_cores,
            logical_cores: value.logical_cores,
            total_memory_bytes: value.total_memory_bytes,
        }
    }
}

#[derive(Debug, Clone, PartialEq)]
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

impl From<CoreSnapshot> for Snapshot {
    fn from(value: CoreSnapshot) -> Self {
        Self {
            sampled_at_unix_ms: value.sampled_at_unix_ms,
            monotonic_ms: value.monotonic_ms,
            uptime_seconds: value.uptime_seconds,
            cpu: value.cpu.into(),
            memory: value.memory.into(),
            disks: value.disks.into_iter().map(Into::into).collect(),
            networks: value.networks.into_iter().map(Into::into).collect(),
            gpus: value.gpus.into(),
            processes: value.processes.into_iter().map(Into::into).collect(),
        }
    }
}

#[derive(Debug, Clone, PartialEq)]
pub struct CpuSnapshot {
    pub usage_percent: Option<f64>,
    pub per_core_usage_percent: Vec<f64>,
    pub frequency_mhz: Option<u64>,
    pub load_avg_1: Option<f64>,
    pub load_avg_5: Option<f64>,
    pub load_avg_15: Option<f64>,
}

impl From<CoreCpu> for CpuSnapshot {
    fn from(value: CoreCpu) -> Self {
        Self {
            usage_percent: value.usage_percent,
            per_core_usage_percent: value.per_core_usage_percent,
            frequency_mhz: value.frequency_mhz,
            load_avg_1: value.load_avg_1,
            load_avg_5: value.load_avg_5,
            load_avg_15: value.load_avg_15,
        }
    }
}

#[derive(Debug, Clone, PartialEq)]
pub struct MemorySnapshot {
    pub total_bytes: Option<u64>,
    pub used_bytes: Option<u64>,
    pub available_bytes: Option<u64>,
    pub swap_total_bytes: Option<u64>,
    pub swap_used_bytes: Option<u64>,
}

impl From<CoreMemory> for MemorySnapshot {
    fn from(value: CoreMemory) -> Self {
        Self {
            total_bytes: value.total_bytes,
            used_bytes: value.used_bytes,
            available_bytes: value.available_bytes,
            swap_total_bytes: value.swap_total_bytes,
            swap_used_bytes: value.swap_used_bytes,
        }
    }
}

#[derive(Debug, Clone, PartialEq)]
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

impl From<CoreDisk> for DiskSnapshot {
    fn from(value: CoreDisk) -> Self {
        Self {
            id: value.id,
            name: value.name,
            mount_point: value.mount_point,
            file_system: value.file_system,
            kind: value.kind,
            is_removable: value.is_removable,
            is_read_only: value.is_read_only,
            is_pseudo: value.is_pseudo,
            is_duplicate: value.is_duplicate,
            total_bytes: value.total_bytes,
            used_bytes: value.used_bytes,
            available_bytes: value.available_bytes,
            read_bytes_per_sec: value.read_bytes_per_sec,
            write_bytes_per_sec: value.write_bytes_per_sec,
        }
    }
}

#[derive(Debug, Clone, PartialEq)]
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

impl From<CoreNetwork> for NetworkSnapshot {
    fn from(value: CoreNetwork) -> Self {
        Self {
            name: value.name,
            is_up: value.is_up,
            is_loopback: value.is_loopback,
            mac_address: value.mac_address,
            ipv4_addresses: value.ipv4_addresses,
            ipv6_addresses: value.ipv6_addresses,
            received_bytes_per_sec: value.received_bytes_per_sec,
            transmitted_bytes_per_sec: value.transmitted_bytes_per_sec,
            total_received_bytes: value.total_received_bytes,
            total_transmitted_bytes: value.total_transmitted_bytes,
        }
    }
}

#[derive(Debug, Clone, PartialEq)]
pub struct GpuSection {
    pub providers: Vec<GpuProviderStatus>,
    pub devices: Vec<GpuDeviceSnapshot>,
}

impl From<CoreGpuSection> for GpuSection {
    fn from(value: CoreGpuSection) -> Self {
        Self {
            providers: value.providers.into_iter().map(Into::into).collect(),
            devices: value.devices.into_iter().map(Into::into).collect(),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum GpuProviderState {
    Available,
    NoDevice,
    DriverUnavailable,
    PermissionDenied,
    Unsupported,
    Error,
}

impl From<CoreGpuProviderState> for GpuProviderState {
    fn from(value: CoreGpuProviderState) -> Self {
        match value {
            CoreGpuProviderState::Available => Self::Available,
            CoreGpuProviderState::NoDevice => Self::NoDevice,
            CoreGpuProviderState::DriverUnavailable => Self::DriverUnavailable,
            CoreGpuProviderState::PermissionDenied => Self::PermissionDenied,
            CoreGpuProviderState::Unsupported => Self::Unsupported,
            CoreGpuProviderState::Error => Self::Error,
        }
    }
}

#[derive(Debug, Clone, PartialEq)]
pub struct GpuProviderStatus {
    pub provider_id: String,
    pub display_name: String,
    pub state: GpuProviderState,
    pub detail: Option<String>,
}

impl From<CoreGpuProviderStatus> for GpuProviderStatus {
    fn from(value: CoreGpuProviderStatus) -> Self {
        Self {
            provider_id: value.provider_id,
            display_name: value.display_name,
            state: value.state.into(),
            detail: value.detail,
        }
    }
}

#[derive(Debug, Clone, PartialEq)]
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

impl From<CoreGpuDevice> for GpuDeviceSnapshot {
    fn from(value: CoreGpuDevice) -> Self {
        Self {
            id: value.id,
            provider_id: value.provider_id,
            name: value.name,
            vendor: value.vendor,
            utilization_percent: value.utilization_percent,
            memory_total_bytes: value.memory_total_bytes,
            memory_used_bytes: value.memory_used_bytes,
            temperature_celsius: value.temperature_celsius,
            power_watts: value.power_watts,
            power_limit_watts: value.power_limit_watts,
            fan_percent: value.fan_percent,
            fan_rpm: value.fan_rpm,
            stale: value.stale,
            note: value.note,
        }
    }
}

#[derive(Debug, Clone, PartialEq)]
pub struct ProcessSnapshot {
    pub pid: u32,
    pub name: String,
    pub cpu_percent: Option<f64>,
    pub memory_bytes: Option<u64>,
}

impl From<CoreProcess> for ProcessSnapshot {
    fn from(value: CoreProcess) -> Self {
        Self {
            pid: value.pid,
            name: value.name,
            cpu_percent: value.cpu_percent,
            memory_bytes: value.memory_bytes,
        }
    }
}
