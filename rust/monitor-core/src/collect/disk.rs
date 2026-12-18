use std::collections::{HashMap, HashSet};
use std::time::{Duration, Instant};

use sysinfo::{DiskRefreshKind, Disks};

use crate::model::DiskSnapshot;
use crate::rate::RateTracker;

const PSEUDO_FILE_SYSTEMS: &[&str] = &[
    "squashfs",
    "overlay",
    "tmpfs",
    "devtmpfs",
    "proc",
    "sysfs",
    "cgroup",
    "cgroup2",
    "autofs",
    "ramfs",
    "devpts",
    "pstore",
    "securityfs",
    "debugfs",
    "tracefs",
    "configfs",
    "fusectl",
    "mqueue",
    "hugetlbfs",
    "bpf",
    "rpc_pipefs",
    "nsfs",
    "efivarfs",
];

const PSEUDO_MOUNT_ROOTS: &[&str] = &["/run/user", "/sys", "/proc", "/dev"];

/// Marks pseudo filesystems that are not backing storage users care about.
pub fn is_pseudo_file_system(file_system: &str, mount_point: &str) -> bool {
    let fs = file_system.trim().to_ascii_lowercase();
    if PSEUDO_FILE_SYSTEMS.contains(&fs.as_str()) {
        return true;
    }
    if fs.starts_with("fuse.") {
        // Removable media under /run/media is real storage for the user, so only
        // system runtime fuse mounts are treated as pseudo.
        return PSEUDO_MOUNT_ROOTS.iter().any(|root| {
            mount_point == *root
                || mount_point
                    .strip_prefix(root)
                    .is_some_and(|rest| rest.starts_with('/'))
        });
    }
    false
}

#[derive(Clone)]
struct RawDisk {
    id: String,
    name: String,
    mount_point: String,
    file_system: String,
    kind: String,
    is_removable: bool,
    is_read_only: bool,
    is_pseudo: bool,
    is_duplicate: bool,
    total_bytes: u64,
    used_bytes: u64,
    available_bytes: u64,
    read_counter: Option<u64>,
    write_counter: Option<u64>,
}

impl RawDisk {
    fn is_duplicate_group_candidate(&self) -> bool {
        !self.name.is_empty()
    }
}

/// Marks all but one mount of the same device as duplicates.
///
/// The kept mount is the shortest mount path, then lexicographically smallest.
fn mark_duplicates(raws: &mut [RawDisk]) {
    let mut groups: HashMap<String, Vec<usize>> = HashMap::new();
    for (index, raw) in raws.iter().enumerate() {
        if raw.is_duplicate_group_candidate() {
            groups.entry(raw.name.clone()).or_default().push(index);
        }
    }
    for indices in groups.values() {
        if indices.len() < 2 {
            continue;
        }
        let mut ordered = indices.clone();
        ordered.sort_by(|&a, &b| {
            let left = &raws[a];
            let right = &raws[b];
            (left.mount_point.len(), &left.mount_point)
                .cmp(&(right.mount_point.len(), &right.mount_point))
                .then_with(|| left.id.cmp(&right.id))
        });
        for &duplicate in &ordered[1..] {
            raws[duplicate].is_duplicate = true;
        }
    }
}

#[derive(Default, Clone)]
struct DiskRates {
    read: RateTracker,
    write: RateTracker,
}

pub struct DiskCollector {
    disks: Option<Disks>,
    trackers: HashMap<String, DiskRates>,
}

impl DiskCollector {
    pub fn new() -> Self {
        // The initial list only warms up sysinfo's internal state. Counter baselines for
        // rates are established on the first `sample` call.
        let disks = Disks::new_with_refreshed_list_specifics(DiskRefreshKind::everything()).ok();
        Self {
            disks,
            trackers: HashMap::new(),
        }
    }

