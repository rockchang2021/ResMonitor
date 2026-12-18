# Data Model: 本地电脑资源监视器

**Feature**: 001-resource-monitor | **Date**: 2026-12-18

所有字段名以本文件为准；`monitor-core` 的 Rust 结构体与 FRB 生成的 Dart 类型一一对应。接口调用与失败语义见 `contracts/ffi.md`，每项指标的计算公式见 `contracts/metrics.md`。

## 通用规则

- 时间以毫秒整数表示，字节以 `u64`，速率以 `f64` 字节/秒，百分比为 `0–100` 的 `f64`。
- 可能缺失的标量/对象使用 `Option<T>`，在 Dart 侧为可空类型。禁止用 `NaN`、无穷大或哨兵值表示未知。
- 百分比字段在核心中限制在 `0–100`；`Option` 为 `None` 表示未知，`Some(0.0)` 表示已确认的 0。
- 列表顺序稳定：磁盘按挂载点字典序，网络按接口名字典序，GPU 按 provider 顺序后按设备发现顺序，进程按 `cpu_percent` 降序（`None` 最后）、`memory_bytes` 降序、PID 升序。
- `id` 字段是历史关联键，采样之间保持稳定；界面不使用 `id` 作为展示名。

## SystemInfo

调用 `system_info()` 返回，整个进程生命周期内不变。

| 字段 | 类型 | 说明 |
|---|---|---|
| `hostname` | `String` | 主机名；取不到时为空字符串 |
| `os_name` | `String` | 操作系统短名，如 `Linux` 或发行版名 |
| `os_version` | `String` | 完整系统版本字符串；取不到时为空字符串 |
| `kernel_version` | `String` | 内核版本；取不到时为空字符串 |
| `physical_cores` | `Option<u32>` | 物理核心数；系统不提供时为 `None` |
| `logical_cores` | `u32` | 逻辑核心数，至少为 1；用于进程 CPU 归一化 |
| `total_memory_bytes` | `u64` | 总内存；读取失败时为 0，界面内存展示以快照为准 |

## Snapshot

每次 `sample_snapshot(sample_interval_ms)` 返回一份完整快照。

| 字段 | 类型 | 说明 |
|---|---|---|
| `sampled_at_unix_ms` | `u64` | 采样时刻的墙上时钟毫秒，仅用于展示时间；可能因系统校时前后跳动 |
| `monotonic_ms` | `u64` | 自核心引擎创建起单调递增的毫秒数，用于历史横轴、排序与过期时间计算 |
| `uptime_seconds` | `u64` | 系统已运行秒数 |
| `cpu` | `CpuSnapshot` | CPU 区块，非空 |
| `memory` | `MemorySnapshot` | 内存区块，非空但字段可未知 |
| `disks` | `Vec<DiskSnapshot>` | 全部挂载点，包含被标记为伪/重复的项；可能为空 |
| `networks` | `Vec<NetworkSnapshot>` | 全部网络接口，包含回环；可能为空 |
| `gpus` | `GpuSection` | 显卡检测途径状态与设备列表；可能没有设备 |
| `processes` | `Vec<ProcessSnapshot>` | 全部可枚举进程，包含不可读字段；可能为空 |

## CpuSnapshot

| 字段 | 类型 | 约束 | 说明 |
|---|---|---|---|
| `usage_percent` | `Option<f64>` | `0–100` | 全部核心总使用率 |
| `per_core_usage_percent` | `Vec<f64>` | 每项 `0–100` | 与 `logical_cores` 等长（可用时）；`usage_percent` 为 `None` 时为空 |
| `frequency_mhz` | `Option<u64>` | `> 0` | 各逻辑核心当前频率的算术平均，四舍五入；无有效读数时为 `None` |
| `load_avg_1` / `load_avg_5` / `load_avg_15` | `Option<f64>` | `>= 0` | Linux 1/5/15 分钟负载均值；系统不提供时各自为 `None` |

## MemorySnapshot

| 字段 | 类型 | 约束 | 说明 |
|---|---|---|---|
| `total_bytes` | `Option<u64>` | `> 0` | 物理内存总量；读取失败或值为 0 时为 `None` |
| `used_bytes` | `Option<u64>` | `<= total` | 已用 = 总量 − 可用；仅在总量与可用量都已知时有值 |
| `available_bytes` | `Option<u64>` | `<= total` | 可用内存（含可回收缓存） |
| `swap_total_bytes` | `Option<u64>` | `>= 0` | 交换空间总量 |
| `swap_used_bytes` | `Option<u64>` | `<= swap_total` | 交换空间已用；总交换为 0 时为 `Some(0)` |

