# Contract: 指标口径与计算规则

**Feature**: 001-resource-monitor | **Date**: 2026-12-18

本文件定义每项指标从系统数据到 `Snapshot` 字段的规则。字段类型见 `data-model.md`；凡本文件未覆盖的字段以数据模型为准。核心实现与测试必须逐条对应。

## 1. 时间与采样

- 采样间隔 `I = sample_interval_ms`，合法范围 `100..=60_000`。
- `sampled_at_unix_ms`：`SystemTime::now()` 自 UNIX 纪元起的毫秒数；早于纪元时为 0。仅用于展示。
- `monotonic_ms`：引擎创建时记录 `Instant` 零点，此后 `zero.elapsed().as_millis()`；每次 `sample_snapshot` 结果必须严格大于上一次（若同毫秒则取上次 +1）。用于历史横轴、排序与过期计时。
- CPU 预热：`Monitor::new()` 中先刷新 CPU 一次，等待不少于 `sysinfo::MINIMUM_CPU_UPDATE_INTERVAL`，再刷新一次；首份快照直接使用预热后的使用率，不再额外等待。
- 首份快照中：CPU（使用率/逐核/频率/负载）、内存、磁盘容量、网络累计量可有效；所有速率字段（磁盘读写、网络收发）为 `None`；所有进程的 `cpu_percent` 为 `None`，`memory_bytes` 可有效。

## 2. 速率差分（`RateTracker`）

对每个需要速率的累计计数（磁盘读/写、网络收/发）维护独立状态：`last_counter: Option<u64>`、`last_at: Option<Instant>`。每次调用 `update(counter, now, I)`，其中 `expected = Duration::from_millis(I)`：

1. 无基线：记录 `(counter, now)`，返回 `None`。
2. `dt = now - last_at`；若 `dt <= 0`：返回 `None`，不更新基线。
3. 若 `dt > 5 × expected`：判定为采样中断，记录 `(counter, now)` 为新基线，返回 `None`。
4. 若 `counter < last_counter`：判定为计数重置/回绕，记录 `(counter, now)` 为新基线，返回 `None`。
5. 否则 `rate = (counter - last_counter) as f64 / dt.as_secs_f64()`（`counter == last_counter` 时合法结果为 `0.0`），记录 `(counter, now)`，返回 `Some(rate)`。

不变量：返回值永不为负、永不为 NaN/无穷；第一次调用必为 `None`；任意一次 `None` 之后的第一次有效调用不得延续旧基线。阈值使用调用方传入的当前配置间隔：采样间隔从 0.5 秒改为 5 秒后阈值变为 25 秒，紧接着的 5 秒采样按实际间隔计算速率，不产生额外的未知周期；此后超过 25 秒的间隔才重置基线。测试使用可注入的 `Instant`（或等价时钟）覆盖：首次、正常差分、计数不变、计数下降、大幅回绕、恰好 5 倍（有效）、超过 5 倍（重置）、`dt=0`、增大采样间隔后的阈值切换、重置后恢复。

## 3. CPU

| 字段 | 来源与公式 | 未知条件 |
|---|---|---|
| `usage_percent` | sysinfo 全局 CPU 使用率，限制到 `[0,100]` | CPU 刷新失败 |
| `per_core_usage_percent` | sysinfo 各逻辑核心使用率，逐个限制到 `[0,100]` | CPU 刷新失败时整个列表为空；长度保持系统逻辑核心数 |
| `frequency_mhz` | 所有 `frequency() > 0` 的逻辑核心频率的算术平均，四舍五入为整数 MHz | 无任何有效频率读数 |
| `load_avg_*` | sysinfo 负载均值（Linux） | 非 Linux 或读取失败，三个字段均为 `None`（不得填 0） |

CPU 使用率定义与 sysinfo 一致：自上一次刷新以来的平均占用。

## 4. 内存

| 字段 | 公式/来源 | 未知条件 |
|---|---|---|
| `total_bytes` | sysinfo `total_memory()` | 值为 0 或读取失败 → `None` |
| `available_bytes` | sysinfo `available_memory()` | 读取失败 → `None` |
| `used_bytes` | `total - available`（饱和到 0，且不大于 total） | total 或 available 为 `None` → `None` |
| `swap_total_bytes` | sysinfo 交换总量 | 读取失败 → `None` |
| `swap_used_bytes` | sysinfo 交换已用，限制为 `<= swap_total` | 读取失败 → `None`；交换总量为 0 时为 `Some(0)` |

界面计算占用百分比：`used_bytes / total_bytes × 100`，仅当两者均有效且 `total_bytes > 0`；界面标注“已用 = 总量 − 可用”。不以 `free` 命令的 `used` 列作为校准目标（其口径包含 buff/cache，与本定义不同）。

## 5. 磁盘

### 5.1 容量与排序

