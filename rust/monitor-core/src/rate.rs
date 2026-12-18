//! Rate calculation from cumulative counters.

use std::time::{Duration, Instant};

/// Converts cumulative byte counters into bytes-per-second rates.
///
/// Rules (see `contracts/metrics.md` section 2):
/// - first update is always unknown;
/// - dt <= 0 is ignored without moving the baseline;
/// - dt greater than 5x the expected interval resets the baseline;
/// - a counter decrease (reset or wrap) resets the baseline;
/// - otherwise the rate is `delta / dt`, including a legitimate `0.0`.
#[derive(Debug, Clone, Default)]
pub struct RateTracker {
    last: Option<(u64, Instant)>,
}

impl RateTracker {
    pub fn new() -> Self {
        Self { last: None }
    }

    pub fn update(
        &mut self,
        counter: u64,
        now: Instant,
        expected_interval: Duration,
    ) -> Option<f64> {
        let Some((last_counter, last_at)) = self.last else {
            self.last = Some((counter, now));
            return None;
        };

        let dt = now.saturating_duration_since(last_at);
        if dt.is_zero() {
            return None;
        }

        if dt > expected_interval.saturating_mul(5) {
            self.last = Some((counter, now));
            return None;
        }

        if counter < last_counter {
            self.last = Some((counter, now));
            return None;
        }

        self.last = Some((counter, now));
        let rate = (counter - last_counter) as f64 / dt.as_secs_f64();
        rate.is_finite().then_some(rate)
    }

    #[cfg(test)]
    fn reset(&mut self) {
        self.last = None;
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn interval(ms: u64) -> Duration {
        Duration::from_millis(ms)
    }

    #[test]
    fn first_sample_is_unknown_and_second_is_rate() {
        let t0 = Instant::now();
        let mut tracker = RateTracker::new();
        assert_eq!(tracker.update(0, t0, interval(1000)), None);
        assert_eq!(
            tracker.update(1024, t0 + interval(1000), interval(1000)),
            Some(1024.0)
        );
    }

    #[test]
    fn unchanged_counter_is_a_legitimate_zero() {
        let t0 = Instant::now();
        let mut tracker = RateTracker::new();
        tracker.update(4096, t0, interval(1000));
        assert_eq!(
            tracker.update(4096, t0 + interval(1000), interval(1000)),
            Some(0.0)
        );
    }

    #[test]
    fn counter_reset_is_unknown_then_recovers() {
        let t0 = Instant::now();
        let mut tracker = RateTracker::new();
        tracker.update(10_000, t0, interval(1000));
        assert_eq!(
            tracker.update(500, t0 + interval(1000), interval(1000)),
            None
        );
        assert_eq!(
            tracker.update(1524, t0 + interval(2000), interval(1000)),
            Some(1024.0)
        );
    }

    #[test]
    fn counter_wrap_does_not_produce_huge_rate() {
        let t0 = Instant::now();
        let mut tracker = RateTracker::new();
        tracker.update(u64::MAX - 10, t0, interval(1000));
        // Counter wrapped around to a small value.
        assert_eq!(tracker.update(5, t0 + interval(1000), interval(1000)), None);
        assert_eq!(
            tracker.update(1029, t0 + interval(2000), interval(1000)),
            Some(1024.0)
        );
    }

    #[test]
    fn exactly_five_times_interval_is_still_valid() {
        let t0 = Instant::now();
        let mut tracker = RateTracker::new();
        tracker.update(0, t0, interval(1000));
        // 5000 ms is not greater than 5 * 1000 ms, so the average is reported.
        assert_eq!(
            tracker.update(5000, t0 + interval(5000), interval(1000)),
            Some(1000.0)
        );
    }

    #[test]
    fn longer_than_five_times_resets_baseline_and_recovers() {
        let t0 = Instant::now();
        let mut tracker = RateTracker::new();
        tracker.update(0, t0, interval(1000));
        assert_eq!(
            tracker.update(6_000, t0 + interval(6000), interval(1000)),
            None
        );
        assert_eq!(
            tracker.update(7_024, t0 + interval(7000), interval(1000)),
            Some(1024.0)
        );
    }

    #[test]
    fn zero_dt_is_ignored_and_keeps_baseline() {
        let t0 = Instant::now();
        let mut tracker = RateTracker::new();
        tracker.update(0, t0, interval(1000));
        assert_eq!(tracker.update(100, t0, interval(1000)), None);
        assert_eq!(
            tracker.update(1024, t0 + interval(1000), interval(1000)),
            Some(1024.0)
        );
    }

    #[test]
    fn changing_interval_to_larger_uses_new_threshold() {
        let t0 = Instant::now();
        let mut tracker = RateTracker::new();
        // Operate at 500 ms first.
        tracker.update(0, t0, interval(500));
        assert_eq!(
            tracker.update(500, t0 + interval(500), interval(500)),
            Some(1000.0)
        );

        // User switches interval to 5 s. The new threshold is 5 * 5 s = 25 s,
        // so the 5 s gap is measured against the old baseline without a fake unknown.
        assert_eq!(
            tracker.update(5_500, t0 + interval(5500), interval(5000)),
            Some(1000.0)
        );
        // A 26 s gap under the current 5 s interval exceeds 5x and resets.
        assert_eq!(
            tracker.update(9_000, t0 + interval(31_500), interval(5000)),
            None
        );
        assert_eq!(
            tracker.update(10_000, t0 + interval(36_500), interval(5000)),
            Some(200.0)
        );
    }

    #[test]
    fn resetting_tracker_returns_to_unknown() {
        let t0 = Instant::now();
        let mut tracker = RateTracker::new();
        tracker.update(0, t0, interval(1000));
        tracker.update(1024, t0 + interval(1000), interval(1000));
        tracker.reset();
        assert_eq!(
            tracker.update(2048, t0 + interval(2000), interval(1000)),
            None
        );
    }
}