## DiskSnapshot

| 字段 | 类型 | 说明 |
|---|---|---|
| `id` | `String` | 稳定键：设备名 + `|` + 挂载点；设备名为空时由核心生成非空标识 |
| `name` | `String` | 设备名，如 `/dev/nvme0n1p2`；可能为空 |
| `mount_point` | `String` | 挂载路径 |
| `file_system` | `String` | 文件系统类型，如 `ext4` |
| `kind` | `String` | `SSD`、`HDD`、`Unknown` 之一 |
| `is_removable` / `is_read_only` | `bool` | 系统标记 |
| `is_pseudo` | `bool` | 伪文件系统（tmpfs、overlay、squashfs 等） |
| `is_duplicate` | `bool` | 同一设备名出现多次时，除保留项外的其余挂载点 |
| `total_bytes` | `u64` | 文件系统总容量 |
| `used_bytes` | `u64` | 总量 − 可用量（饱和减法） |
| `available_bytes` | `u64` | 非特权用户可用空间 |
| `read_bytes_per_sec` | `Option<f64>` | 设备读取速率；未知时为 `None` |
| `write_bytes_per_sec` | `Option<f64>` | 设备写入速率；未知时为 `None` |

不变量：`used_bytes + available_bytes == total_bytes`（因饱和减法，当可用量大于总量时 `used_bytes == 0` 且和可能小于总量）。历史关联键为 `id`。

## NetworkSnapshot

| 字段 | 类型 | 说明 |
|---|---|---|
| `name` | `String` | 接口名，如 `eth0`、`lo`；列表内唯一，历史关联键 |
| `is_up` | `Option<bool>` | 链路是否启用：`Some(true)` 已启用、`Some(false)` 已停用、`None` 表示系统未报告（如回环接口的 operational state 为 unknown） |
| `is_loopback` | `bool` | 回环接口标记 |
| `mac_address` | `String` | MAC 地址；不可得时为空字符串 |
| `ipv4_addresses` | `Vec<String>` | 接口上的 IPv4 地址（不含前缀长度） |
| `ipv6_addresses` | `Vec<String>` | 接口上的 IPv6 地址（不含前缀长度） |
| `received_bytes_per_sec` | `Option<f64>` | 下行速率；未知时为 `None` |
| `transmitted_bytes_per_sec` | `Option<f64>` | 上行速率；未知时为 `None` |
| `total_received_bytes` | `u64` | 累计接收字节 |
| `total_transmitted_bytes` | `u64` | 累计发送字节 |

汇总速率不进入核心模型，由界面按接口列表与设置计算（见 `contracts/metrics.md`）。

## GpuSection、GpuProviderStatus 与 GpuDeviceSnapshot

```text
GpuSection
├── providers: Vec<GpuProviderStatus>
└── devices: Vec<GpuDeviceSnapshot>
```

### GpuProviderStatus（每个检测途径一条，固定包含 NVIDIA 与 AMD 两条）

| 字段 | 类型 | 说明 |
|---|---|---|
| `provider_id` | `String` | `nvidia-nvml` 或 `amd-sysfs` |
| `display_name` | `String` | `NVIDIA（NVML）` 或 `AMD（Linux sysfs）` |
| `state` | `GpuProviderState` | 见下表 |
| `detail` | `Option<String>` | 失败或降级时的可读原因；正常时通常为 `None` |

`GpuProviderState` 取值：`Available`（初始化成功）、`NoDevice`（可用但未发现设备）、`DriverUnavailable`（驱动未加载/不通信/库缺失）、`PermissionDenied`（发现设备但关键文件因权限不可读）、`Unsupported`（当前系统不支持该途径）、`Error`（其他初始化或枚举错误）。

### GpuDeviceSnapshot

