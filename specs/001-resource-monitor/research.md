# Research: 本地电脑资源监视器

**Date**: 2026-12-18 | **Plan**: [plan.md](./plan.md)

本文记录设计决策、被放弃的选项及其原因。技术细节以契约为准；依赖版本在脚手架完成后回填。

## R1. 桥接方式与采样模型

**Decision**: Flutter desktop + `flutter_rust_bridge` v2，Dart 控制器串行定时拉取 `sample_snapshot(interval_ms)`，不使用 Rust→Dart 推送流或本地 HTTP/WebSocket 服务。

**Rationale**:

- 默认 1 Hz 的指标不需要毫秒级推送；一次请求完成后再安排下一次，不会出现并发采样重叠或队列堆积。
- 页面切换共享同一控制器与同一份快照，不会因为多个页面订阅而重复触发系统采样。
- 不需要管理长连接生命周期、流取消与重新订阅；拉取间隔由 Rust 端按调用时间实际计算，暂停后恢复也能自洽。
- 相比自建 sidecar 进程和端口，FRB 生成类型安全的绑定，无端口冲突、无本机监听面，打包时随应用链接。

**Alternatives considered**:

- *Rust 广播流 + FRB StreamSink*：实时性相同，但需要处理流取消、订阅者引用计数与重连，收益不足以抵消复杂度。
- *sidecar + WebSocket*：进程独立便于调试，但增加打包、启动、退出清理和端口管理；`monitor-cli` 已覆盖无界面调试需求。
- *Tauri + Web 前端*：符合“底层 Rust”，但 FlClash 风格与现有 Flutter 环境不匹配，也放弃了 FRB 的类型生成。

**Consequences**: Dart 每次调用需传入当前采样间隔，Rust 用它作为超长间隔阈值（5×）；该参数不是 Rust 侧的定时器。FFI 只有 `system_info()` 与 `sample_snapshot(interval_ms)` 两个入口。

## R2. 系统指标采集库

**Decision**: 使用 `sysinfo`，封装在 `monitor-core` 的采集模块中；不直接读 `/proc`（GPU sysfs 除外）。

**Rationale**: 它同时提供 CPU 总体/逐核、内存与 Swap、磁盘容量与 I/O 累计量、网络累计字节与地址、进程 CPU/内存，跨平台，维护活跃。封装后可以在 API 变化时只改采集器，并便于用注入的时钟/计数测试差分逻辑。

**Alternatives considered**:

- *逐个解析 `/proc`、`/sys`*：数据更原始，但 Linux 绑定强、文件格式与权限差异多，工作量大。
- *`heim`、`psutil` 类绑定*：`heim` 维护状态不稳定；跨语言绑定增加部署依赖。

**Risks**: sysinfo 的接口在版本间有变化，CPU 使用率要求两次刷新且间隔不小于约 200 ms；进程 CPU 原始值可能超过 100%。均通过封装、预热和归一化处理（见 `contracts/metrics.md`）。

## R3. 显卡数据来源与降级

**Decision**: 统一 `GpuProvider` 抽象；v1 实现 NVIDIA（NVML，`nvml-wrapper` 动态加载）与 Linux AMD（sysfs，根目录可注入）。每个检测途径返回独立状态，设备字段独立可缺省；整卡读取失败保留上次成功值并标记过期。

**Rationale**: 没有跨厂商统一、免依赖的利用率与显存接口。NVML 动态库在驱动缺失时返回错误而不是链接失败；AMD 的 amdgpu sysfs 文件在普通用户下通常可读；按 provider 隔离可在无驱动机器上给出准确原因。sysfs 根目录可注入使映射与边界可用 fixtures 测试。

**Alternatives considered**:

- *仅用 `wgpu`/Vulkan 枚举*：只能得到适配器信息，得不到利用率、显存占用、温度、功耗。
- *Windows PDH / macOS IOKit*：不在 v1 的 Linux 验收范围。
- *Intel 显卡*：sysfs 不提供与 AMD 同等完整的标准文件；为控制范围不承诺，明确列为 Out of Scope。

**Limitations**: 当前开发机无可用 NVIDIA 驱动、无 AMD 显卡，真实设备读数只能留作阻塞任务；NVML 包装器返回的原始字段映射以固定输入单测，sysfs 以临时目录夹具单测。

## R4. 窗口边框与响应式

**Decision**: v1 使用系统原生窗口边框，`window_manager` 只设置标题、默认尺寸与最小尺寸；内容区侧栏在 ≥1200 px 展开文字、900–1199 px 收成图标栏。

**Rationale**: 自绘标题栏需要处理窗口拖动、贴边、最大化状态、Wayland/X11 差异与无障碍，对监控功能没有增益。原生边框把复杂度留到以后，内容区仍可完整呈现卡片式仪表盘风格。

**Alternatives considered**: 自绘无边框窗口（更接近桌面客户端视觉，但平台行为风险高）；`bitsdojo_window`（能力相近，但同样不解决原生行为差异）。

## R5. 图表与自绘组件

**Decision**: 折线/面积图用 `fl_chart` 并关闭默认隐式动画（仅在必要时做短过渡）；环形进度与迷你趋势条用 `CustomPainter`；页面加 `RepaintBoundary`。