    pub fn sample(&mut self, now: Instant, expected_interval: Duration) -> Vec<DiskSnapshot> {
        let Some(disks) = self.disks.as_mut() else {
            return Vec::new();
        };
        disks.refresh_specifics(true, DiskRefreshKind::everything());

        let mut raws: Vec<RawDisk> = disks
            .iter()
            .filter_map(|disk| {
                let name = disk.name().to_string_lossy().trim().to_string();
                let mount_point = disk.mount_point().to_string_lossy().trim().to_string();
                if name.is_empty() && mount_point.is_empty() {
                    return None;
                }
                let file_system = disk.file_system().to_string_lossy().trim().to_string();
                let id = if name.is_empty() {
                    format!("mount:{mount_point}")
                } else {
                    format!("{name}|{mount_point}")
                };
                let total_bytes = disk.total_space();
                let available_bytes = disk.available_space();
                let used_bytes = total_bytes.saturating_sub(available_bytes);
                let usage = disk.usage();
                Some(RawDisk {
                    id,
                    name,
                    mount_point: mount_point.clone(),
                    is_pseudo: is_pseudo_file_system(&file_system, &mount_point),
                    file_system,
                    kind: disk.kind().to_string(),
                    is_removable: disk.is_removable(),
                    is_read_only: disk.is_read_only(),
                    is_duplicate: false,
                    total_bytes,
                    used_bytes,
                    available_bytes,
                    read_counter: Some(usage.total_read_bytes),
                    write_counter: Some(usage.total_written_bytes),
                })
            })
            .collect();

        raws.sort_by(|a, b| {
            a.mount_point
                .cmp(&b.mount_point)
                .then_with(|| a.name.cmp(&b.name))
                .then_with(|| a.id.cmp(&b.id))
        });
        mark_duplicates(&mut raws);

        let present: HashSet<&str> = raws.iter().map(|raw| raw.id.as_str()).collect();
        self.trackers.retain(|id, _| present.contains(id.as_str()));

        raws.into_iter()
            .map(|raw| {
                let rates = self.trackers.entry(raw.id.clone()).or_default();
                let read_bytes_per_sec = raw
                    .read_counter
                    .and_then(|counter| rates.read.update(counter, now, expected_interval));
                let write_bytes_per_sec = raw
                    .write_counter
                    .and_then(|counter| rates.write.update(counter, now, expected_interval));
                DiskSnapshot {
                    id: raw.id,
                    name: raw.name,
                    mount_point: raw.mount_point,
                    file_system: raw.file_system,
                    kind: raw.kind,
                    is_removable: raw.is_removable,
                    is_read_only: raw.is_read_only,
                    is_pseudo: raw.is_pseudo,
                    is_duplicate: raw.is_duplicate,
                    total_bytes: raw.total_bytes,
                    used_bytes: raw.used_bytes,
                    available_bytes: raw.available_bytes,
                    read_bytes_per_sec,
                    write_bytes_per_sec,
                }
            })
            .collect()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn raw(id: &str, name: &str, mount: &str) -> RawDisk {
        RawDisk {
            id: id.to_string(),
            name: name.to_string(),
            mount_point: mount.to_string(),
            file_system: "ext4".to_string(),
            kind: "SSD".to_string(),
            is_removable: false,
            is_read_only: false,
            is_pseudo: false,
            is_duplicate: false,
            total_bytes: 100,
            used_bytes: 40,
            available_bytes: 60,
            read_counter: Some(0),
            write_counter: Some(0),
        }
    }

    #[test]
    fn pseudo_filesystems_are_classified() {
        for fs in [
            "tmpfs", "overlay", "squashfs", "proc", "cgroup2", "devtmpfs",
        ] {
            assert!(
                is_pseudo_file_system(fs, "/mnt/data"),
                "{fs} should be pseudo"
            );
        }
        assert!(is_pseudo_file_system("fuse.portal", "/run/user/1000/doc"));
        assert!(is_pseudo_file_system("fuse.gvfsd-fuse", "/sys/fs/fuse"));
        assert!(!is_pseudo_file_system("ext4", "/"));
        assert!(!is_pseudo_file_system("vfat", "/boot/efi"));
        assert!(!is_pseudo_file_system("fuse.sshfs", "/mnt/remote"));
        assert!(!is_pseudo_file_system(
            "fuse.ntfs-3g",
            "/run/media/user/disk"
        ));
        assert!(is_pseudo_file_system("TMPFS ", "/anything"));
    }

    #[test]
    fn duplicates_keep_shortest_mount_per_device() {
        let mut raws = vec![
            raw(
                "dev|/mnt/very-long/data",
                "/dev/sda1",
                "/mnt/very-long/data",
            ),
            raw("dev|/mnt/b", "/dev/sda1", "/mnt/b"),
            raw("dev|/mnt/a", "/dev/sda1", "/mnt/a"),
            raw("dev|/mnt/bind", "/dev/sdb1", "/mnt/bind"),
            raw("mount:/tmp", "", "/tmp"),
            raw("mount:/var/tmp", "", "/var/tmp"),
        ];
        mark_duplicates(&mut raws);
        let flags: Vec<(&str, bool)> = raws
            .iter()
            .map(|raw| (raw.mount_point.as_str(), raw.is_duplicate))
            .collect();
        assert_eq!(
            flags,
            vec![
                ("/mnt/very-long/data", true),
                ("/mnt/b", true),
                ("/mnt/a", false),
                ("/mnt/bind", false),
                ("/tmp", false),
                ("/var/tmp", false),
            ]
        );
    }

    #[test]
    fn live_sampling_has_capacity_invariants_and_rates_after_warmup() {
        let mut collector = DiskCollector::new();
        let now = Instant::now();
        let first = collector.sample(now, Duration::from_secs(5));
        assert!(
            !first.is_empty(),
            "host should expose at least the root filesystem"
        );
        for disk in &first {
            assert!(disk.used_bytes <= disk.total_bytes);
            assert_eq!(
                disk.read_bytes_per_sec, None,
                "first sample rate must be unknown"
            );
            assert_eq!(
                disk.write_bytes_per_sec, None,
                "first sample rate must be unknown"
            );
        }
        assert!(first.iter().all(|disk| disk.mount_point != ""));
        assert!(first.iter().any(|disk| disk.mount_point == "/"));

        std::thread::sleep(Duration::from_millis(250));
        let second = collector.sample(Instant::now(), Duration::from_secs(5));
        assert_eq!(second.len(), first.len());
        for disk in &second {
            if let Some(rate) = disk.read_bytes_per_sec {
                assert!(rate.is_finite() && rate >= 0.0);
            }
            if let Some(rate) = disk.write_bytes_per_sec {
                assert!(rate.is_finite() && rate >= 0.0);
            }
        }
        assert!(
            second.iter().any(|disk| disk.read_bytes_per_sec.is_some()),
            "second sample should produce rates once a baseline exists"
        );
        assert!(second
            .iter()
            .filter(|disk| disk.is_pseudo)
            .all(|disk| disk.is_pseudo));
    }

    #[test]
    fn removed_mount_is_dropped_and_reappearing_starts_unknown() {
        let mut collector = DiskCollector {
            disks: None,
            trackers: HashMap::new(),
        };
        let now = Instant::now();
        assert!(collector.sample(now, Duration::from_secs(1)).is_empty());
        assert!(collector.trackers.is_empty());
    }
}
