//! Linux AMD GPU provider reading the amdgpu sysfs interface.
//!
//! The sysfs root is injectable so mapping, fallback and permission handling can be
//! tested with temporary fixtures without a real AMD device.

use std::collections::HashMap;
use std::fs;
use std::io;
use std::path::{Path, PathBuf};

use super::{
    sanitize_non_negative_value, sanitize_percent_value, GpuProvider, ProviderOutput, PROVIDER_AMD,
};
use crate::model::{GpuDeviceSnapshot, GpuProviderState, GpuProviderStatus};

const DISPLAY_NAME: &str = "AMD（Linux sysfs）";
const AMD_VENDOR_ID: &str = "0x1002";

#[derive(Debug, Clone)]
struct AmdCardInfo {
    id: String,
    name: String,
    device_dir: PathBuf,
}

#[derive(Clone)]
struct TrackedAmd {
    card: AmdCardInfo,
    last_good: Option<GpuDeviceSnapshot>,
}

struct ScanResult {
    cards: Vec<AmdCardInfo>,
    access_denied: bool,
    error: Option<String>,
}

fn is_card_directory(name: &str) -> bool {
    let Some(rest) = name.strip_prefix("card") else {
        return false;
    };
    !rest.is_empty() && rest.chars().all(|ch| ch.is_ascii_digit())
}

fn parse_uevent(text: &str) -> HashMap<String, String> {
    text.lines()
        .filter_map(|line| line.split_once('='))
        .map(|(key, value)| (key.trim().to_string(), value.trim().to_string()))
        .filter(|(_, value)| !value.is_empty())
        .collect()
}

fn scan_cards(root: &Path) -> ScanResult {
    let drm_dir = root.join("class").join("drm");
    let entries = match fs::read_dir(&drm_dir) {
        Ok(entries) => entries,
        Err(error) if error.kind() == io::ErrorKind::NotFound => {
            return ScanResult {
                cards: Vec::new(),
                access_denied: false,
                error: None,
            };
        }
        Err(error) if error.kind() == io::ErrorKind::PermissionDenied => {
            return ScanResult {
                cards: Vec::new(),
                access_denied: true,
                error: None,
            };
        }
        Err(error) => {
            return ScanResult {
                cards: Vec::new(),
                access_denied: false,
                error: Some(format!("无法枚举 {}：{error}", drm_dir.display())),
            };
        }
    };

    let mut card_dirs: Vec<(String, PathBuf)> = entries
        .flatten()
        .filter_map(|entry| {
            let name = entry.file_name().to_string_lossy().into_owned();
            is_card_directory(&name).then(|| (name, entry.path()))
        })
        .collect();
    card_dirs.sort_by(|a, b| a.0.cmp(&b.0));

    let mut cards = Vec::new();
    let mut access_denied = false;
    let mut errors = Vec::new();

    for (card_name, card_dir) in card_dirs {
        let device_dir = card_dir.join("device");
        if !device_dir.is_dir() {
            continue;
        }
        let vendor = match fs::read_to_string(device_dir.join("vendor")) {
            Ok(text) => text.trim().to_ascii_lowercase(),
            Err(error) if error.kind() == io::ErrorKind::NotFound => continue,
            Err(error) if error.kind() == io::ErrorKind::PermissionDenied => {
                access_denied = true;
                continue;
            }
            Err(error) => {
                errors.push(format!("{card_name}/device/vendor：{error}"));
                continue;
            }
        };
        if vendor != AMD_VENDOR_ID {
            continue;
        }

        let uevent = fs::read_to_string(device_dir.join("uevent")).unwrap_or_default();
        let keys = parse_uevent(&uevent);
        let pci_slot = keys.get("PCI_SLOT_NAME").cloned();
        let pci_id = keys.get("PCI_ID").cloned();
        let product_name = fs::read_to_string(device_dir.join("product_name"))
            .ok()
            .map(|text| text.trim().to_string())
            .filter(|text| !text.is_empty());

        let id = match pci_slot.as_deref() {
            Some(slot) if !slot.is_empty() => format!("amd:{slot}"),
            _ => format!("amd:{card_name}"),
        };
        let name = product_name
            .or_else(|| pci_id.as_ref().map(|id| format!("AMD GPU ({id})")))
            .unwrap_or_else(|| format!("AMD GPU ({card_name})"));

        cards.push(AmdCardInfo {
            id,
            name,
            device_dir,
        });
    }

    // Vendor read errors are only surfaced as a scan failure when no AMD card was found.
    let error = if cards.is_empty() && !errors.is_empty() {
        Some(errors.join("；"))
    } else {
        None
    };

    ScanResult {
        cards,
        access_denied,
        error,
    }
}

