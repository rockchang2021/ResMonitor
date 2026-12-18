//! GPU detection providers. Each provider reports its own status and devices so
//! unsupported or missing drivers never fail the whole snapshot.

pub mod nvml;
pub mod sysfs_amd;

use crate::model::{GpuDeviceSnapshot, GpuProviderStatus, GpuSection};

pub const PROVIDER_NVIDIA: &str = "nvidia-nvml";
pub const PROVIDER_AMD: &str = "amd-sysfs";

/// Output of one provider for one sampling cycle.
pub struct ProviderOutput {
    pub status: GpuProviderStatus,
    pub devices: Vec<GpuDeviceSnapshot>,
}

pub trait GpuProvider: Send {
    fn sample(&mut self) -> ProviderOutput;
}

pub struct GpuRegistry {
    providers: Vec<Box<dyn GpuProvider>>,
}

impl GpuRegistry {
    pub fn new() -> Self {
        Self {
            providers: vec![
                Box::new(nvml::NvmlProvider::probe()),
                Box::new(sysfs_amd::AmdSysfsProvider::probe_default()),
            ],
        }
    }

    /// Returns exactly two providers in a fixed order, even when no GPU is available.
    pub fn sample(&mut self) -> GpuSection {
        let mut section = GpuSection::default();
        for provider in &mut self.providers {
            let output = provider.sample();
            section.providers.push(output.status);
            section.devices.extend(output.devices);
        }
        section
    }
}

impl Default for GpuRegistry {
    fn default() -> Self {
        Self::new()
    }
}

pub(super) fn sanitize_percent_value(value: f64) -> Option<f64> {
    value.is_finite().then(|| value.clamp(0.0, 100.0))
}

pub(super) fn sanitize_non_negative_value(value: f64) -> Option<f64> {
    (value.is_finite() && value >= 0.0).then_some(value)
}

pub(super) fn normalize_memory(
    total: Option<u64>,
    used: Option<u64>,
) -> (Option<u64>, Option<u64>) {
    match (total, used) {
        (Some(total), Some(used)) if used > total => (Some(total), Some(total)),
        other => other,
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::model::GpuProviderState;

    #[test]
    fn registry_always_reports_both_providers_and_valid_device_values() {
        let mut registry = GpuRegistry::new();
        let section = registry.sample();
        assert_eq!(section.providers.len(), 2);
        assert_eq!(section.providers[0].provider_id, PROVIDER_NVIDIA);
        assert_eq!(section.providers[1].provider_id, PROVIDER_AMD);
        for provider in &section.providers {
            if provider.state != GpuProviderState::Available {
                assert!(
                    provider
                        .detail
                        .as_ref()
                        .is_some_and(|detail| !detail.trim().is_empty()),
                    "non-available provider must explain why: {}",
                    provider.provider_id
                );
            }
        }
        for device in &section.devices {
            assert!(device.id.starts_with("nvidia:") || device.id.starts_with("amd:"));
            assert!(matches!(device.vendor.as_str(), "NVIDIA" | "AMD"));
            for percent in [
                device.utilization_percent,
                device.fan_percent,
                device
                    .memory_total_bytes
                    .zip(device.memory_used_bytes)
                    .and_then(|(total, used)| {
                        (total > 0).then_some(used as f64 / total as f64 * 100.0)
                    }),
            ]
            .into_iter()
            .flatten()
            {
                assert!((0.0..=100.0).contains(&percent));
                assert!(percent.is_finite());
            }
            if let (Some(total), Some(used)) = (device.memory_total_bytes, device.memory_used_bytes)
            {
                assert!(used <= total);
            }
            if device.stale {
                assert!(device.note.is_some(), "stale device must carry a reason");
            }
        }
    }
}