- 每次采样刷新磁盘列表、容量与 I/O 累计量；`total_bytes = total_space()`，`available_bytes = available_space()`，`used_bytes = total_bytes.saturating_sub(available_bytes)`。
- 设备名 `name` 为空时，`id` 以挂载点派生为 `mount:<mount_point>`（挂载点也为空则跳过该条目）；否则 `id = "<name>|<mount_point>"`。
- 列表按 `mount_point` 字典序排列（相同则按 `name`、`id`）。
- `kind`：由 sysinfo 磁盘类型映射为 `SSD`、`HDD` 或 `Unknown`。

### 5.2 伪文件系统与重复挂载标记

- `is_pseudo = true` 当 `file_system`（转小写、去空白）属于：`squashfs`、`overlay`、`tmpfs`、`devtmpfs`、`proc`、`sysfs`、`cgroup`、`cgroup2`、`autofs`、`ramfs`、`devpts`、`pstore`、`securityfs`、`debugfs`、`tracefs`、`configfs`、`fusectl`、`mqueue`、`hugetlbfs`、`bpf`、`rpc_pipefs`、`nsfs`、`efivarfs`，或文件系统名以 `fuse.` 开头且挂载点位于 `/run/user`、`/sys`、`/proc`、`/dev` 之下（`/run/media` 下的可移动磁盘属于真实存储，不隐藏）。不按“只读”或“可移动”隐藏真实磁盘。
- `is_duplicate`：对非空 `name` 分组，组内按（`mount_point` 字符串长度升序，`mount_point` 字典序）保留第一项为非重复，其余标记为重复。空 `name` 不参与重复判断。
- 核心不删除被标记项；界面在设置关闭时隐藏 `is_pseudo || is_duplicate` 的项。

### 5.3 读写速率

- 对每个挂载点条目维护两个 `RateTracker`（读、写），输入为 sysinfo 该磁盘的累计读/写字节，按第 2 节计算；`sample_interval_ms` 传入当前值。
- 键为 `id`；刷新后不存在的条目从跟踪表中移除，重新出现时从新基线开始（首次为 `None`）。
- I/O 计数不可获得或系统不提供：保持 `None`；不得把容量可用当成 I/O 可用。

## 6. 网络

### 6.1 逐接口字段

- 每个接口每次采样刷新；`name` 为空时跳过。`mac_address` 取 sysinfo 的 MAC（全零/未指定时为空串）。`is_up` 由接口 operational state 映射：`Up → Some(true)`；`Down`、`Testing`、`Dormant`、`NotPresent`、`LowerLayerDown` → `Some(false)`；`Unknown`/未识别 → `None`（不得把未知当成停用）。`is_loopback`：接口名为 `lo`、以 `lo0` 开头、名称含 `loopback`，或其非空地址列表全部为回环地址（`127.0.0.0/8` 或 `::1`）。
- 地址：来自 sysinfo 的 IP 网络列表，按 IPv4/IPv6 分别提取地址字符串（不含前缀长度），去重后按字典序排列。
- 累计量：`total_received_bytes`、`total_transmitted_bytes` 取 sysinfo 接口累计值。
- 速率：对 `total_received_bytes` 与 `total_transmitted_bytes` 各维护一个 `RateTracker`，键为接口名，规则同第 2 节。接口消失后移除跟踪；重新出现时首次为 `None`。
- 列表按 `name` 字典序。

### 6.2 汇总（Dart 派生，不在核心模型内）

- 参与集合：`includeLoopbackInTotals == false` 时排除 `is_loopback == true` 的接口；为 `true` 时包含全部接口。不因 `is_up == false` 排除接口。
- `down = Σ received_bytes_per_sec`（仅加非 `None` 项），`up = Σ transmitted_bytes_per_sec`；若参与集合中没有任何非 `None` 值，则汇总对应方向为 `None`。已知的 `0.0` 计入求和。
- 历史曲线按每个历史样本的接口列表使用同一规则逐点重算；切换设置后整条曲线立即按新口径显示，不篡改原始数据。
- 概览网络卡片显示汇总下行/上行；网络页同时显示汇总与逐接口明细。逐接口列表始终包含回环接口。

## 7. 进程

- 每次采样刷新全部进程的 CPU、内存与名称。
- `memory_bytes = Some(process.memory())`（RSS 字节）；刷新失败或系统不提供时为 `None`。
- `cpu_percent`：仅当存在上一次采样基线时计算：`raw = process.cpu_usage()`（单核 100% 口径，可能大于 100）；`normalized = clamp(raw / logical_cores, 0, 100)`；`logical_cores = max(1, System::cpus().len())`。首份快照所有进程 `cpu_percent = None`。非有限值按 `None` 处理。
- 列表排序：`cpu_percent` 降序（`None` 排最后），其次 `memory_bytes` 降序（`None` 最后），再按 `pid` 升序。
- 进程从系统消失时从列表中移除；PID 复用不做特殊处理，由下一次快照自然反映。
- 界面搜索/排序只作用于快照副本，不请求核心重排。

## 8. 显卡

### 8.1 通用规则

