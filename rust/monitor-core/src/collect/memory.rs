use sysinfo::System;

use crate::model::MemorySnapshot;

pub fn collect_memory(sys: &System) -> MemorySnapshot {
    let raw_total = sys.total_memory();
    let total = (raw_total > 0).then_some(raw_total);

    let available = total.map(|total| sys.available_memory().min(total));
    let used = match (total, available) {
        (Some(total), Some(available)) => Some(total.saturating_sub(available)),
        _ => None,
    };

    let raw_swap_total = sys.total_swap();
    let swap_total = Some(raw_swap_total);
    let swap_used = Some(sys.used_swap().min(raw_swap_total));

    MemorySnapshot {
        total_bytes: total,
        used_bytes: used,
        available_bytes: available,
        swap_total_bytes: swap_total,
        swap_used_bytes: swap_used,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn memory_invariants_hold_on_host() {
        let mut sys = System::new_all().unwrap();
        sys.refresh_memory();
        let memory = collect_memory(&sys);
        let total = memory
            .total_bytes
            .expect("host total memory should be readable");
        let available = memory
            .available_bytes
            .expect("available memory should be readable");
        let used = memory.used_bytes.expect("used memory should be readable");
        assert!(total > 0);
        assert!(available <= total);
        assert_eq!(used, total - available);
        assert!(memory.swap_used_bytes.unwrap() <= memory.swap_total_bytes.unwrap());
    }
}
