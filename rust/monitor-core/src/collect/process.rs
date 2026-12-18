use sysinfo::System;

use crate::model::ProcessSnapshot;

/// Converts sysinfo's per-core process CPU into a share of the whole machine, 0-100.
pub fn normalize_process_cpu(raw_percent: Option<f64>, logical_cores: u32) -> Option<f64> {
    let raw = raw_percent?;
    if !raw.is_finite() {
        return None;
    }
    let cores = logical_cores.max(1) as f64;
    Some((raw / cores).clamp(0.0, 100.0))
}

pub fn collect_processes(
    sys: &System,
    logical_cores: u32,
    first_sample: bool,
) -> Vec<ProcessSnapshot> {
    let mut processes: Vec<ProcessSnapshot> = sys
        .processes()
        .values()
        .map(|process| {
            let raw_cpu = process.cpu_usage() as f64;
            let cpu_percent = if first_sample {
                None
            } else {
                normalize_process_cpu(Some(raw_cpu), logical_cores)
            };
            let memory = process.memory();
            ProcessSnapshot {
                pid: process.pid().as_u32(),
                name: process.name().to_string_lossy().into_owned(),
                cpu_percent,
                memory_bytes: Some(memory),
            }
        })
        .collect();
    sort_processes(&mut processes);
    processes
}

/// CPU descending (unknown last), memory descending (unknown last), PID ascending.
pub fn sort_processes(processes: &mut [ProcessSnapshot]) {
    processes.sort_by(|a, b| {
        let cpu = match (a.cpu_percent, b.cpu_percent) {
            (Some(x), Some(y)) => y.total_cmp(&x),
            (Some(_), None) => std::cmp::Ordering::Less,
            (None, Some(_)) => std::cmp::Ordering::Greater,
            (None, None) => std::cmp::Ordering::Equal,
        };
        if cpu != std::cmp::Ordering::Equal {
            return cpu;
        }
        let memory = match (a.memory_bytes, b.memory_bytes) {
            (Some(x), Some(y)) => y.cmp(&x),
            (Some(_), None) => std::cmp::Ordering::Less,
            (None, Some(_)) => std::cmp::Ordering::Greater,
            (None, None) => std::cmp::Ordering::Equal,
        };
        memory.then_with(|| a.pid.cmp(&b.pid))
    });
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::time::Duration;

    fn sample(pid: u32, cpu: Option<f64>, memory: Option<u64>) -> ProcessSnapshot {
        ProcessSnapshot {
            pid,
            name: format!("p{pid}"),
            cpu_percent: cpu,
            memory_bytes: memory,
        }
    }

    #[test]
    fn normalizes_per_core_usage_to_whole_machine() {
        assert_eq!(normalize_process_cpu(Some(150.0), 8), Some(18.75));
        assert_eq!(normalize_process_cpu(Some(800.0), 8), Some(100.0));
        assert_eq!(normalize_process_cpu(Some(-10.0), 8), Some(0.0));
        assert_eq!(normalize_process_cpu(Some(10.0), 0), Some(10.0));
        assert_eq!(normalize_process_cpu(Some(f64::NAN), 8), None);
        assert_eq!(normalize_process_cpu(None, 8), None);
    }

    #[test]
    fn sorts_cpu_desc_with_unknown_last_then_memory_and_pid() {
        let mut list = vec![
            sample(30, None, Some(100)),
            sample(1, Some(10.0), Some(100)),
            sample(2, Some(50.0), Some(100)),
            sample(3, Some(50.0), Some(300)),
            sample(4, None, None),
            sample(5, Some(50.0), Some(300)),
        ];
        sort_processes(&mut list);
        assert_eq!(
            list.iter().map(|p| p.pid).collect::<Vec<_>>(),
            vec![3, 5, 2, 1, 30, 4]
        );
    }

    #[test]
    fn live_first_sample_has_no_process_cpu_and_second_is_available() {
        let mut sys = System::new_all().unwrap();
        sys.refresh_processes_specifics(
            sysinfo::ProcessesToUpdate::All,
            true,
            sysinfo::ProcessRefreshKind::nothing()
                .with_cpu()
                .with_memory()
                .without_tasks(),
        );
        std::thread::sleep(Duration::from_millis(250));
        sys.refresh_processes_specifics(
            sysinfo::ProcessesToUpdate::All,
            true,
            sysinfo::ProcessRefreshKind::nothing()
                .with_cpu()
                .with_memory()
                .without_tasks(),
        );

        let first = collect_processes(&sys, 8, true);
        assert!(!first.is_empty(), "host should expose processes");
        assert!(first.iter().all(|p| p.cpu_percent.is_none()));

        let second = collect_processes(&sys, 8, false);
        assert!(second.iter().any(|p| p.cpu_percent.is_some()));
        for process in &second {
            if let Some(cpu) = process.cpu_percent {
                assert!((0.0..=100.0).contains(&cpu));
            }
        }
    }
}