#[derive(Default)]
struct Reading {
    utilization_percent: Option<f64>,
    memory_total_bytes: Option<u64>,
    memory_used_bytes: Option<u64>,
    temperature_celsius: Option<f64>,
    power_watts: Option<f64>,
    fan_rpm: Option<u32>,
}

impl Reading {
    fn any_metric(&self) -> bool {
        self.utilization_percent.is_some()
            || self.memory_total_bytes.is_some()
            || self.memory_used_bytes.is_some()
            || self.temperature_celsius.is_some()
            || self.power_watts.is_some()
            || self.fan_rpm.is_some()
    }
}

fn push_unique(list: &mut Vec<String>, field: &str) {
    if !list.iter().any(|item| item == field) {
        list.push(field.to_string());
    }
}

/// Reads a sysfs text file, distinguishing missing files from denied ones.
fn read_text(
    path: &Path,
    field: &str,
    denied: &mut Vec<String>,
    errors: &mut Vec<String>,
) -> Option<String> {
    match fs::read_to_string(path) {
        Ok(text) => Some(text.trim().to_string()),
        Err(error) if error.kind() == io::ErrorKind::NotFound => None,
        Err(error) if error.kind() == io::ErrorKind::PermissionDenied => {
            push_unique(denied, field);
            None
        }
        Err(error) => {
            errors.push(format!("{field}：{error}"));
            None
        }
    }
}

fn find_hwmon_dir(device_dir: &Path, denied: &mut Vec<String>) -> Option<PathBuf> {
    let hwmon_root = device_dir.join("hwmon");
    let entries = match fs::read_dir(&hwmon_root) {
        Ok(entries) => entries,
        Err(error) if error.kind() == io::ErrorKind::PermissionDenied => {
            push_unique(denied, "hwmon");
            return None;
        }
        Err(_) => return None,
    };
    let mut dirs: Vec<PathBuf> = entries
        .flatten()
        .map(|entry| entry.path())
        .filter(|path| path.is_dir())
        .collect();
    dirs.sort();
    dirs.into_iter().next()
}

fn find_hwmon_file(
    hwmon_dir: &Path,
    preferred: &str,
    prefix: &str,
    suffix: &str,
    denied: &mut Vec<String>,
) -> Option<PathBuf> {
    let preferred_path = hwmon_dir.join(preferred);
    if preferred_path.exists() {
        return Some(preferred_path);
    }
    let entries = match fs::read_dir(hwmon_dir) {
        Ok(entries) => entries,
        Err(error) if error.kind() == io::ErrorKind::PermissionDenied => {
            push_unique(denied, "hwmon");
            return None;
        }
        Err(_) => return None,
    };
    let mut candidates: Vec<String> = entries
        .flatten()
        .filter_map(|entry| entry.file_name().into_string().ok())
        .filter(|name| {
            name.strip_prefix(prefix)
                .and_then(|rest| rest.strip_suffix(suffix))
                .is_some_and(|middle| {
                    !middle.is_empty() && middle.chars().all(|ch| ch.is_ascii_digit())
                })
        })
        .collect();
    candidates.sort();
    candidates.first().map(|name| hwmon_dir.join(name))
}

fn parse_number(text: &str) -> Option<f64> {
    text.trim()
        .parse::<f64>()
        .ok()
        .filter(|value| value.is_finite())
}

