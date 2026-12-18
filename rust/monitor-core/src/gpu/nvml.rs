//! NVIDIA provider backed by NVML through dynamic loading.

use nvml_wrapper::enum_wrappers::device::TemperatureSensor;
use nvml_wrapper::error::NvmlError;
use nvml_wrapper::Nvml;

use super::{
    normalize_memory, sanitize_non_negative_value, sanitize_percent_value, GpuProvider,
    ProviderOutput, PROVIDER_NVIDIA,
};
use crate::model::{GpuDeviceSnapshot, GpuProviderState, GpuProviderStatus};

const DISPLAY_NAME: &str = "NVIDIA（NVML）";

#[derive(Debug, Clone, Default, PartialEq)]
pub struct RawNvmlReadings {
    pub utilization_percent: Option<f64>,
    pub memory_total_bytes: Option<u64>,
    pub memory_used_bytes: Option<u64>,
    pub temperature_celsius: Option<f64>,
    pub power_watts: Option<f64>,
    pub power_limit_watts: Option<f64>,
    pub fan_percent: Option<f64>,
}

/// Milliseconds-to-watts conversion (NVML reports milliwatts).
pub fn milliwatts_to_watts(milliwatts: u32) -> f64 {
    milliwatts as f64 / 1000.0
}

/// Normalizes raw NVML readings so every exposed value is finite and in range.
pub fn sanitize_readings(raw: RawNvmlReadings) -> RawNvmlReadings {
    let (memory_total_bytes, memory_used_bytes) =
        normalize_memory(raw.memory_total_bytes, raw.memory_used_bytes);
    RawNvmlReadings {
        utilization_percent: raw.utilization_percent.and_then(sanitize_percent_value),
        memory_total_bytes,
        memory_used_bytes,
        temperature_celsius: raw
            .temperature_celsius
            .and_then(sanitize_non_negative_value),
        power_watts: raw.power_watts.and_then(sanitize_non_negative_value),
        power_limit_watts: raw
            .power_limit_watts
            .filter(|value| *value > 0.0)
            .and_then(sanitize_non_negative_value),
        fan_percent: raw.fan_percent.and_then(sanitize_percent_value),
    }
}

fn is_unsupported(error: &NvmlError) -> bool {
    matches!(error, NvmlError::NotSupported | NvmlError::InvalidArg)
}

/// Optional fields degrade individually to `None` only for "not supported" errors.
/// Other errors are treated as a whole-device read failure so retained values can be
/// marked stale instead of silently disappearing.
fn optional_field<T>(result: Result<T, NvmlError>) -> Result<Option<T>, NvmlError> {
    match result {
        Ok(value) => Ok(Some(value)),
        Err(error) if is_unsupported(&error) => Ok(None),
        Err(error) => Err(error),
    }
}

fn read_device(device: &nvml_wrapper::Device<'_>) -> Result<RawNvmlReadings, NvmlError> {
    let utilization = optional_field(device.utilization_rates())?;
    let memory = optional_field(device.memory_info())?;
    let temperature = optional_field(device.temperature(TemperatureSensor::Gpu))?;
    let power = optional_field(device.power_usage())?;
    let power_limit = optional_field(device.power_management_limit())?;
    let fan = optional_field(device.fan_speed(0))?;

    Ok(sanitize_readings(RawNvmlReadings {
        utilization_percent: utilization.map(|value| value.gpu as f64),
        memory_total_bytes: memory.as_ref().map(|info| info.total),
        memory_used_bytes: memory.as_ref().map(|info| info.used),
        temperature_celsius: temperature.map(|value| value as f64),
        power_watts: power.map(milliwatts_to_watts),
        power_limit_watts: power_limit.map(milliwatts_to_watts),
        fan_percent: fan.map(|value| value as f64),
    }))
}

fn classify_init_error(error: &NvmlError) -> GpuProviderState {
    match error {
        NvmlError::NoPermission => GpuProviderState::PermissionDenied,
        NvmlError::LibraryNotFound | NvmlError::DriverNotLoaded | NvmlError::NotSupported => {
            GpuProviderState::DriverUnavailable
        }
        _ => GpuProviderState::DriverUnavailable,
    }
}

fn init_detail(state: GpuProviderState, error: &NvmlError) -> String {
    match state {
        GpuProviderState::PermissionDenied => format!("无权限访问 NVIDIA 驱动：{error}"),
        GpuProviderState::DriverUnavailable => format!("NVIDIA 驱动不可用：{error}"),
        _ => format!("NVIDIA NVML 初始化失败：{error}"),
    }
}

