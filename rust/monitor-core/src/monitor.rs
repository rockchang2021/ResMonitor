use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

use sysinfo::{CpuRefreshKind, ProcessRefreshKind, ProcessesToUpdate, System};

use crate::collect::cpu::collect_cpu;
use crate::collect::disk::DiskCollector;
use crate::collect::memory::collect_memory;
use crate::collect::network::NetworkCollector;
use crate::collect::process::collect_processes;
use crate::collect::system::collect_system_info;
use crate::gpu::GpuRegistry;
use crate::model::{Snapshot, SystemInfo};

pub const MIN_SAMPLE_INTERVAL_MS: u64 = 100;
pub const MAX_SAMPLE_INTERVAL_MS: u64 = 60_000;

/// Validates the caller supplied sampling interval used for rate-gap detection.
pub fn validate_sample_interval(sample_interval_ms: u64) -> Result<(), String> {
    if (MIN_SAMPLE_INTERVAL_MS..=MAX_SAMPLE_INTERVAL_MS).contains(&sample_interval_ms) {
        Ok(())
    } else {
        Err(format!(
            "采样间隔 {sample_interval_ms} ms 超出允许范围 {MIN_SAMPLE_INTERVAL_MS}..={MAX_SAMPLE_INTERVAL_MS} ms"
        ))
    }
}

/// Owns the platform collectors and all rate baselines.
///
/// The first call to `sample` yields unknown rates (and unknown process CPU) and
/// establishes baselines; later calls compute rates against those baselines.
pub struct Monitor {
    sys: System,
    disks: DiskCollector,
    networks: NetworkCollector,
    gpus: GpuRegistry,
    info: SystemInfo,
    boot: Instant,
    samples_taken: u64,
    last_monotonic_ms: u64,
}

impl Monitor {
    pub fn new() -> Result<Self, String> {
        let boot = Instant::now();
        let mut sys = System::new_all().map_err(|error| format!("初始化系统信息失败：{error}"))?;

        // CPU usage needs two refreshes separated by at least the minimum interval.
        let cpu_refreshes = CpuRefreshKind::nothing().with_usage().with_frequency();
        sys.refresh_cpu_specifics(cpu_refreshes);
        std::thread::sleep(sysinfo::MINIMUM_CPU_UPDATE_INTERVAL);
        sys.refresh_cpu_specifics(cpu_refreshes);

        let info = collect_system_info(&sys);
        Ok(Self {
            sys,
            disks: DiskCollector::new(),
            networks: NetworkCollector::new(),
            gpus: GpuRegistry::new(),
            info,
            boot,
            samples_taken: 0,
            last_monotonic_ms: 0,
        })
    }

    pub fn system_info(&self) -> SystemInfo {
        self.info.clone()
    }