**Rationale**: `fl_chart` 提供坐标轴、网格、触摸提示与多序列支持，节省大量绘图代码；环形与迷你条很简单，自绘可以减少依赖行为约束。1 Hz 更新不需要高帧率动画，关闭动画避免滚动更新时闪烁。

**Alternatives considered**: 全部自绘（工作量大、触摸提示与坐标计算重复）；`syncfusion_flutter_charts`（体积与许可成本更高）。

## R6. 状态管理与依赖注入

**Decision**: `flutter_riverpod` + 单一 `MonitorController`（轮询、状态、历史），通过 `MonitorRepository` 与 `SettingsStore` 抽象隔离平台调用。

**Rationale**: Riverpod 提供可测试的 provider 覆盖；控制器集中保证轮询单飞与状态转换；Fake Repository 让页面测试不依赖原生库和真实系统。页面局部状态（排序、搜索、选中项）留在对应 StatefulWidget 内。

**Alternatives considered**: `provider`（更简单但缺少编译期安全的依赖覆盖）；Bloc（状态事件样板多，8 个页面无需该复杂度）；直接在页面调用 FFI（不可测试、易于重复采样）。

## R7. 历史数据位置与形态

**Decision**: 历史保存在 Dart 侧内存，按 `monotonic_ms` 记录图表所需的派生序列：CPU 总使用率、内存占比、逐网络接口速率、逐磁盘读写速率、逐 GPU 指标；窗口 60/300 秒，硬上限 600 点。不保存完整 `Snapshot` 或进程列表。

**Rationale**: 历史只服务图表，保存完整快照（含全部进程）内存开销大且多数数据无用。按接口/磁盘/GPU 存储允许切换过滤设置或选中设备后，用当前口径重算历史，不需要在切换时丢历史。使用单调时间避免系统时钟调整导致横轴倒退；耗时图表按窗口裁剪。

**Alternatives considered**: Rust 侧保存历史后随快照下发（增加桥接数据量与 Rust 生命周期问题）；保存完整快照列表（内存占用高、派生口径难统一）；SQLite（超出“内存历史”的范围）。

## R8. 进程 CPU 口径与第三采样频率

**Decision**: 每次快照刷新全部进程；CPU 原始值除以逻辑核心数并限制在 0–100%，作为“整机占比”；首份快照不返回进程 CPU；默认按 CPU 降序、内存降序、PID 升序排列。若采样耗时超过 100 ms，先降低进程刷新频率作为优化，不改变展示口径。

**Rationale**: 任务要求进程页与概览 Top 5；sysinfo 的进程 CPU 可能超过 100%，直接展示会让“整机占用”不可加总。首份刷新没有历史基线，返回 0 违反真实数据原则，必须为未知。

**Alternatives considered**: 保留单核百分比并在界面标明（直观但与概览 CPU 总使用率不可加总）；把进程刷新放到单独 FFI 调用（多一个接口与状态同步问题）。

## R9. 挂载点与回环接口的过滤位置

**Decision**: 核心返回全部挂载点与接口，并附带 `is_pseudo`、`is_duplicate`、`is_loopback` 标记；显示过滤与汇总计算在 Dart 侧按设置执行并作用于历史。

**Rationale**: 设置可即时生效，无需重新配置 Rust；历史中保存逐接口速率使切换“汇总计入回环”后曲线能按新口径重算；同时保持核心输出完整、CLI 可检查原始数据。

**Alternatives considered**: 在 Rust 侧按配置过滤（切换需重启核心状态、历史口径不一致）。

## R10. 版本与实现记录

- 实际解析版本（2026-12-18，`Cargo.lock` / `pubspec.lock`）：
  - Rust：`sysinfo 0.40.5`、`nvml-wrapper 0.13.0`、`flutter_rust_bridge 2.13.0`、`serde 1.0.230`、`serde_json 1.0.157`、`tokio 1.54.2`
  - Dart：`flutter_riverpod 3.5.0`、`fl_chart 1.3.2`、`window_manager 0.7.2`、`shared_preferences 2.5.6`、`intl 0.20.3`、`material_ui 1.14.0`（模板依赖，替代已弃用的 `flutter/material.dart`）、`flutter_rust_bridge 2.13.0`、`flutter_lints 6.0.0`
- FRB 生成命令：先确保 `flutter` 在 `PATH`，再执行 `flutter_rust_bridge_codegen generate`（版本 2.13.0）。配置见根目录 `flutter_rust_bridge.yaml`：`rust_input: crate::api`、`rust_root: rust/monitor-ffi/`、`dart_output: lib/src/rust`、`type_64bit_int: true`（使 `u64` 映射为 Dart `int` 而非 `BigInt`）。
- 跨 crate 类型处理：FRB 会把 `monitor-core` 的外部类型当作不透明 `RustOpaqueMoi`，因此在 `rust/monitor-ffi/src/api/models.rs` 中维护与 `data-model.md` 字段一一对应的桥接 DTO，并用显式 `From` 转换；Dart 侧生成具名字段的不可变类，`lib/src/rust/**` 仍只由 codegen 生成。
- 桥接运行时：`spawn_blocking_with` 将采样放到 FRB 内置线程池，`system_info` 与 `sample_snapshot` 共用全局 `Mutex<Option<Engine>>`。
- 若实现阶段发现契约不可行，先更新 `plan.md`、契约与 `tasks.md`，再改代码。
