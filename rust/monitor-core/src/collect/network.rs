use std::collections::{HashMap, HashSet};
use std::net::IpAddr;
use std::time::{Duration, Instant};

use sysinfo::{InterfaceOperationalState, Networks};

use crate::model::NetworkSnapshot;
use crate::rate::RateTracker;

#[derive(Default, Clone)]
struct InterfaceRates {
    received: RateTracker,
    transmitted: RateTracker,
}

/// Maps sysinfo's operational state without pretending that unknown means down.
pub fn map_operational_state(state: InterfaceOperationalState) -> Option<bool> {
    match state {
        InterfaceOperationalState::Up => Some(true),
        InterfaceOperationalState::Down
        | InterfaceOperationalState::Testing
        | InterfaceOperationalState::Dormant
        | InterfaceOperationalState::NotPresent
        | InterfaceOperationalState::LowerLayerDown => Some(false),
        // Unknown and any future/unrecognized state are reported as unknown rather than down.
        _ => None,
    }
}

pub fn detect_loopback(name: &str, addresses: &[IpAddr]) -> bool {
    let lower = name.to_ascii_lowercase();
    if lower == "lo" || lower.starts_with("lo0") || lower.contains("loopback") {
        return true;
    }
    !addresses.is_empty() && addresses.iter().all(|address| address.is_loopback())
}

#[derive(Clone)]
struct RawInterface {
    name: String,
    is_up: Option<bool>,
    is_loopback: bool,
    mac_address: String,
    ipv4_addresses: Vec<String>,
    ipv6_addresses: Vec<String>,
    total_received_bytes: u64,
    total_transmitted_bytes: u64,
}

pub struct NetworkCollector {
    networks: Option<Networks>,
    trackers: HashMap<String, InterfaceRates>,
}

impl NetworkCollector {
    pub fn new() -> Self {
        let networks = Networks::new_with_refreshed_list().ok();
        Self {
            networks,
            trackers: HashMap::new(),
        }
    }

    pub fn sample(&mut self, now: Instant, expected_interval: Duration) -> Vec<NetworkSnapshot> {
        let Some(networks) = self.networks.as_mut() else {
            return Vec::new();
        };
        networks.refresh(true);

        let mut raws: Vec<RawInterface> = Vec::new();
        for (raw_name, data) in networks.iter() {
            let name = raw_name.to_string_lossy().trim().to_string();
            if name.is_empty() {
                continue;
            }

            let mut ipv4 = Vec::new();
            let mut ipv6 = Vec::new();
            let mut addresses = Vec::new();
            for ip_network in data.ip_networks() {
                addresses.push(ip_network.addr);
                match ip_network.addr {
                    IpAddr::V4(address) => ipv4.push(address.to_string()),
                    IpAddr::V6(address) => ipv6.push(address.to_string()),
                }
            }
            ipv4.sort();
            ipv4.dedup();
            ipv6.sort();
            ipv6.dedup();

            let mac = data.mac_address();
            raws.push(RawInterface {
                is_up: map_operational_state(data.operational_state()),
                is_loopback: detect_loopback(&name, &addresses),
                mac_address: if mac.is_unspecified() {
                    String::new()
                } else {
                    mac.to_string()
                },
                ipv4_addresses: ipv4,
                ipv6_addresses: ipv6,
                total_received_bytes: data.total_received(),
                total_transmitted_bytes: data.total_transmitted(),
                name,
            });
        }
        raws.sort_by(|a, b| a.name.cmp(&b.name));

        let present: HashSet<&str> = raws.iter().map(|raw| raw.name.as_str()).collect();
        self.trackers
            .retain(|name, _| present.contains(name.as_str()));

        raws.into_iter()
            .map(|raw| {
                let rates = self.trackers.entry(raw.name.clone()).or_default();
                let received_bytes_per_sec =
                    rates
                        .received
                        .update(raw.total_received_bytes, now, expected_interval);
                let transmitted_bytes_per_sec =
                    rates
                        .transmitted
                        .update(raw.total_transmitted_bytes, now, expected_interval);
                NetworkSnapshot {
                    name: raw.name,
                    is_up: raw.is_up,
                    is_loopback: raw.is_loopback,
                    mac_address: raw.mac_address,
                    ipv4_addresses: raw.ipv4_addresses,
                    ipv6_addresses: raw.ipv6_addresses,
                    received_bytes_per_sec,
                    transmitted_bytes_per_sec,
                    total_received_bytes: raw.total_received_bytes,
                    total_transmitted_bytes: raw.total_transmitted_bytes,
                }
            })
            .collect()
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::net::{Ipv4Addr, Ipv6Addr};

    #[test]
    fn operational_state_mapping_keeps_unknown_distinct_from_down() {
        assert_eq!(
            map_operational_state(InterfaceOperationalState::Up),
            Some(true)
        );
        assert_eq!(
            map_operational_state(InterfaceOperationalState::Down),
            Some(false)
        );
        assert_eq!(
            map_operational_state(InterfaceOperationalState::Dormant),
            Some(false)
        );
        assert_eq!(
            map_operational_state(InterfaceOperationalState::Unknown),
            None
        );
    }

    #[test]
    fn loopback_detection_uses_name_or_all_loopback_addresses() {
        let loopback: Vec<IpAddr> = vec![
            IpAddr::V4(Ipv4Addr::new(127, 0, 0, 1)),
            IpAddr::V6(Ipv6Addr::LOCALHOST),
        ];
        assert!(detect_loopback("lo", &loopback));
        assert!(detect_loopback("lo0", &[]));
        assert!(detect_loopback("Loopback Pseudo-Interface 1", &[]));
        assert!(detect_loopback("custom0", &loopback));
        assert!(!detect_loopback(
            "eth0",
            &[
                IpAddr::V4(Ipv4Addr::new(192, 168, 1, 10)),
                IpAddr::V4(Ipv4Addr::new(127, 0, 0, 1)),
            ]
        ));
        assert!(!detect_loopback("eth0", &[]));
    }

    #[test]
    fn live_sampling_is_sorted_and_rates_are_unknown_first_then_valid() {
        let mut collector = NetworkCollector::new();
        let now = Instant::now();
        let first = collector.sample(now, Duration::from_secs(5));
        assert!(!first.is_empty(), "host should expose network interfaces");
        let names: Vec<&str> = first.iter().map(|item| item.name.as_str()).collect();
        let mut sorted = names.clone();
        sorted.sort();
        assert_eq!(names, sorted, "interfaces must be sorted by name");
        for interface in &first {
            assert_eq!(interface.received_bytes_per_sec, None);
            assert_eq!(interface.transmitted_bytes_per_sec, None);
            assert!(interface
                .ipv4_addresses
                .windows(2)
                .all(|pair| pair[0] <= pair[1]));
        }
        let loopback = first.iter().find(|item| item.name == "lo");
        if let Some(lo) = loopback {
            assert!(lo.is_loopback);
            assert!(
                lo.is_up != Some(false),
                "loopback should not be reported as down"
            );
        }

        std::thread::sleep(Duration::from_millis(250));
        let second = collector.sample(Instant::now(), Duration::from_secs(5));
        assert!(second
            .iter()
            .any(|item| item.received_bytes_per_sec.is_some()));
        for interface in &second {
            for rate in [
                interface.received_bytes_per_sec,
                interface.transmitted_bytes_per_sec,
            ]
            .into_iter()
            .flatten()
            {
                assert!(rate.is_finite() && rate >= 0.0);
            }
        }
    }
}
