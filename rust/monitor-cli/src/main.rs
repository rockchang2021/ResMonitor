use std::time::{Duration, Instant};

use monitor_core::{Monitor, Snapshot};

const USAGE: &str = "用法: monitor-cli [--samples N] [--interval-ms MS] [--json]\n\
  --samples N        采样次数（默认 1）\n\
  --interval-ms MS   采样间隔毫秒（100..=60000，默认 1000）\n\
  --json             每次采样输出一行 JSON\n\
  --help             显示本帮助";

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
struct CliArgs {
    samples: u64,
    interval_ms: u64,
    json: bool,
}

fn parse_args<I>(args: I) -> Result<CliArgs, String>
where
    I: IntoIterator<Item = String>,
{
    let mut samples = 1_u64;
    let mut interval_ms = 1000_u64;
    let mut json = false;

    let mut iter = args.into_iter();
    while let Some(arg) = iter.next() {
        match arg.as_str() {
            "--json" => json = true,
            "--help" | "-h" => return Err(USAGE.to_string()),
            "--samples" => {
                let raw = iter
                    .next()
                    .ok_or_else(|| "--samples 需要一个正整数".to_string())?;
                samples = raw
                    .parse::<u64>()
                    .map_err(|_| format!("--samples 不是合法整数：{raw}"))?;
                if samples == 0 {
                    return Err("--samples 必须大于 0".to_string());
                }
            }
            "--interval-ms" => {
                let raw = iter
                    .next()
                    .ok_or_else(|| "--interval-ms 需要一个整数".to_string())?;
                interval_ms = raw
                    .parse::<u64>()
                    .map_err(|_| format!("--interval-ms 不是合法整数：{raw}"))?;
            }
            other => return Err(format!("未知参数：{other}")),
        }
    }

    monitor_core::validate_sample_interval(interval_ms)?;
    Ok(CliArgs {
        samples,
        interval_ms,
        json,
    })
}

fn print_human(index: u64, snapshot: &Snapshot) {
    let cpu = snapshot
        .cpu
        .usage_percent
        .map(|value| format!("{value:.1}%"))
        .unwrap_or_else(|| "—".to_string());
    let memory = match (snapshot.memory.used_bytes, snapshot.memory.total_bytes) {
        (Some(used), Some(total)) => format!("{} / {}", used, total),
        _ => "—".to_string(),
    };
    println!(
        "采样 #{index}  CPU {cpu}  内存 {memory}  磁盘 {}  网络 {}  GPU 设备 {}  进程 {}",
        snapshot.disks.len(),
        snapshot.networks.len(),
        snapshot.gpus.devices.len(),
        snapshot.processes.len()
    );
}

fn main() {
    let args = match parse_args(std::env::args().skip(1)) {
        Ok(args) => args,
        Err(message) => {
            eprintln!("{message}");
            std::process::exit(2);
        }
    };

    let mut monitor = match Monitor::new() {
        Ok(monitor) => monitor,
        Err(error) => {
            eprintln!("初始化监控引擎失败：{error}");
            std::process::exit(1);
        }
    };

    for index in 1..=args.samples {
        let started = Instant::now();
        let snapshot = match monitor.sample(args.interval_ms) {
            Ok(snapshot) => snapshot,
            Err(error) => {
                eprintln!("采样失败：{error}");
                std::process::exit(1);
            }
        };
        let elapsed = started.elapsed();

        if args.json {
            match serde_json::to_string(&snapshot) {
                Ok(line) => println!("{line}"),
                Err(error) => {
                    eprintln!("序列化快照失败：{error}");
                    std::process::exit(1);
                }
            }
        } else {
            print_human(index, &snapshot);
        }
        eprintln!(
            "采样 #{index} 耗时 {:.2} ms",
            elapsed.as_secs_f64() * 1000.0
        );

        if index < args.samples {
            std::thread::sleep(Duration::from_millis(args.interval_ms));
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn args(values: &[&str]) -> Vec<String> {
        values.iter().map(|value| value.to_string()).collect()
    }

    #[test]
    fn defaults_are_single_second_sample() {
        let parsed = parse_args(args(&[])).expect("defaults should parse");
        assert_eq!(
            parsed,
            CliArgs {
                samples: 1,
                interval_ms: 1000,
                json: false,
            }
        );
    }

    #[test]
    fn parses_json_samples_and_interval() {
        let parsed = parse_args(args(&["--samples", "5", "--interval-ms", "500", "--json"]))
            .expect("valid args");
        assert_eq!(
            parsed,
            CliArgs {
                samples: 5,
                interval_ms: 500,
                json: true,
            }
        );
    }

    #[test]
    fn rejects_bad_inputs() {
        assert!(parse_args(args(&["--samples", "0"])).is_err());
        assert!(parse_args(args(&["--samples", "abc"])).is_err());
        assert!(parse_args(args(&["--interval-ms", "99"])).is_err());
        assert!(parse_args(args(&["--interval-ms", "60001"])).is_err());
        assert!(parse_args(args(&["--unknown"])).is_err());
        assert!(parse_args(args(&["--samples"])).is_err());
    }
}