| 字段 | 类型 | 说明 |
|---|---|---|
| `id` | `String` | `nvidia:<UUID>` 或 `amd:<PCI 槽位>` 等稳定标识；历史关联键 |
| `provider_id` | `String` | 所属检测途径 |
| `name` | `String` | 设备名称；无法获得型号时用可读的回退名（如 `AMD GPU (1002:7550)`） |
| `vendor` | `String` | `NVIDIA` 或 `AMD` |
| `utilization_percent` | `Option<f64>` | GPU 利用率，`0–100`；驱动/设备不提供时 `None` |
| `memory_total_bytes` | `Option<u64>` | 显存总量 |
| `memory_used_bytes` | `Option<u64>` | 显存已用 |
| `temperature_celsius` | `Option<f64>` | 温度，摄氏度 |
| `power_watts` | `Option<f64>` | 当前功耗，瓦 |
| `power_limit_watts` | `Option<f64>` | 功耗上限，瓦 |
| `fan_percent` | `Option<f64>` | 风扇占空比（NVML 可提供），`0–100` |
| `fan_rpm` | `Option<u32>` | 风扇转速（AMD sysfs 可提供），RPM |
| `stale` | `bool` | `true` 表示以下指标沿用最近一次成功读数，因本次整卡读取失败而保留 |
| `note` | `Option<String>` | 可读补充：整卡读取失败原因、首次读取失败原因或部分字段不可用说明 |

不变量：

- `memory_used_bytes` 与 `memory_total_bytes` 同时存在时满足 `used <= total`。
- 设备被枚举后即使首次读取失败也保留条目，指标为 `None`、`stale=false`、`note` 说明原因；不静默消失。
- 整卡读取失败且存在上次成功读数时：指标不变、`stale=true`、`note` 给出原因；恢复后清除 `stale` 与过期说明。
- 设备从系统消失（如移除）时从 `devices` 移除，不保留过期幽灵卡。
- 任一字段不可得只把该字段置为 `None`，不影响同卡其他字段或其他卡。

## ProcessSnapshot

| 字段 | 类型 | 说明 |
|---|---|---|
| `pid` | `u32` | 进程 ID |
| `name` | `String` | 进程名；不可得时为空字符串 |
| `cpu_percent` | `Option<f64>` | 整机归一化 CPU 占比，`0–100`；首份快照与不可读时为 `None` |
| `memory_bytes` | `Option<u64>` | 常驻内存（RSS）字节；不可读时为 `None` |

进程不以 PID 作为历史键；历史中不保存进程序列。

## Dart 侧派生模型

以下类型不属于 FFI，存在于 `lib/state/`，用于界面与测试：

- **MonitorSettings**：`themeMode`（`system`/`light`/`dark`）、`sampleIntervalMs`（500/1000/2000/5000，默认 1000）、`historyWindowSeconds`（60/300，默认 60）、`includeLoopbackInTotals`（默认 `false`）、`showAllMounts`（默认 `false`）。
- **MonitorStatus**：`loading`（尚无成功快照且失败不足两次）、`live`（有快照且连续失败不足两次）、`stale`（有快照且连续失败达到两次）、`error`（从未成功且失败达到两次或遇到不可恢复错误）。同时保存 `consecutiveFailures`、`lastSuccessMonotonicMs`、`lastError`。
- **HistorySample**：`monotonicMs`、`cpuPercent: double?`、`memoryPercent: double?`、`networks: Map<String, RatePair>`、`loopbackNetworks: Set<String>`、`diskIo: Map<String, RatePair>`、`gpus: Map<String, GpuHistoryPoint>`；`RatePair` 保存收发/读写两个 `double?`，`GpuHistoryPoint` 保存 `utilizationPercent`、`memoryPercent`、`temperatureCelsius`、`powerWatts`（均可空）。仅保存图表所需序列；`loopbackNetworks` 记录每个历史点的回环接口名，用于切换“汇总计入回环接口”后按新口径重算历史曲线。
- **HistoryBuffer**：按 `monotonicMs` 递增追加，按当前历史窗口裁剪，硬上限 600 点；对重复或倒退的 `monotonicMs` 丢弃新点；提供按时间窗口、接口过滤与设备选择生成序列的方法。
- **界面选择状态**：当前页面、选中的磁盘 `id`、选中的 GPU `id` 与趋势指标、概览趋势指标、进程搜索与排序；不持久化，除当前页面外不跨重启保留。

## 明确不建模的内容

- 不建模历史持久化、数据库实体、用户账号、远程节点、告警规则。
- 不建模任何进程写操作或 GPU 控制参数（仅记录功耗上限用于展示，不提供修改）。
- 不建模 FlClash 的代理、订阅、配置等概念。