- 核心始终输出两条 `GpuProviderStatus`：`nvidia-nvml`（显示名 `NVIDIA（NVML）`）与 `amd-sysfs`（显示名 `AMD（Linux sysfs）`）。每个 provider 独立探测，互不影响。
- provider 初始化成功且发现设备：`Available`；初始化成功但无设备：`NoDevice`；驱动/库缺失或不通信：`DriverUnavailable`；有设备但关键读数全部因权限不可读：`PermissionDenied`；非 Linux 上的 AMD：`Unsupported`；其他错误：`Error`。非 `Available` 时 `detail` 必须给出可读原因；`Available` 时通常为 `None`。
- 每个设备的每个字段独立可缺省；同卡某字段不可得不影响其他字段。数值范围：利用率、显存占比、风扇占空比 `[0,100]`；显存 `used <= total`；温度、功率非负。
- 设备发现后保留稳定 `id`。整卡读取失败时：有上次成功读数则沿用并置 `stale=true`、`note=Some(原因)`；无成功读数则指标全为 `None`、`stale=false`、`note=Some(原因)`。下次成功读取后指标更新、`stale=false`、`note=None`（若有局部字段不可用说明可保留）。设备从系统消失则从 `devices` 移除。

### 8.2 NVIDIA（NVML）

- 通过 `nvml-wrapper` 动态加载 NVML；初始化失败映射：无权限 → `PermissionDenied`；库缺失、驱动未加载/不通信、不支持 → `DriverUnavailable`；其余 → `Error`，并把错误文本放入 `detail`。不得因驱动缺失阻止应用启动。
- 初始化成功且设备数为 0 → `NoDevice`；否则 `Available`。
- 设备：`id = "nvidia:" + uuid`（UUID 取不到时 `nvidia:<index>`）；`name` 取设备名称，空则 `NVIDIA GPU <index>`；`vendor = "NVIDIA"`。
- 字段映射：利用率 → `utilization_rates().gpu`；显存总量/已用 → `memory_info()`；温度 → GPU 核心温度传感器（摄氏度）；功耗 → `power_usage()` 毫瓦 / 1000；功耗上限 → `power_management_limit()` 毫瓦 / 1000；风扇占空比 → `fan_speed(Some(0))` 百分比（设备不支持时为 `None`）；`fan_rpm` 不从 NVML 填充。
- 字段查询返回"不支持"类错误时视为该字段 `None`；返回设备丢失类错误时若设备已不可枚举则移除，否则按整卡失败规则处理。映射逻辑接受原始读数值，必须可用构造输入单测，不依赖真实 GPU。

### 8.3 Linux AMD（sysfs）

- 根目录默认 `/sys`，可注入测试根。枚举 `class/drm/card[0-9]+/device`；读取 `vendor`，去除空白、转小写后等于 `0x1002` 才视为 AMD 设备；其他厂商跳过。找不到 `class/drm` 目录 → `NoDevice`；读取枚举失败（权限等）→ `PermissionDenied` 或 `Error`。
- 设备：`id = "amd:" + PCI_SLOT_NAME`（来自 `device/uevent`），缺失时用 `amd:cardN`；`name` 优先读 `device/product_name`，否则用 `AMD GPU (<PCI_ID>)`（如 `AMD GPU (1002:7550)`），再缺则 `AMD GPU (cardN)`；`vendor = "AMD"`。`provider_id = "amd-sysfs"`。
- 字段文件与换算（均位于 `device/` 下，除 hwmon 子目录）：
  - 利用率：`gpu_busy_percent`（整数百分比，限制 0–100）。
  - 显存：`mem_info_vram_total`、`mem_info_vram_used`（字节）；`used > total` 时丢弃该次显存读数（两者 `None`）。
  - 温度：`hwmon/hwmon*/temp1_input`，毫摄氏度 / 1000；没有 `temp1_input` 时取字典序第一个 `temp*_input`。
  - 功耗：`power1_average`，微瓦 / 1_000_000；缺失时回退 `power1_input`；功耗上限不填充（sysfs 该值语义不统一）。
  - 风扇转速：`hwmon/hwmon*/fan1_input`（RPM）；`fan_percent` 不填充。
- 字段文件不存在视为该字段不支持（`None`）；权限不足视为该字段不可读（`None` 并写入设备 `note`）。发现 AMD 卡但所有卡的利用率与显存关键文件都因权限不可读且无任何可读指标 → provider `PermissionDenied`；至少有一个设备可读 → `Available`。
- 每次采样重新枚举设备以反映热插拔/移除；保留已发现设备的稳定键以维持历史连续。

## 9. 采样耗时与降级

- `Monitor::sample` 记录本次耗时（不进入快照模型，CLI 自行计时）。设计预算 100 ms；若超出，允许把进程刷新降为每 2 次采样一次并沿用上次进程数据（需记录在此处并更新测试），不得降低其他核心指标频率或伪造数据。
- 采样函数不得因任何单个采集器失败而提前返回错误；缺失字段按上述规则置 `None` 或状态。

## 10. 变更流程

修改任何公式、范围、阈值或文件/字段映射前，先更新本文件与 `data-model.md` 及对应测试，再修改实现。
