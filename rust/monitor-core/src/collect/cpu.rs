use sysinfo::System;

use super::finite_percent;
use crate::model::CpuSnapshot;

pub fn collect_cpu(sys: &System) -> CpuSnapshot {
    let cpus = sys.cpus();
    let per_core_usage_percent: Vec<f64> = cpus
        .iter()
        .filter_map(|cpu| finite_percent(cpu.usage() as f64))
        .collect();

    let usage_percent = if cpus.is_empty() {
        None
    } else {
        finite_percent(sys.global_cpu_usage() as f64)
    };

    let frequencies: Vec<u64> = cpus
        .iter()
        .map(|cpu| cpu.frequency())
        .filter(|mhz| *mhz > 0)
        .collect();
    let frequency_mhz = if frequencies.is_empty() {
        None
    } else {
        let sum: u128 = frequencies.iter().map(|value| *value as u128).sum();
        let avg = (sum + frequencies.len() as u128 / 2) / frequencies.len() as u128;
        u64::try_from(avg).ok().filter(|value| *value > 0)
    };

    let (load_avg_1, load_avg_5, load_avg_15) = match System::load_average() {
        Ok(load) if load_one_is_valid(&load) => {
            (Some(load.one), Some(load.five), Some(load.fifteen))
        }
        _ => (None, None, None),
    };

    CpuSnapshot {
        usage_percent,
        per_core_usage_percent,
        frequency_mhz,
        load_avg_1,
        load_avg_5,
        load_avg_15,
    }
}

fn load_one_is_valid(load: &sysinfo::LoadAvg) -> bool {
    for value in [load.one, load.five, load.fifteen] {
        if !value.is_finite() || value < 0.0 {
            return false;
        }
    }
    true
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::time::Duration;

    #[test]
    fn cpu_snapshot_stays_in_range_after_warmup() {
        let mut sys = System::new_all().unwrap();
        sys.refresh_cpu_specifics(
            sysinfo::CpuRefreshKind::nothing()
                .with_usage()
                .with_frequency(),
        );
        std::thread::sleep(Duration::from_millis(250));
        sys.refresh_cpu_specifics(
            sysinfo::CpuRefreshKind::nothing()
                .with_usage()
                .with_frequency(),
        );
        let cpu = collect_cpu(&sys);
        let cores = sys.cpus().len();
        assert!(cores > 0);
        assert_eq!(
            cpu.per_core_usage_percent.len(),
            cores,
            "warmup should keep all cores readable"
        );
        for value in cpu
            .per_core_usage_percent
            .iter()
            .chain(cpu.usage_percent.iter())
        {
            assert!((0.0..=100.0).contains(value), "usage out of range: {value}");
            assert!(value.is_finite());
        }
        if let Some(freq) = cpu.frequency_mhz {
            assert!(freq > 0);
        }
        for value in [cpu.load_avg_1, cpu.load_avg_5, cpu.load_avg_15]
            .into_iter()
            .flatten()
        {
            assert!(value.is_finite() && value >= 0.0);
        }
    }

    #[test]
    fn load_average_presence_is_all_or_nothing() {
        let mut sys = System::new_all().unwrap();
        std::thread::sleep(Duration::from_millis(250));
        sys.refresh_cpu_usage();
        let cpu = collect_cpu(&sys);
        let present = [cpu.load_avg_1, cpu.load_avg_5, cpu.load_avg_15]
            .iter()
            .filter(|value| value.is_some())
            .count();
        assert!(
            present == 0 || present == 3,
            "load average fields must degrade together"
        );
    }
}