fn parse_u64(text: &str) -> Option<u64> {
    text.trim().parse::<u64>().ok()
}

fn read_card(card: &AmdCardInfo, denied: &mut Vec<String>, errors: &mut Vec<String>) -> Reading {
    let dir = &card.device_dir;

    let utilization_percent = read_text(&dir.join("gpu_busy_percent"), "利用率", denied, errors)
        .and_then(|text| parse_number(&text))
        .and_then(sanitize_percent_value);

    let vram_total = read_text(&dir.join("mem_info_vram_total"), "显存总量", denied, errors)
        .and_then(|text| parse_u64(&text));
    let vram_used = read_text(&dir.join("mem_info_vram_used"), "显存已用", denied, errors)
        .and_then(|text| parse_u64(&text));
    let (memory_total_bytes, memory_used_bytes) = match (vram_total, vram_used) {
        (Some(total), Some(used)) if used > total => (None, None),
        other => other,
    };

    let hwmon = find_hwmon_dir(dir, denied);
    let temperature_celsius = hwmon.as_deref().and_then(|hwmon_dir| {
        let path = find_hwmon_file(hwmon_dir, "temp1_input", "temp", "_input", denied)?;
        read_text(&path, "温度", denied, errors)
            .and_then(|text| parse_number(&text))
            .map(|millidegrees| millidegrees / 1000.0)
            .and_then(sanitize_non_negative_value)
    });

    let power_watts = hwmon.as_deref().and_then(|hwmon_dir| {
        let path = if hwmon_dir.join("power1_average").exists() {
            hwmon_dir.join("power1_average")
        } else if hwmon_dir.join("power1_input").exists() {
            hwmon_dir.join("power1_input")
        } else {
            return None;
        };
        read_text(&path, "功耗", denied, errors)
            .and_then(|text| parse_number(&text))
            .map(|microwatts| microwatts / 1_000_000.0)
            .and_then(sanitize_non_negative_value)
    });

    let fan_rpm = hwmon.as_deref().and_then(|hwmon_dir| {
        let path = find_hwmon_file(hwmon_dir, "fan1_input", "fan", "_input", denied)?;
        read_text(&path, "风扇", denied, errors).and_then(|text| text.parse::<u32>().ok())
    });

    Reading {
        utilization_percent,
        memory_total_bytes,
        memory_used_bytes,
        temperature_celsius,
        power_watts,
        fan_rpm,
    }
}

fn unavailable_status(state: GpuProviderState, detail: impl Into<String>) -> GpuProviderStatus {
    GpuProviderStatus {
        provider_id: PROVIDER_AMD.to_string(),
        display_name: DISPLAY_NAME.to_string(),
        state,
        detail: Some(detail.into()),
    }
}

fn snapshot_from_reading(
    card: &AmdCardInfo,
    reading: &Reading,
    note: Option<String>,
) -> GpuDeviceSnapshot {
    GpuDeviceSnapshot {
        id: card.id.clone(),
        provider_id: PROVIDER_AMD.to_string(),
        name: card.name.clone(),
        vendor: "AMD".to_string(),
        utilization_percent: reading.utilization_percent,
        memory_total_bytes: reading.memory_total_bytes,
        memory_used_bytes: reading.memory_used_bytes,
        temperature_celsius: reading.temperature_celsius,
        power_watts: reading.power_watts,
        power_limit_watts: None,
        fan_percent: None,
        fan_rpm: reading.fan_rpm,
        stale: false,
        note,
    }
}

pub struct AmdSysfsProvider {
    root: PathBuf,
    supported: bool,
    tracked: Vec<TrackedAmd>,
}

impl AmdSysfsProvider {
    /// Production probe: only Linux exposes the amdgpu sysfs interface.
    pub fn probe_default() -> Self {
        Self {
            root: PathBuf::from("/sys"),
            supported: cfg!(target_os = "linux"),
            tracked: Vec::new(),
        }
    }

    /// Testable constructor with an injected sysfs root.
    pub fn new_with_root(root: PathBuf) -> Self {
        Self {
            root,
            supported: true,
            tracked: Vec::new(),
        }
    }