struct NvmlTrackedDevice {
    index: u32,
    id: String,
    name: String,
    last_good: Option<GpuDeviceSnapshot>,
}

pub struct NvmlProvider {
    nvml: Option<Nvml>,
    devices: Vec<NvmlTrackedDevice>,
    unavailable: Option<GpuProviderStatus>,
}

impl NvmlProvider {
    /// Probes NVML without ever panicking; driver absence becomes a status.
    pub fn probe() -> Self {
        match Nvml::init() {
            Err(error) => {
                let state = classify_init_error(&error);
                Self {
                    nvml: None,
                    devices: Vec::new(),
                    unavailable: Some(GpuProviderStatus {
                        provider_id: PROVIDER_NVIDIA.to_string(),
                        display_name: DISPLAY_NAME.to_string(),
                        state,
                        detail: Some(init_detail(state, &error)),
                    }),
                }
            }
            Ok(nvml) => {
                let count = match nvml.device_count() {
                    Ok(count) => count,
                    Err(error) => {
                        let state = classify_init_error(&error);
                        return Self {
                            nvml: None,
                            devices: Vec::new(),
                            unavailable: Some(GpuProviderStatus {
                                provider_id: PROVIDER_NVIDIA.to_string(),
                                display_name: DISPLAY_NAME.to_string(),
                                state,
                                detail: Some(init_detail(state, &error)),
                            }),
                        };
                    }
                };

                let mut devices = Vec::new();
                let mut last_error: Option<NvmlError> = None;
                for index in 0..count {
                    match nvml.device_by_index(index) {
                        Ok(device) => {
                            let name = device
                                .name()
                                .ok()
                                .map(|value| value.trim().to_string())
                                .filter(|value| !value.is_empty())
                                .unwrap_or_else(|| format!("NVIDIA GPU {index}"));
                            let id = device
                                .uuid()
                                .ok()
                                .map(|value| value.trim().to_string())
                                .filter(|value| !value.is_empty())
                                .map(|uuid| format!("nvidia:{uuid}"))
                                .unwrap_or_else(|| format!("nvidia:{index}"));
                            devices.push(NvmlTrackedDevice {
                                index,
                                id,
                                name,
                                last_good: None,
                            });
                        }
                        Err(error) => last_error = Some(error),
                    }
                }

                if count > 0 && devices.is_empty() {
                    let error = last_error;
                    let state = error
                        .as_ref()
                        .map(classify_init_error)
                        .unwrap_or(GpuProviderState::Error);
                    let detail = error
                        .as_ref()
                        .map(|e| init_detail(state, e))
                        .unwrap_or_else(|| "NVIDIA 显卡枚举失败".to_string());
                    return Self {
                        nvml: None,
                        devices: Vec::new(),
                        unavailable: Some(GpuProviderStatus {
                            provider_id: PROVIDER_NVIDIA.to_string(),
                            display_name: DISPLAY_NAME.to_string(),
                            state,
                            detail: Some(detail),
                        }),
                    };
                }

                let status = if devices.is_empty() {
                    GpuProviderStatus {
                        provider_id: PROVIDER_NVIDIA.to_string(),
                        display_name: DISPLAY_NAME.to_string(),
                        state: GpuProviderState::NoDevice,
                        detail: Some("NVML 可用，但未检测到 NVIDIA 显卡".to_string()),
                    }
                } else {
                    GpuProviderStatus {
                        provider_id: PROVIDER_NVIDIA.to_string(),
                        display_name: DISPLAY_NAME.to_string(),
                        state: GpuProviderState::Available,
                        detail: None,
                    }
                };

                Self {
                    nvml: Some(nvml),
                    devices,
                    unavailable: Some(status),
                }
            }
        }
    }
}

fn nvml_snapshot_from_readings(
    device: &NvmlTrackedDevice,
    readings: RawNvmlReadings,
) -> GpuDeviceSnapshot {
    GpuDeviceSnapshot {
        id: device.id.clone(),
        provider_id: PROVIDER_NVIDIA.to_string(),
        name: device.name.clone(),
        vendor: "NVIDIA".to_string(),
        utilization_percent: readings.utilization_percent,
        memory_total_bytes: readings.memory_total_bytes,
        memory_used_bytes: readings.memory_used_bytes,
        temperature_celsius: readings.temperature_celsius,
        power_watts: readings.power_watts,
        power_limit_watts: readings.power_limit_watts,
        fan_percent: readings.fan_percent,
        fan_rpm: None,
        stale: false,
        note: None,
    }
}

