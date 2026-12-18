# Implementation Plan: 本地电脑资源监视器

**Branch**: `001-resource-monitor` | **Date**: 2026-12-18 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/001-resource-monitor/spec.md`

## Summary

在 Linux 桌面提供一个类 FlClash 信息架构的本地资源监视器：Flutter Material 3 单窗口八页面，Rust 负责全部采集与计算。Rust 核心用 `sysinfo` 覆盖 CPU、内存、存储、网络与进程，用 NVML 读取 NVIDIA 显卡、用 sysfs 读取 Linux AMD 显卡；所有缺失值与失败都显式建模。界面以 1 秒默认间隔从 Rust 拉取快照，在 Dart 侧维护按单调时间定位的滚动历史与设置。核心逻辑不依赖界面，可通过 CLI 与测试独立验证。

## Technical Context

**Language/Version**: Rust（工具链 1.100.1，edition 2021 或模板默认）、Dart 3.14 / Flutter 3.50.1

**Primary Dependencies**: Rust：`sysinfo`、`nvml-wrapper`、`serde`；Flutter：`flutter_rust_bridge` v2、`flutter_riverpod`、`fl_chart`、`window_manager`、`shared_preferences`、`flutter_localizations`。实际解析到的稳定版本在脚手架阶段记录到 `research.md`。

**Storage**: 仅 `shared_preferences` 保存五项用户设置；历史只保存在内存中，重启清空。

**Testing**: `cargo test`（速率、GPU 映射、模型与状态）、`monitor-cli` 输出 JSON 与耗时、`flutter test`（格式化、历史、控制器、页面与空状态）、`flutter analyze`、`quickstart.md` 的桌面手工验收。

**Target Platform**: Linux 桌面（当前验证环境 Ubuntu 24.04 / X11）；Rust 采集层与 Flutter 代码避免 Linux 专属假设，但 Windows/macOS 不纳入 v1 验收。

**Project Type**: 桌面应用（Flutter 前端 + Rust 原生核心，FRB 桥接）

**Performance Goals**: 默认 1 秒刷新，60 秒内至少 55 次成功刷新；单次采样不超过 100 ms；30 分钟后进程内存增长不超过 20 MiB；历史点数不超过 600。

**Constraints**: 普通用户权限、只读、无遥测、离线可用；GPU 仅 NVIDIA NVML 与 Linux AMD sysfs；不复制 FlClash 素材；未知值不得显示为 0。

**Scale/Scope**: 单机单用户；8 个页面；最多 300 秒历史（0.5 秒间隔时 600 点）；进程列表包含系统可枚举的全部进程。

## Constitution Check

*GATE: 设计前与设计后各检查一次；不通过不进入实现。*

| 原则 | 设计前 | 设计后 |
|---|---|---|
| I. 规格先行，行为可追溯 | 通过。`spec.md` 的 US1–US6 与 FR-001–FR-028 已澄清并通过需求检查单；任务拆解会逐条关联 | 通过。技术选型只出现在本文件与 `research.md`；实现任务全部映射到 FR/US，指标与状态均有契约可对照 |
| II. 真实数据，显式未知 | 通过。FR-004/005/006 要求未知与失败显式显示 | 通过。`Option` 建模缺失值，`RateTracker` 首次/异常周期返回未知；GPU 逐字段降级、整卡失败保留旧值并标记过期；UI 契约定义 `—` 与原因提示 |
| III. 核心独立，关键逻辑测试先行 | 通过。核心与界面分离，CLI 可独立验证 | 通过。`monitor-core` 不依赖 FFI/UI；速率差分、边界重置、NVML 映射、AMD sysfs 夹具与 provider 状态先写失败测试；桥接层只转发与调度 |
| IV. 只读、最小权限、数据留在本机 | 通过。FR-007/021/027 已明确 | 通过。采集只读系统接口；不请求提权；无遥测；无进程写操作；NVML/sysfs 不可读仅降级 |
| V. 可重复验证为完成标准 | 通过。SC-001–SC-008 与 quickstart 计划可度量 | 通过。`tasks.md` 每项带验证方式；真实 NVIDIA/AMD 验收单列并允许阻塞；不将映射测试记为真机验证 |

**设计后结论**：五条原则全部通过，无未解释的门禁失败，无需 Complexity Tracking。

## 技术决策摘要

- **桥接与采样**：`flutter_rust_bridge` v2；Dart 控制器串行定时调用 `sample_snapshot(sample_interval_ms)`，Rust 按调用刷新并差分。选择拉取而非 Rust 推送流：单请求在途、无重复采样、取消简单，1 Hz 下无额外延迟需求。`sample_interval_ms` 用于判定超长间隔（阈值 = 5 × 间隔），不是 Rust 侧定时器。
- **FFI 接口**：仅 `system_info()` 与 `sample_snapshot(sample_interval_ms)`，均为异步函数，内部将阻塞采样放到阻塞线程池并共享一把互斥锁。错误仅在无法取得锁或参数非法时以异常返回；采集器级失败进入快照状态字段。
- **时间**：快照同时带 `sampled_at_unix_ms`（展示）与单调的 `monotonic_ms`（历史横轴、排序），避免系统时间被调整时历史跳变。
- **核心模型**：`Snapshot` 含 CPU、内存、全部挂载点、全部网络接口、GPU 区块与全部进程；伪文件系统/重复挂载、回环接口由核心附带标记返回，显示过滤与汇总口径在 Dart 侧按设置即时计算，因此切换设置对历史同样生效。
- **GPU**：`GpuProvider` 抽象；NVML 用 `nvml-wrapper` 动态加载，映射函数独立测试；AMD 扫描 sysfs，根目录可注入以便夹具测试；每张卡记录最近一次成功读数，整卡读取失败时保留并标记 `stale`。不支持或无驱动时以状态清单展示原因。
- **进程 CPU**：sysinfo 原始值按逻辑核心数归一化为整机百分比 `0–100`；首份快照不给出进程 CPU（未知），第二次采样起有效。
- **状态**：`MonitorController` 串行轮询，连续失败 2 次进入"数据已过期"并保留最后快照；无任何有效快照且失败 2 次为错误状态，可手动重试。
- **界面**：Material 3 定制主题、左侧导航（≥1200 展开、900–1199 图标栏）、概览卡片与实时曲线；仅挂载当前页面；图表使用 `fl_chart`，环形/迷你趋势自绘；原生窗口边框。
- **历史**：Dart 侧按采样保存网络逐接口、磁盘逐挂载点、GPU 逐设备的图表序列及 CPU/内存总览，按 `monotonic_ms` 与当前历史窗口裁剪；最多 600 点的硬上限。

## Project Structure

### Documentation (this feature)

```text
specs/001-resource-monitor/
├── spec.md
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── tasks.md
├── checklists/requirements.md
└── contracts/
    ├── ffi.md
    ├── metrics.md
    └── ui-states.md