    fn stale_existing(&mut self, reason: &str) -> Vec<GpuDeviceSnapshot> {
        self.tracked
            .iter()
            .filter_map(|tracked| {
                let previous = tracked.last_good.clone()?;
                let mut stale = previous;
                stale.mark_stale(format!("{reason}；显示上次成功读数"));
                Some(stale)
            })
            .collect()
    }
}

impl GpuProvider for AmdSysfsProvider {
    fn sample(&mut self) -> ProviderOutput {
        if !self.supported {
            self.tracked.clear();
            return ProviderOutput {
                status: unavailable_status(
                    GpuProviderState::Unsupported,
                    "当前系统不支持 AMD sysfs 采集（仅 Linux）",
                ),
                devices: Vec::new(),
            };
        }

        let scan = scan_cards(&self.root);
        if let Some(error) = scan.error {
            let devices = self.stale_existing(&error);
            return ProviderOutput {
                status: unavailable_status(
                    GpuProviderState::Error,
                    format!("扫描 AMD 显卡失败：{error}"),
                ),
                devices,
            };
        }
        if scan.cards.is_empty() {
            self.tracked.clear();
            return ProviderOutput {
                status: if scan.access_denied {
                    unavailable_status(
                        GpuProviderState::PermissionDenied,
                        "无权限读取 AMD 显卡 sysfs 信息",
                    )
                } else {
                    unavailable_status(
                        GpuProviderState::NoDevice,
                        "未发现 AMD 显卡（vendor 0x1002）",
                    )
                },
                devices: Vec::new(),
            };
        }

        let previous: HashMap<String, TrackedAmd> = std::mem::take(&mut self.tracked)
            .into_iter()
            .map(|tracked| (tracked.card.id.clone(), tracked))
            .collect();

        let mut next_tracked = Vec::with_capacity(scan.cards.len());
        let mut devices = Vec::with_capacity(scan.cards.len());
        let mut fresh_successes = 0usize;
        let mut any_denied = scan.access_denied;

        for card in scan.cards {
            let mut tracked = previous.get(&card.id).cloned().unwrap_or(TrackedAmd {
                card: card.clone(),
                last_good: None,
            });
            tracked.card = card.clone();

            let mut denied_fields = Vec::new();
            let mut errors = Vec::new();
            let reading = read_card(&card, &mut denied_fields, &mut errors);
            if !denied_fields.is_empty() {
                any_denied = true;
            }

            if reading.any_metric() {
                fresh_successes += 1;
                let note = if denied_fields.is_empty() {
                    None
                } else {
                    Some(format!(
                        "部分字段因权限不足不可读：{}",
                        denied_fields.join("、")
                    ))
                };
                let snapshot = snapshot_from_reading(&card, &reading, note);
                tracked.last_good = Some(snapshot.clone());
                devices.push(snapshot);
            } else {
                let reason = if !denied_fields.is_empty() {
                    format!(
                        "权限不足，无法读取 AMD 显卡读数（{}）",
                        denied_fields.join("、")
                    )
                } else if !errors.is_empty() {
                    format!("读取 AMD 显卡失败：{}", errors.join("；"))
                } else {
                    "未能读取 AMD 显卡读数（sysfs 文件不存在或不可读）".to_string()
                };
                if let Some(previous) = tracked.last_good.clone() {
                    let mut stale = previous;
                    stale.mark_stale(format!("{reason}；显示上次成功读数"));
                    devices.push(stale);
                } else {
                    devices.push(GpuDeviceSnapshot::unreadable(
                        card.id.clone(),
                        PROVIDER_AMD,
                        card.name.clone(),
                        "AMD",
                        format!("{reason}；尚无成功读数"),
                    ));
                }
            }
            next_tracked.push(tracked);
        }

        self.tracked = next_tracked;

        let status = if fresh_successes == 0 && any_denied {
            unavailable_status(
                GpuProviderState::PermissionDenied,
                "AMD 显卡 sysfs 文件权限不足，无法读取读数",
            )
        } else {
            GpuProviderStatus {
                provider_id: PROVIDER_AMD.to_string(),
                display_name: DISPLAY_NAME.to_string(),
                state: GpuProviderState::Available,
                detail: None,
            }
        };

        ProviderOutput { status, devices }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn write_file(path: &Path, text: &str) {
        if let Some(parent) = path.parent() {
            fs::create_dir_all(parent).unwrap();
        }
        fs::write(path, text).unwrap();
    }

    fn card_device_dir(root: &Path, card: &str, vendor: &str) -> PathBuf {
        let device = root.join("class").join("drm").join(card).join("device");
        fs::create_dir_all(&device).unwrap();
        write_file(&device.join("vendor"), &format!("{vendor}\n"));
        device
    }

    fn write_full_amd_metrics(device: &Path, utilization: &str) {
        write_file(
            &device.join("gpu_busy_percent"),
            &format!("{utilization}\n"),
        );
        write_file(&device.join("mem_info_vram_total"), "8589934592\n");
        write_file(&device.join("mem_info_vram_used"), "2147483648\n");
        write_file(
            &device.join("uevent"),
            "DRIVER=amdgpu\nPCI_ID=1002:744C\nPCI_SLOT_NAME=0000:03:00.0\n",
        );
        write_file(
            &device.join("hwmon").join("hwmon0").join("temp1_input"),
            "56000\n",
        );
        write_file(
            &device.join("hwmon").join("hwmon0").join("power1_average"),
            "45000000\n",
        );
        write_file(
            &device.join("hwmon").join("hwmon0").join("fan1_input"),
            "1200\n",
        );
    }

    fn one_sample(provider: &mut AmdSysfsProvider) -> ProviderOutput {
        <AmdSysfsProvider as GpuProvider>::sample(provider)
    }

    #[test]
    fn full_fixture_maps_all_values_and_units() {
        let temp = tempfile::tempdir().unwrap();
        let device = card_device_dir(temp.path(), "card0", "0x1002");
        write_full_amd_metrics(&device, "37");
        write_file(&device.join("product_name"), "Radeon RX 7900 XTX\n");

        let mut provider = AmdSysfsProvider::new_with_root(temp.path().to_path_buf());
        let output = one_sample(&mut provider);
        assert_eq!(output.status.provider_id, PROVIDER_AMD);
        assert_eq!(output.status.state, GpuProviderState::Available);
        assert_eq!(output.devices.len(), 1);
        let gpu = &output.devices[0];
        assert_eq!(gpu.id, "amd:0000:03:00.0");
        assert_eq!(gpu.name, "Radeon RX 7900 XTX");
        assert_eq!(gpu.vendor, "AMD");
        assert_eq!(gpu.utilization_percent, Some(37.0));
        assert_eq!(gpu.memory_total_bytes, Some(8_589_934_592));
        assert_eq!(gpu.memory_used_bytes, Some(2_147_483_648));
        assert_eq!(gpu.temperature_celsius, Some(56.0));
        assert_eq!(gpu.power_watts, Some(45.0));
        assert_eq!(gpu.power_limit_watts, None);
        assert_eq!(gpu.fan_percent, None);
        assert_eq!(gpu.fan_rpm, Some(1200));
        assert!(!gpu.stale);
        assert!(gpu.note.is_none());
    }

    #[test]
    fn name_falls_back_to_pci_id_and_then_card_name() {
        let temp = tempfile::tempdir().unwrap();
        let device = card_device_dir(temp.path(), "card0", "0x1002");
        write_full_amd_metrics(&device, "10");

        let mut provider = AmdSysfsProvider::new_with_root(temp.path().to_path_buf());
        let output = one_sample(&mut provider);
        assert_eq!(output.devices[0].name, "AMD GPU (1002:744C)");

        let temp = tempfile::tempdir().unwrap();
        let device = card_device_dir(temp.path(), "card0", "0x1002");
        fs::remove_file(device.join("uevent")).ok();
        write_file(&device.join("gpu_busy_percent"), "10\n");
        let mut provider = AmdSysfsProvider::new_with_root(temp.path().to_path_buf());
        let output = one_sample(&mut provider);
        assert_eq!(output.devices[0].id, "amd:card0");
        assert_eq!(output.devices[0].name, "AMD GPU (card0)");
    }

    #[test]
    fn non_amd_vendor_is_ignored_and_reported_as_no_device() {
        let temp = tempfile::tempdir().unwrap();
        card_device_dir(temp.path(), "card0", "0x10de");
        card_device_dir(temp.path(), "card1", "0x8086");
        let mut provider = AmdSysfsProvider::new_with_root(temp.path().to_path_buf());
        let output = one_sample(&mut provider);
        assert_eq!(output.status.state, GpuProviderState::NoDevice);
        assert!(output.devices.is_empty());
        assert!(output.status.detail.is_some());
    }

    #[test]
    fn missing_root_is_no_device_not_error() {
        let temp = tempfile::tempdir().unwrap();
        let mut provider = AmdSysfsProvider::new_with_root(temp.path().to_path_buf());
        let output = one_sample(&mut provider);
        assert_eq!(output.status.state, GpuProviderState::NoDevice);
        assert!(output.devices.is_empty());
    }

    #[test]
    fn missing_optional_files_leave_fields_unknown_without_failing_card() {
        let temp = tempfile::tempdir().unwrap();
        let device = card_device_dir(temp.path(), "card0", "0x1002");
        write_file(&device.join("gpu_busy_percent"), "22\n");
        write_file(&device.join("mem_info_vram_total"), "1024\n");
        write_file(&device.join("mem_info_vram_used"), "256\n");

        let mut provider = AmdSysfsProvider::new_with_root(temp.path().to_path_buf());
        let output = one_sample(&mut provider);
        assert_eq!(output.status.state, GpuProviderState::Available);
        let gpu = &output.devices[0];
        assert_eq!(gpu.utilization_percent, Some(22.0));
        assert_eq!(gpu.memory_total_bytes, Some(1024));
        assert_eq!(gpu.memory_used_bytes, Some(256));
        assert_eq!(gpu.temperature_celsius, None);
        assert_eq!(gpu.power_watts, None);
        assert_eq!(gpu.fan_rpm, None);
        assert!(!gpu.stale);
    }

    #[test]
    fn vram_used_greater_than_total_discards_both_values() {
        let temp = tempfile::tempdir().unwrap();
        let device = card_device_dir(temp.path(), "card0", "0x1002");
        write_file(&device.join("gpu_busy_percent"), "22\n");
        write_file(&device.join("mem_info_vram_total"), "1024\n");
        write_file(&device.join("mem_info_vram_used"), "2048\n");
        write_file(
            &device.join("hwmon").join("hwmon0").join("temp1_input"),
            "45000\n",
        );

        let mut provider = AmdSysfsProvider::new_with_root(temp.path().to_path_buf());
        let output = one_sample(&mut provider);
        assert_eq!(output.status.state, GpuProviderState::Available);
        let gpu = &output.devices[0];
        assert_eq!(gpu.memory_total_bytes, None);
        assert_eq!(gpu.memory_used_bytes, None);
        assert_eq!(gpu.temperature_celsius, Some(45.0));
    }

    #[test]
    fn fallback_power_and_second_temperature_file_are_used() {
        let temp = tempfile::tempdir().unwrap();
        let device = card_device_dir(temp.path(), "card0", "0x1002");
        write_file(&device.join("gpu_busy_percent"), "5\n");
        let hwmon = device.join("hwmon").join("hwmon1");
        write_file(&hwmon.join("temp2_input"), "61000\n");
        write_file(&hwmon.join("power1_input"), "12000000\n");

        let mut provider = AmdSysfsProvider::new_with_root(temp.path().to_path_buf());
        let output = one_sample(&mut provider);
        let gpu = &output.devices[0];
        assert_eq!(gpu.temperature_celsius, Some(61.0));
        assert_eq!(gpu.power_watts, Some(12.0));
    }

    #[test]
    fn stale_values_are_kept_when_all_readings_disappear_then_fresh_values_recover() {
        let temp = tempfile::tempdir().unwrap();
        let device = card_device_dir(temp.path(), "card0", "0x1002");
        write_full_amd_metrics(&device, "40");

        let mut provider = AmdSysfsProvider::new_with_root(temp.path().to_path_buf());
        let first = one_sample(&mut provider);
        assert_eq!(first.devices[0].utilization_percent, Some(40.0));
        assert!(!first.devices[0].stale);

        // All metrics become unavailable (equivalent to revoked access / driver hiccup).
        for file in [
            "gpu_busy_percent",
            "mem_info_vram_total",
            "mem_info_vram_used",
        ] {
            fs::remove_file(device.join(file)).unwrap();
        }
        fs::remove_dir_all(device.join("hwmon")).unwrap();

        let second = one_sample(&mut provider);
        assert!(second.devices[0].stale);
        assert_eq!(second.devices[0].utilization_percent, Some(40.0));
        assert!(second.devices[0]
            .note
            .as_ref()
            .is_some_and(|note| note.contains("上次成功读数")));

        write_file(&device.join("gpu_busy_percent"), "80\n");
        let third = one_sample(&mut provider);
        assert!(!third.devices[0].stale);
        assert_eq!(third.devices[0].utilization_percent, Some(80.0));
        assert_eq!(third.devices[0].memory_total_bytes, None);
    }

    #[test]
    fn removed_card_is_dropped_and_reports_no_device() {
        let temp = tempfile::tempdir().unwrap();
        let device = card_device_dir(temp.path(), "card0", "0x1002");
        write_full_amd_metrics(&device, "40");
        let mut provider = AmdSysfsProvider::new_with_root(temp.path().to_path_buf());
        assert_eq!(one_sample(&mut provider).devices.len(), 1);

        fs::remove_dir_all(temp.path().join("class").join("drm").join("card0")).unwrap();
        let second = one_sample(&mut provider);
        assert_eq!(second.status.state, GpuProviderState::NoDevice);
        assert!(second.devices.is_empty());
    }

    #[cfg(unix)]
    #[test]
    fn denied_metric_files_report_permission_denied_without_fake_values() {
        use std::os::unix::fs::PermissionsExt;

        let temp = tempfile::tempdir().unwrap();
        let device = card_device_dir(temp.path(), "card0", "0x1002");
        write_full_amd_metrics(&device, "33");
        let metric_files = [
            device.join("gpu_busy_percent"),
            device.join("mem_info_vram_total"),
            device.join("mem_info_vram_used"),
            device.join("hwmon").join("hwmon0").join("temp1_input"),
            device.join("hwmon").join("hwmon0").join("power1_average"),
            device.join("hwmon").join("hwmon0").join("fan1_input"),
        ];
        for file in &metric_files {
            fs::set_permissions(file, fs::Permissions::from_mode(0o000)).unwrap();
        }
        // Running as root ignores file modes; in that case permission denial cannot be simulated.
        if fs::read_to_string(&metric_files[0]).is_ok() {
            return;
        }

        let mut provider = AmdSysfsProvider::new_with_root(temp.path().to_path_buf());
        let output = one_sample(&mut provider);
        assert_eq!(output.status.state, GpuProviderState::PermissionDenied);
        assert_eq!(output.devices.len(), 1);
        let gpu = &output.devices[0];
        assert_eq!(gpu.utilization_percent, None);
        assert_eq!(gpu.memory_total_bytes, None);
        assert_eq!(gpu.memory_used_bytes, None);
        assert_eq!(gpu.temperature_celsius, None);
        assert_eq!(gpu.power_watts, None);
        assert_eq!(gpu.fan_rpm, None);
        assert!(!gpu.stale);
        assert!(gpu
            .note
            .as_ref()
            .is_some_and(|note| note.contains("权限不足")));

        for file in &metric_files {
            let _ = fs::set_permissions(file, fs::Permissions::from_mode(0o644));
        }
    }
}