/// Applies one device read result. `None` means the card vanished (`GpuLost`)
/// and must be removed; otherwise a snapshot is returned and the device kept.
fn nvml_apply_reading_result(
    device: &mut NvmlTrackedDevice,
    result: Result<RawNvmlReadings, NvmlError>,
) -> Option<GpuDeviceSnapshot> {
    match result {
        Ok(readings) => {
            let snapshot = nvml_snapshot_from_readings(device, readings);
            device.last_good = Some(snapshot.clone());
            Some(snapshot)
        }
        Err(NvmlError::GpuLost) => None,
        Err(error) => {
            let reason = format!("读取 NVIDIA 显卡失败：{error}");
            if let Some(previous) = device.last_good.clone() {
                let mut stale = previous;
                stale.mark_stale(format!("{reason}；显示上次成功读数"));
                Some(stale)
            } else {
                Some(GpuDeviceSnapshot::unreadable(
                    device.id.clone(),
                    PROVIDER_NVIDIA,
                    device.name.clone(),
                    "NVIDIA",
                    format!("{reason}；尚无成功读数"),
                ))
            }
        }
    }
}

impl GpuProvider for NvmlProvider {
    fn sample(&mut self) -> ProviderOutput {
        let Some(nvml) = self.nvml.as_ref() else {
            return ProviderOutput {
                status: self
                    .unavailable
                    .clone()
                    .unwrap_or_else(|| GpuProviderStatus {
                        provider_id: PROVIDER_NVIDIA.to_string(),
                        display_name: DISPLAY_NAME.to_string(),
                        state: GpuProviderState::DriverUnavailable,
                        detail: Some("NVIDIA 驱动不可用".to_string()),
                    }),
                devices: Vec::new(),
            };
        };

        let previous = std::mem::take(&mut self.devices);
        let mut next_devices = Vec::new();
        let mut snapshots = Vec::new();

        for mut device in previous {
            let result = nvml
                .device_by_index(device.index)
                .and_then(|handle| read_device(&handle));
            if let Some(snapshot) = nvml_apply_reading_result(&mut device, result) {
                snapshots.push(snapshot);
                next_devices.push(device);
            }
        }

        self.devices = next_devices;
        let status = if self.devices.is_empty() {
            GpuProviderStatus {
                provider_id: PROVIDER_NVIDIA.to_string(),
                display_name: DISPLAY_NAME.to_string(),
                state: GpuProviderState::NoDevice,
                detail: Some("未检测到可用的 NVIDIA 显卡".to_string()),
            }
        } else {
            GpuProviderStatus {
                provider_id: PROVIDER_NVIDIA.to_string(),
                display_name: DISPLAY_NAME.to_string(),
                state: GpuProviderState::Available,
                detail: None,
            }
        };

        ProviderOutput {
            status,
            devices: snapshots,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn sanitizes_out_of_range_and_non_finite_values() {
        let raw = RawNvmlReadings {
            utilization_percent: Some(120.0),
            memory_total_bytes: Some(8),
            memory_used_bytes: Some(9),
            temperature_celsius: Some(-5.0),
            power_watts: Some(f64::NAN),
            power_limit_watts: Some(0.0),
            fan_percent: Some(-3.0),
        };
        let clean = sanitize_readings(raw);
        assert_eq!(clean.utilization_percent, Some(100.0));
        assert_eq!(clean.memory_total_bytes, Some(8));
        assert_eq!(clean.memory_used_bytes, Some(8));
        assert_eq!(clean.temperature_celsius, None);
        assert_eq!(clean.power_watts, None);
        assert_eq!(clean.power_limit_watts, None);
        assert_eq!(clean.fan_percent, Some(0.0));
    }

    #[test]
    fn preserves_valid_fields_and_converts_milliwatts() {
        let raw = RawNvmlReadings {
            utilization_percent: Some(37.0),
            memory_total_bytes: Some(8_589_934_592),
            memory_used_bytes: Some(2_147_483_648),
            temperature_celsius: Some(56.0),
            power_watts: Some(milliwatts_to_watts(45_000)),
            power_limit_watts: Some(milliwatts_to_watts(150_000)),
            fan_percent: Some(35.0),
        };
        let clean = sanitize_readings(raw.clone());
        assert_eq!(clean, raw);
        assert_eq!(milliwatts_to_watts(45_000), 45.0);
        assert_eq!(milliwatts_to_watts(0), 0.0);
    }

    #[test]
    fn nan_inputs_become_unknown_not_zero() {
        let clean = sanitize_readings(RawNvmlReadings {
            utilization_percent: Some(f64::NAN),
            fan_percent: Some(f64::INFINITY),
            memory_total_bytes: Some(0),
            memory_used_bytes: None,
            temperature_celsius: Some(f64::NAN),
            power_watts: None,
            power_limit_watts: None,
        });
        assert_eq!(clean.utilization_percent, None);
        assert_eq!(clean.fan_percent, None);
        assert_eq!(clean.temperature_celsius, None);
        assert_eq!(clean.memory_total_bytes, Some(0));
    }

    #[test]
    fn failure_keeps_last_good_reading_and_marks_stale() {
        let mut device = NvmlTrackedDevice {
            index: 0,
            id: "nvidia:GPU-1".to_string(),
            name: "Test GPU".to_string(),
            last_good: None,
        };
        let readings = RawNvmlReadings {
            utilization_percent: Some(42.0),
            memory_total_bytes: Some(1024),
            memory_used_bytes: Some(512),
            ..RawNvmlReadings::default()
        };
        let first = nvml_apply_reading_result(&mut device, Ok(readings))
            .expect("first read should keep device");
        assert!(!first.stale);
        assert_eq!(first.utilization_percent, Some(42.0));

        let second = nvml_apply_reading_result(&mut device, Err(NvmlError::Uninitialized))
            .expect("failure with last good should keep device");
        assert!(second.stale);
        assert_eq!(second.utilization_percent, Some(42.0));
        assert!(second
            .note
            .as_ref()
            .is_some_and(|note| note.contains("上次成功读数")));
    }

    #[test]
    fn failure_without_history_reports_unreadable_device_with_note() {
        let mut device = NvmlTrackedDevice {
            index: 0,
            id: "nvidia:GPU-2".to_string(),
            name: "Test GPU".to_string(),
            last_good: None,
        };
        let snapshot = nvml_apply_reading_result(&mut device, Err(NvmlError::Uninitialized))
            .expect("failure without history should still report device");
        assert!(snapshot.utilization_percent.is_none());
        assert!(snapshot.memory_total_bytes.is_none());
        assert!(snapshot
            .note
            .as_ref()
            .is_some_and(|note| note.contains("尚无成功读数")));
    }

    #[test]
    fn gpu_lost_drops_the_device() {
        let mut device = NvmlTrackedDevice {
            index: 0,
            id: "nvidia:GPU-3".to_string(),
            name: "Test GPU".to_string(),
            last_good: None,
        };
        let removed = nvml_apply_reading_result(&mut device, Err(NvmlError::GpuLost));
        assert!(removed.is_none());
    }

    #[test]
    fn utilization_boundaries_are_clamped() {
        let low = sanitize_readings(RawNvmlReadings {
            utilization_percent: Some(-1.0),
            ..RawNvmlReadings::default()
        });
        let high = sanitize_readings(RawNvmlReadings {
            utilization_percent: Some(100.5),
            ..RawNvmlReadings::default()
        });
        assert_eq!(low.utilization_percent, Some(0.0));
        assert_eq!(high.utilization_percent, Some(100.0));
    }

    #[test]
    fn init_errors_map_to_expected_provider_states() {
        assert_eq!(
            classify_init_error(&NvmlError::NoPermission),
            GpuProviderState::PermissionDenied
        );
        assert_eq!(
            classify_init_error(&NvmlError::DriverNotLoaded),
            GpuProviderState::DriverUnavailable
        );
        assert_eq!(
            classify_init_error(&NvmlError::LibraryNotFound),
            GpuProviderState::DriverUnavailable
        );
    }

    #[test]
    fn probe_on_host_without_driver_reports_reason_without_panicking() {
        let mut provider = NvmlProvider::probe();
        let output = provider.sample();
        assert_eq!(output.status.provider_id, PROVIDER_NVIDIA);
        assert_eq!(output.status.display_name, DISPLAY_NAME);
        if output.status.state != GpuProviderState::Available {
            assert!(output.status.detail.as_ref().is_some_and(|d| !d.is_empty()));
            assert!(
                output.devices.is_empty(),
                "no devices should be invented without a driver"
            );
        }
    }
}
