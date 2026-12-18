use sysinfo::System;

use crate::model::SystemInfo;

/// Builds the static system information once the CPU and memory lists exist.
pub fn collect_system_info(sys: &System) -> SystemInfo {
    let logical_cores = (sys.cpus().len() as u32).max(1);
    let physical_cores = System::physical_core_count()
        .ok()
        .filter(|count| *count > 0)
        .map(|count| count as u32);
    let total_memory_bytes = sys.total_memory();

    SystemInfo {
        hostname: System::host_name().unwrap_or_default(),
        os_name: System::name().unwrap_or_else(|_| std::env::consts::OS.to_string()),
        os_version: System::long_os_version().unwrap_or_default(),
        kernel_version: System::kernel_version().unwrap_or_default(),
        physical_cores,
        logical_cores,
        total_memory_bytes,
    }
}