    /// Refreshes every collector and returns a complete snapshot.
    ///
    /// Errors are reserved for an invalid interval; collector failures degrade
    /// into unknown fields and status values instead of failing the snapshot.
    pub fn sample(&mut self, sample_interval_ms: u64) -> Result<Snapshot, String> {
        validate_sample_interval(sample_interval_ms)?;
        let expected_interval = Duration::from_millis(sample_interval_ms);
        let now = Instant::now();
        let first_sample = self.samples_taken == 0;

        self.sys
            .refresh_cpu_specifics(CpuRefreshKind::nothing().with_usage().with_frequency());
        self.sys.refresh_memory();
        self.sys.refresh_processes_specifics(
            ProcessesToUpdate::All,
            true,
            ProcessRefreshKind::nothing()
                .with_cpu()
                .with_memory()
                .without_tasks(),
        );

        let cpu = collect_cpu(&self.sys);
        let memory = collect_memory(&self.sys);
        let processes = collect_processes(&self.sys, self.info.logical_cores, first_sample);
        let disks = self.disks.sample(now, expected_interval);
        let networks = self.networks.sample(now, expected_interval);
        let gpus = self.gpus.sample();

        self.samples_taken = self.samples_taken.saturating_add(1);

        let elapsed_ms = self.boot.elapsed().as_millis().min(u64::MAX as u128) as u64;
        self.last_monotonic_ms = if elapsed_ms <= self.last_monotonic_ms {
            self.last_monotonic_ms.saturating_add(1)
        } else {
            elapsed_ms
        };

        let sampled_at_unix_ms = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .map(|duration| duration.as_millis().min(u64::MAX as u128) as u64)
            .unwrap_or(0);
        let uptime_seconds = System::uptime().unwrap_or(0);

        Ok(Snapshot {
            sampled_at_unix_ms,
            monotonic_ms: self.last_monotonic_ms,
            uptime_seconds,
            cpu,
            memory,
            disks,
            networks,
            gpus,
            processes,
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::model::GpuProviderState;

    fn assert_finite_percent(value: Option<f64>) {
        if let Some(value) = value {
            assert!(value.is_finite(), "percent must be finite");
            assert!(
                (0.0..=100.0).contains(&value),
                "percent out of range: {value}"
            );
        }
    }

    #[test]
    fn sample_interval_validation_boundaries() {
        assert!(validate_sample_interval(99).is_err());
        assert!(validate_sample_interval(0).is_err());
        assert!(validate_sample_interval(60_001).is_err());
        assert!(validate_sample_interval(100).is_ok());
        assert!(validate_sample_interval(1000).is_ok());
        assert!(validate_sample_interval(60_000).is_ok());
    }

    #[test]
    fn monitor_samples_have_invariants_and_unknown_first_rates() {
        let mut monitor = Monitor::new().expect("monitor init should succeed on host");
        let info = monitor.system_info();
        assert!(info.logical_cores >= 1);
        assert!(info.total_memory_bytes > 0);
        assert_eq!(info, monitor.system_info(), "static info must be stable");

        assert!(
            monitor.sample(99).is_err(),
            "invalid interval must not refresh state"
        );

        let first = monitor.sample(1000).expect("first sample");
        assert!(first.sampled_at_unix_ms > 0);
        assert!(first.monotonic_ms > 0);

        // CPU and memory are warm and readable immediately.
        assert_finite_percent(first.cpu.usage_percent);
        assert!(first.cpu.usage_percent.is_some());
        assert_eq!(
            first.cpu.per_core_usage_percent.len() as u32,
            info.logical_cores
        );
        for value in &first.cpu.per_core_usage_percent {
            assert!((0.0..=100.0).contains(value) && value.is_finite());
        }
        let mem_total = first.memory.total_bytes.expect("memory total");
        let mem_available = first.memory.available_bytes.expect("memory available");
        let mem_used = first.memory.used_bytes.expect("memory used");
        assert_eq!(mem_used, mem_total - mem_available);

        // Rates and process CPU are unknown until a baseline exists.
        assert!(first
            .disks
            .iter()
            .all(|disk| disk.read_bytes_per_sec.is_none() && disk.write_bytes_per_sec.is_none()));
        assert!(first.networks.iter().all(|network| {
            network.received_bytes_per_sec.is_none() && network.transmitted_bytes_per_sec.is_none()
        }));
        assert!(!first.processes.is_empty());
        assert!(first
            .processes
            .iter()
            .all(|process| process.cpu_percent.is_none()));

        // GPU section always carries both providers with reasons when unavailable.
        assert_eq!(first.gpus.providers.len(), 2);
        for provider in &first.gpus.providers {
            if provider.state != GpuProviderState::Available {
                assert!(provider
                    .detail
                    .as_ref()
                    .is_some_and(|detail| !detail.is_empty()));
            }
        }

        // JSON representation must be complete and finite (null, not NaN).
        let json = serde_json::to_string(&first).expect("snapshot should serialize");
        assert!(!json.contains("NaN") && !json.contains("null,null"));
        let roundtrip: Snapshot = serde_json::from_str(&json).expect("roundtrip");
        assert_eq!(roundtrip.monotonic_ms, first.monotonic_ms);
        assert_eq!(
            roundtrip.cpu.per_core_usage_percent.len(),
            first.cpu.per_core_usage_percent.len()
        );
        assert_eq!(roundtrip.cpu.frequency_mhz, first.cpu.frequency_mhz);
        assert_eq!(roundtrip.gpus, first.gpus);
        assert_eq!(roundtrip.processes.len(), first.processes.len());
        match (roundtrip.cpu.usage_percent, first.cpu.usage_percent) {
            (Some(roundtrip_usage), Some(original_usage)) => {
                assert!((roundtrip_usage - original_usage).abs() < 1e-9);
            }
            (None, None) => {}
            other => panic!("cpu usage roundtrip mismatch: {other:?}"),
        }
        for (roundtrip_core, original_core) in roundtrip
            .cpu
            .per_core_usage_percent
            .iter()
            .zip(&first.cpu.per_core_usage_percent)
        {
            assert!((roundtrip_core - original_core).abs() < 1e-9);
        }

        std::thread::sleep(Duration::from_millis(260));
        let second = monitor.sample(1000).expect("second sample");
        assert!(second.monotonic_ms > first.monotonic_ms);
        assert!(second
            .networks
            .iter()
            .any(|network| network.received_bytes_per_sec.is_some()));
        assert!(second
            .disks
            .iter()
            .any(|disk| disk.read_bytes_per_sec.is_some()));
        assert!(second
            .processes
            .iter()
            .any(|process| process.cpu_percent.is_some()));
        for process in &second.processes {
            assert_finite_percent(process.cpu_percent);
        }
        for network in &second.networks {
            for rate in [
                network.received_bytes_per_sec,
                network.transmitted_bytes_per_sec,
            ]
            .into_iter()
            .flatten()
            {
                assert!(rate.is_finite() && rate >= 0.0);
            }
        }
        for disk in &second.disks {
            assert!(disk.used_bytes <= disk.total_bytes);
            for rate in [disk.read_bytes_per_sec, disk.write_bytes_per_sec]
                .into_iter()
                .flatten()
            {
                assert!(rate.is_finite() && rate >= 0.0);
            }
        }
    }
}