```

### Source Code (repository root)

```text
AGENTS.md
.specify/                              # Spec Kit：章程、模板、脚本
lib/
├── main.dart
├── app.dart
├── core/
│   ├── strings.dart
│   ├── format/                        # 字节、速率、百分比、温度、时长
│   └── theme/                         # ColorScheme、token、ThemeData
├── src/rust/                          # FRB 生成绑定（不手改）
├── data/
│   ├── monitor_repository.dart        # 抽象接口 + Rust 实现
│   └── settings_store.dart            # 设置读写接口 + SharedPreferences 实现
├── state/
│   ├── monitor_controller.dart        # 轮询、快照、状态机、刷新
│   ├── history.dart                   # 滚动历史与派生序列
│   └── settings_controller.dart       # 五项设置
├── models/                            # UI 层派生视图数据（如需）
└── ui/
    ├── shell/app_shell.dart
    ├── pages/{overview,cpu,memory,disk,gpu,network,processes,settings}_page.dart
    └── widgets/{metric_card,ring_gauge,history_chart,sparkline,stat_tile,empty_state,process_table,...}.dart
rust/
├── Cargo.toml                         # workspace
├── monitor-core/
│   └── src/
│       ├── lib.rs
│       ├── model.rs
│       ├── rate.rs
│       ├── monitor.rs
│       ├── collect/{cpu,memory,disk,network,process,system}.rs
│       └── gpu/{mod,nvml,sysfs_amd}.rs
├── monitor-ffi/
│   └── src/api.rs
├── monitor-cli/
│   └── src/main.rs
└── rust_builder/                      # FRB 生成（如有，不手改）
test/
├── support/fakes.dart
├── format_test.dart
├── history_test.dart
├── monitor_controller_test.dart
└── pages_test.dart
```

## 实施阶段

1. **SDD 基线与需求**：章程、`AGENTS.md`、`spec.md`、需求检查单（已完成）。
2. **设计契约**：本文件、`research.md`、`data-model.md`、三份契约、`quickstart.md`、`tasks.md`，通过设计门禁。
3. **脚手架**：Flutter + FRB 模板、Rust workspace、依赖锁定、空壳构建与命令校准。
4. **Rust 核心与 CLI**：先测后写的 `RateTracker` 与 GPU 映射，再实现各采集器、Monitor、CLI。
5. **FFI**：两个异步接口、全局引擎、生成 Dart 绑定、Rust 侧 FFI 测试。
6. **Flutter 基础**：主题、格式化、Repository、控制器、历史、设置、外壳，Fake 数据跑通。
7. **页面与组件**：通用组件后逐页接入，实现全部 UI 状态与响应式。
8. **验收与收尾**：测试、构建、运行对照、任务记录、真实 GPU 任务标记阻塞、README 与 `AGENTS.md` 复核。

## 验证方式

按 `quickstart.md` 执行：`cargo test --manifest-path rust/Cargo.toml --workspace`、CLI JSON 与耗时检查、`flutter analyze`、`flutter test`、`flutter run -d linux` 逐页对照与 900×640/1280×820 尺寸检查。真实 NVIDIA/AMD 设备验收作为独立任务，无法在本机完成时保持未完成并注明原因。

## Complexity Tracking

无。设计未引入违反 Constitution 的额外复杂度；GPU 多 provider 与拉取模型均为满足规格的最小选择。
