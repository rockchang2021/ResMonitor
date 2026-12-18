use std::sync::Mutex;

use monitor_core::{validate_sample_interval, Monitor};

use super::models::{Snapshot, SystemInfo};

struct Engine {
    monitor: Monitor,
    info: SystemInfo,
}

static ENGINE: Mutex<Option<Engine>> = Mutex::new(None);

fn with_engine<T>(action: impl FnOnce(&mut Engine) -> Result<T, String>) -> Result<T, String> {
    let mut guard = ENGINE
        .lock()
        .map_err(|_| "监控引擎互斥锁已中毒（此前采样线程异常退出）".to_string())?;
    if guard.is_none() {
        let monitor = Monitor::new().map_err(|error| format!("初始化监控引擎失败：{error}"))?;
        let info: SystemInfo = monitor.system_info().into();
        *guard = Some(Engine { monitor, info });
    }
    let engine = guard
        .as_mut()
        .ok_or_else(|| "监控引擎初始化失败：引擎状态不可用".to_string())?;
    action(engine)
}

fn system_info_blocking() -> Result<SystemInfo, String> {
    with_engine(|engine| Ok(engine.info.clone()))
}

fn sample_blocking(sample_interval_ms: u64) -> Result<Snapshot, String> {
    validate_sample_interval(sample_interval_ms)?;
    with_engine(|engine| engine.monitor.sample(sample_interval_ms).map(Into::into))
}

fn spawn_blocking<T, F>(action: F) -> impl std::future::Future<Output = Result<T, String>>
where
    T: Send + 'static,
    F: FnOnce() -> Result<T, String> + Send + 'static,
{
    let handle = flutter_rust_bridge::spawn_blocking_with(
        action,
        crate::frb_generated::FLUTTER_RUST_BRIDGE_HANDLER.thread_pool(),
    );
    async move {
        handle
            .await
            .map_err(|error| format!("阻塞采样任务执行失败：{error}"))?
    }
}

/// Returns cached static host information, initializing the engine on first use.
pub async fn system_info() -> Result<SystemInfo, String> {
    spawn_blocking(system_info_blocking).await
}

/// Performs one blocking snapshot sample on the blocking thread pool.
pub async fn sample_snapshot(sample_interval_ms: u64) -> Result<Snapshot, String> {
    validate_sample_interval(sample_interval_ms)?;
    spawn_blocking(move || sample_blocking(sample_interval_ms)).await
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn invalid_interval_is_rejected() {
        assert!(sample_blocking(0).is_err());
        assert!(sample_blocking(99).is_err());
        assert!(sample_blocking(60_001).is_err());
    }

    #[test]
    fn system_info_is_idempotent() {
        let first = system_info_blocking().expect("system info");
        let second = system_info_blocking().expect("system info again");
        assert_eq!(first, second);
        assert!(first.logical_cores >= 1);
    }

    #[test]
    fn consecutive_samples_increase_monotonic_and_include_providers() {
        let first = sample_blocking(1000).expect("first sample");
        let second = sample_blocking(1000).expect("second sample");
        assert!(second.monotonic_ms > first.monotonic_ms);
        assert_eq!(first.gpus.providers.len(), 2);
        assert_eq!(second.gpus.providers.len(), 2);
    }

    #[test]
    fn concurrent_samples_are_serialized_without_corruption() {
        let handles: Vec<_> = (0..4)
            .map(|_| std::thread::spawn(|| sample_blocking(1000)))
            .collect();
        let mut monotonic_values = Vec::new();
        for handle in handles {
            let snapshot = handle
                .join()
                .expect("thread should not panic")
                .expect("sample should succeed");
            monotonic_values.push(snapshot.monotonic_ms);
        }
        monotonic_values.sort_unstable();
        monotonic_values.dedup();
        assert_eq!(monotonic_values.len(), 4, "all samples must be distinct");
    }
}
