# Tasks: 本地电脑资源监视器

**Input**: Design documents from `/specs/001-resource-monitor/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/, quickstart.md

**Tests**: 核心逻辑（速率差分、分类/归一化纯函数、GPU 映射、AMD sysfs 夹具、状态机、历史、格式、页面）要求先写失败测试再实现，或在同一任务内先提交失败用例再补齐实现。勾选任务时必须附上实际执行结果。

**Organization**: 先完成 SDD 门禁与脚手架，再完成共享基础，随后按 US1（MVP）→ US2 → US3 → US4 → US5 → US6 增量交付。真实 NVIDIA/AMD 硬件验收单列，环境不允许时保持未勾选。

## Format: `[ID] [P?] [Story] Description`

- **[P]**: 可并行（不同文件，无未完成前置）
- **[Story]**: 所属用户故事，对应 `spec.md` 的 US1–US6
- 每个任务末尾的“验证”是勾选前必须实际执行的命令或验收步骤

## Path Conventions

工程根目录为 Flutter 应用根：`lib/`、`rust/`、`test/`；规范文档在 `.specify/` 与 `specs/001-resource-monitor/`。Rust 命令使用 `--manifest-path rust/Cargo.toml`。

## Phase 1: Setup（SDD 基线与脚手架）

- [x] T001 建立 SDD 基线：用 `specify init` 初始化 `.specify/`，编写 `.specify/memory/constitution.md`、根目录 `AGENTS.md`、`specs/001-resource-monitor/spec.md` 与 `checklists/requirements.md`（[US1–US6] [FR-001–FR-028]）
  - **验证**: 文件存在；需求检查单 22 项全部为 `[x]`；`spec.md` 无未决澄清。已由 sed/grep 人工复核。
- [x] T002 完成设计契约并通过门禁：`plan.md`（Constitution Check 两列通过）、`research.md`、`data-model.md`、`contracts/{ffi,metrics,ui-states}.md`、`quickstart.md`、本 `tasks.md`
  - **验证**: 文档齐全；Constitution 五条在 plan 中设计前后均为“通过”；本任务清单含格式、依赖与验证方式。已完成文档编写与交叉复核。
- [x] T003 搭建工程骨架：在当前目录用 Flutter + FRB 官方模板创建 Linux 桌面工程 `pulse_monitor`，建立 `rust/monitor-core`、`rust/monitor-ffi`、`rust/monitor-cli` workspace，保留 Linux 平台与生成代码（[FR-001]）
  - **验证**: `flutter pub get`、`flutter analyze` 通过；`cargo test --manifest-path rust/Cargo.toml --workspace` 通过；`flutter build linux --debug` 空壳可构建（若模板需要最小页面则先放入占位页）。
- [x] T004 锁定依赖版本并校准文档：解析 sysinfo、nvml-wrapper、flutter_rust_bridge、flutter_riverpod、fl_chart、window_manager、shared_preferences 的实际版本；用真实命令更新 `AGENTS.md`、`quickstart.md` 与 `research.md` R10（[FR-001] [FR-024] [FR-027]）
  - **验证**: 三条命令（Rust 测试、CLI、Flutter 运行/构建）均按文档可直接执行；`research.md` 记录版本与 FRB 生成命令。

## Phase 2: Foundational（Rust 核心与共享基础）

**⚠️ CRITICAL**: 本阶段完成前不开始任何用户故事页面的数据接入。

- [x] T005 按 `data-model.md` 在 `rust/monitor-core/src/model.rs` 实现全部结构体与枚举（`SystemInfo`、`Snapshot`、CPU/内存/磁盘/网络/GPU/进程），派生 serde 序列化（[FR-001] [FR-026]）
  - **验证**: `cargo test` 中模型 JSON 往返测试通过；字段名、单位后缀与文档一致。
- [x] T006 先写 `rust/monitor-core/src/rate.rs` 的失败测试：首次为 `None`、正常差分、计数不变返回 `Some(0.0)`、计数下降、大幅回绕、间隔恰为 5× 有效、超过 5× 重置、`dt=0`、重置后下一周期恢复（[FR-004] [FR-016]）
  - **验证**: 先运行测试并记录失败；测试覆盖 `contracts/metrics.md` 第 2 节全部条目。
- [x] T007 实现 `RateTracker` 使 T006 全部通过，保持无 `unwrap`/除法零风险（[FR-004] [FR-016]）
  - **验证**: `cargo test -p monitor-core rate` 全部通过；返回值无负数/NaN。
- [x] T008 实现系统、CPU、内存采集器与 `Monitor::new()` 预热（两次刷新、等待最小值），输出首份快照的 CPU/内存字段（[FR-008] [FR-009] [FR-010] [FR-011]）
  - **验证**: 单元/集成测试：预热后全局与逐核使用率在 `0–100` 且非空；内存 `used = total - available`；`frequency` 与负载缺失时为 `None` 而非 0。
- [x] T009 实现磁盘采集器：容量、`kind`、伪文件系统与重复挂载标记、逐项读写 `RateTracker`、排序与 `id`（[FR-012] [FR-013] [FR-016]）
  - **验证**: 纯函数测试覆盖 tmpfs/overlay/squashfs 等伪文件系统、真实 ext4 不隐藏、同一设备多挂载只保留首个、容量饱和不变量；真实主机快照存在根分区且无负速率。
- [x] T010 实现网络采集器：逐接口地址、链路、MAC、累计量、收/发 `RateTracker`、回环标记与排序（[FR-014] [FR-015] [FR-016]）
  - **验证**: 测试覆盖接口名提取、回环判定、累计量保持、速率首次 `None` 与第二周期有效；真实主机快照包含非空接口或给出空列表且不报错。
- [x] T011 实现进程采集器：内存 RSS、归一化 CPU（首份为 `None`）、不可读字段为 `None`、排序规则（[FR-011] [FR-020] [FR-022]）
  - **验证**: 纯函数测试：`raw=150, cores=8 → 18.75`、`raw` 为负/NaN → `None`/0 边界、超过 100 截断；排序 `None` 在后；真实主机首份进程 CPU 全为 `None`、第二份存在非空值。
- [x] T012 定义 `GpuProvider` 抽象、`GpuProviderState` 与注册表，固定输出 NVIDIA/AMD 两条 provider 状态；无设备/驱动缺失不得 panic（[FR-017] [FR-018]）
  - **验证**: 单元测试覆盖状态映射与空设备时仍返回两条状态；`monitor-core` 编译无平台专属 `unwrap`。
- [x] T013 [P] 先写 NVML 原始读数到 `GpuDeviceSnapshot` 的映射测试（含字段缺失、负值/非法读数、利用率边界），再实现 `rust/monitor-core/src/gpu/nvml.rs`（动态加载、初始化错误分类、整卡失败保留旧值并标 stale、设备移除）（[FR-017] [FR-018] [FR-019]）
  - **验证**: 映射测试全部通过；在本机无驱动环境运行采样，provider 状态为 `DriverUnavailable` 或等效非崩溃状态且有 `detail`；真实设备增加 `#[ignore]` 用例留给 T039。
- [x] T014 [P] 先写 AMD sysfs 夹具测试（临时根：`class/drm/card0/device/{vendor,gpu_busy_percent,mem_info_vram_*,product_name,uevent}`、`hwmon/hwmon0/{temp1_input,power1_average,fan1_input}`；非 AMD 跳过、权限/缺失文件逐字段降级），再实现 `rust/monitor-core/src/gpu/sysfs_amd.rs`（单位换算、名称回退、设备重枚举与 stale 规则）（[FR-017] [FR-018] [FR-019]）
  - **验证**: 夹具测试全部通过（1 张 AMD 卡换算正确、无 AMD 卡 → `NoDevice`、只读/缺失文件不崩溃）；不将夹具通过记为 T040 真机验证。
- [x] T015 组装 `Monitor::sample(interval_ms)` 与集成不变量测试：全字段无 NaN/负速率、百分比范围、`monotonic_ms` 严格递增、空磁盘/空网络可返回空列表（[FR-001] [FR-004] [FR-005] [FR-006]）
  - **验证**: 在本机连续采样测试通过；记录单次采样耗时；首份快照速率与进程 CPU 为 `None`、第二份起有值或合理为 `None`。
- [x] T016 实现 `rust/monitor-cli/src/main.rs`：`--samples N --interval-ms MS --json`，人类可读摘要，单次采样耗时写 stderr，参数校验（[FR-001] [FR-002] [FR-004]）
  - **验证**: `cargo run --manifest-path rust/Cargo.toml -p monitor-cli -- --samples 5 --interval-ms 1000 --json` 输出 5 份合法 JSON，首份速率 `null`，耗时 <100 ms（记录实际值）；非法参数非零退出并给出说明。
- [x] T017 [P] 实现 `lib/core/format/` 字节、速率、百分比、温度、功率、频率、风扇、运行时长格式化并写边界单测（1023/1024、各 1024 进位、未知 `—`），同步补充 `lib/core/strings.dart` 基础文案（[FR-026]）
  - **验证**: `flutter test test/format_test.dart` 全部通过；测试覆盖 `contracts/ui-states.md` 第 3 节逐项规则。

## Phase 3: Bridge & Shared UI Foundation

- [x] T018 实现 `rust/monitor-ffi/src/api.rs`：全局单例 `Monitor`、`system_info()` 与 `sample_snapshot(sample_interval_ms)` 异步接口、间隔校验、阻塞线程池与互斥锁；编写 Rust 侧 FFI 逻辑测试（不依赖 FRB 运行时）并用 codegen 生成 Dart 绑定（[FR-001] [FR-002] [FR-004]）
  - **验证**: `cargo test --workspace` 通过；间隔越界返回错误；连续调用 `monotonic_ms` 递增；`system_info` 幂等；生成代码位于 `lib/src/rust/` 且 `flutter analyze` 可编译。
- [x] T019 实现 `lib/data/monitor_repository.dart`：`MonitorRepository` 抽象（`systemInfo`、`sampleSnapshot`）与 FRB 实现，捕获异常映射为上层可处理的失败；提供测试用 `FakeMonitorRepository`（[FR-001] [FR-005] [FR-006]）
  - **验证**: `flutter analyze` 通过；Fake 可按序返回快照或抛出异常；控制器测试使用 Fake，不触发原生调用。
- [x] T020 [P] 实现主题 token 与 `ThemeData`：浅/深色 ColorScheme、卡片/描边/圆角/间距/指标色 token、中文文字主题与 `fontFamilyFallback`（[FR-023] [FR-025]）
  - **验证**: `flutter test` 中主题测试确认明暗 ColorScheme、卡片色与 token 可读取；无硬编码颜色散落在页面（代码检查）。
- [x] T021 先写 `lib/state/history.dart` 的失败测试（按时窗裁剪、600 点硬上限、`monotonicMs` 重复/倒退丢弃、窗口缩小立即裁剪、按接口过滤汇总重算、GPU 按设备过滤），再实现 `HistoryBuffer` 与派生序列（[FR-003] [FR-015] [FR-019]）
  - **验证**: `flutter test test/history_test.dart` 全部通过；覆盖数据模型“HistorySample/HistoryBuffer”规则。
- [x] T022 实现 `lib/state/settings_controller.dart` 与 `SettingsStore`（SharedPreferences 实现 + 内存实现）：五项设置默认值、校验、持久化、写入失败保留会话值（[FR-024] [FR-023]）
  - **验证**: 设置单元测试：默认值正确；保存后可被新实例读取；非法间隔/窗口回退默认；Fake 存储失败不抛到界面。
- [x] T023 先写控制器测试（串行轮询不重叠、间隔切换重排下一次、首份加载、失败两次转 stale 并保留快照、成功恢复、无快照失败两次为 error、重试立即采样、销毁后忽略迟到结果），再实现 `lib/state/monitor_controller.dart`（使用 Fake Repository 与可注入定时调度，不依赖真实等待）（[FR-002] [FR-004] [FR-005] [FR-006]）
  - **验证**: `flutter test test/monitor_controller_test.dart` 全部通过，无真实 1 秒等待；状态阈值与 `contracts/ui-states.md` 第 1 节一致。

## Phase 4: User Story 1 - 一眼掌握整机状态（Priority: P1）🎯 MVP

- [x] T024 [US1] 实现 `lib/ui/shell/app_shell.dart`：侧边导航八项、页面切换、顶栏标题与刷新状态组件、主题快捷切换；宽度 ≥1200 展开、900–1199 图标栏（使用 token，非选中页不构建）（[FR-001] [FR-025] [FR-028]）
  - **验证**: Widget 测试在 1280 与 1000 宽度下找到完整侧栏/图标栏与八项导航；点击切换仅挂载当前页；状态文字与图标随 `loading/live/stale/error` 变化。
- [x] T025 [US1] 实现通用组件：`SectionCard`、`MetricCard`、`RingGauge`（CustomPainter）、`Sparkline`、`HistoryChart`（fl_chart，百分比固定 0–100 / 速率自动缩放、孤立点与空数据提示）、`UnknownValue`（含原因 Tooltip）、`EmptyState`、状态横幅（[FR-004] [FR-005] [FR-028]）
  - **验证**: 组件测试覆盖未知显示 `—` 与原因、空数据提示“正在积累历史数据…”、图表无 NaN 崩溃、长文本省略不溢出。
- [x] T026 [US1] 实现 `lib/ui/pages/overview_page.dart`：主机卡片、五个资源卡片（含显卡不可用摘要与可见磁盘摘要）、可切换趋势图（CPU/内存/网络/显存）、Top 5 进程、加载/过期/错误占位（[FR-008] [FR-004] [FR-005] [FR-006] [FR-015] [FR-018]）
  - **验证**: `flutter test` 页面测试用 Fake 快照验证五个卡片真实文本与单位、不可用 GPU 原因、Top 5 排序、速率未知显示 `—`；过期时保留数值并出现“数据已过期”；本阶段可用 `flutter run` 冒烟（可延后到 T035 完整验收）。

## Phase 5: User Story 2 - CPU 与内存明细（Priority: P1）

- [x] T027 [US2] 实现 `lib/ui/pages/cpu_page.dart`：总使用率环形 + 历史面积图、逐核使用列表（多核可滚动/换行）、平均频率、1/5/15 分钟负载及各自未知状态（[FR-009] [FR-011] [FR-028]）
  - **验证**: Widget 测试：逐核数量与 `per_core_usage_percent` 一致；频率/负载缺失显示 `—` 且有原因；空逐核时显示空状态。
- [x] T028 [US2] 实现 `lib/ui/pages/memory_page.dart`：内存环/条、已用/可用/总量、Swap 条与“已启用/未启用”分支、历史趋势与口径说明（[FR-010] [FR-026]）
  - **验证**: Widget 测试：口径文字可见；内存未知显示空状态；Swap 总量 0 显示“未启用交换空间”；百分比与格式正确。

## Phase 6: User Story 3 - 磁盘与网络明细（Priority: P2）

- [x] T029 [US3] 实现 `lib/ui/pages/disk_page.dart`：可见挂载点列表（按设置过滤）、容量条、选中磁盘详情与读写速率/双序列趋势、伪/重复标签、选中项失效回退、空状态（[FR-012] [FR-013] [FR-016] [FR-028]）
  - **验证**: Widget 测试：默认隐藏 pseudo/duplicate，开启后出现并带标签；选中项被隐藏后回退到首个可见项；无 I/O 时显示系统未提供说明；无磁盘时显示空状态。
- [x] T030 [US3] 实现 `lib/ui/pages/network_page.dart`：汇总上下行与双序列趋势（按回环设置重算）、逐接口卡片（状态/地址/速率/累计量/回环标签）、空状态（[FR-014] [FR-015] [FR-016] [FR-028]）
  - **验证**: Widget 测试：切换回环设置后汇总数字与历史曲线按新口径变化，逐接口列表不变；无地址显示“无地址”；速率未知显示 `—` 与原因；无接口时显示空状态。

## Phase 7: User Story 4 - 显卡监控与不可用说明（Priority: P2）

- [x] T031 [US4] 实现 `lib/ui/pages/gpu_page.dart`：provider 状态区（无设备时展示原因列表）、设备选择与指标卡（利用率/显存/温度/功耗/风扇）、按设备与指标过滤的历史趋势、单卡 stale/note 展示、空状态（[FR-017] [FR-018] [FR-019] [FR-028]）
  - **验证**: Widget 测试：两条 provider 状态及 detail 显示；部分字段 `None` 显示 `—`；stale 卡保留旧值并显示“读数已过期”；切换设备后曲线不含其他设备数据；无设备时不显示 0 指标图。

## Phase 8: User Story 5 - 只读进程列表（Priority: P2）

- [x] T032 [US5] 实现 `lib/ui/pages/processes_page.dart`：总数与 CPU 口径说明、名称/PID 搜索、列头升降序（CPU/内存/名称/PID）、默认 CPU 降序、不可读字段 `—`、只读表格、无匹配/空列表状态、长名称省略与 Tooltip（[FR-020] [FR-021] [FR-022] [FR-028]）
  - **验证**: Widget 测试：搜索与排序结果正确（含 `None` 排后）；点击表头切换升降序；页面不存在任何结束/挂起/优先级写操作；空列表与无匹配提示正确。

## Phase 9: User Story 6 - 设置、主题与响应式（Priority: P3）

- [x] T033 [US6] 实现 `lib/ui/pages/settings_page.dart` 并接通五项设置：主题三选、采样间隔、历史窗口、汇总计入回环、显示全部挂载点、关于与口径说明；即时生效、持久化、存储失败非阻塞提示（[FR-023] [FR-024] [FR-027]）
  - **验证**: Widget/控制器测试：每项修改立即反映到 provider 状态与界面；历史窗口缩小后点数减少；重启等价（重建应用读取存储）后五项恢复；存储异常不崩溃。
- [x] T034 [US6] 响应式收口：逐页检查并修复 900×640 与 1280×820 下的布局，保证导航断点、卡片网格列数、长路径/长名称省略与滚动正常（[FR-025] [FR-028]）
  - **验证**: `flutter test` 中参数化渲染八个页面在两种尺寸均无溢出异常；1000 宽度为图标栏、1280 为完整侧栏。逐页人工调整确认无截断。

## Phase 10: Polish & Cross-Cutting

- [ ] T035 桌面端联合验收（不依赖特定 GPU 硬件）：按 `quickstart.md` 运行应用，逐页与 `top`、`free`、`df`、`/proc/net/dev` 对照并记录结果；验证加载/实时/过期/错误、切页历史保留、设置即时生效（[FR-001]–[FR-016] [FR-023]–[FR-026] [SC-001]–[SC-003] [SC-006] [SC-007]）
  - **验证**: `quickstart.md` 验收表逐项记录实际结果与偏差；无未解释的失败。
  - **实际记录**: 已完成 CLI 与 free/df 数值对照、widget 测试覆盖四态/设置/切页；当前显示环境缺少可用 GLX/EGL 上下文（Failed to create EGL context），无法完成桌面逐页可视验收，故保持未勾选。
- [ ] T036 性能与长时运行检查：CLI 单次采样耗时；桌面端长时运行记录 RSS 增长与历史点数上限（目标 30 分钟；若时间或环境不允许，记录实际时长并保持未完成）（[SC-005]）
  - **验证**: 记录运行环境、时长、首末 RSS、最大历史点数与采样耗时；达到阈值才勾选。
  - **实际记录**: CLI 单次采样实测 7.4–12.4 ms（<100 ms）；因桌面渲染面无法创建且无法等待 30 分钟，未完成桌面长时 RSS/历史点数观测，保持未勾选。
- [ ] T037 Linux release 构建与启动冒烟：`flutter build linux --release`，启动产物确认能进入概览页（[SC-001]）
  - **验证**: 构建命令返回 0，产物存在并启动后无崩溃日志。
  - **实际记录**: `flutter build linux --release` 返回 0，产物 build/linux/x64/release/bundle/pulse_monitor 存在；启动产物因当前环境 EGL/GLX 不可用无法确认进入概览页，保持未勾选。
- [x] T038 文档收尾：按实际结果更新 `quickstart.md` 的验收记录、`tasks.md` 证据、`research.md` 版本；编写根 `README.md`（快速开始、文档索引、GPU 支持矩阵、许可说明，不重复规格）；复核 `AGENTS.md` 命令与边界（[FR-027]）
  - **验证**: `README.md` 链接全部有效；`AGENTS.md` 中每条命令实际可执行；`specs`、`plan` 与实际实现无不一致项（有则已记录）。
- [ ] T039 **阻塞（本机环境）**：真实 NVIDIA 设备验收：在有可用驱动的机器上运行 `monitor-core` 忽略测试与应用，核对利用率、显存、温度、功耗、风扇字段及 stale 规则（[FR-017] [FR-018] [SC-004]）
  - **阻塞原因**: 当前开发机 NVIDIA 驱动无法通信（`nvidia-smi` 失败、NVML 不可用）。保持未勾选；映射单测不能替代本项。验证：`nvidia-smi` 与显卡页读数对照并记录。
- [ ] T040 **阻塞（本机环境）**：真实 AMD 设备验收：在带 AMD GPU 且 `amdgpu` 已加载的 Linux 机器上核对显卡页读数与 sysfs 值（[FR-017] [FR-018] [SC-004]）
  - **阻塞原因**: 当前开发机为 NVIDIA 显卡且驱动不可用，没有 AMD 设备。保持未勾选；夹具测试不能替代本项。验证：对照 `/sys/class/drm/card*/device` 文件值与界面并记录。
- [x] T041 最终质量门禁：`cargo fmt --all -- --check`（若已安装 rustfmt）、`cargo test --manifest-path rust/Cargo.toml --workspace`、`flutter analyze`、`flutter test` 全量通过；检查无生成文件手改、无调试打印、无硬编码密钥或外部请求（[FR-001]–[FR-028]）
  - **验证**: 四条命令结果记录在此任务；任何失败如实保留未勾选并说明。

## Dependencies & Execution Order

- Phase 1（T003–T004）→ Phase 2（T005–T017）→ Phase 3（T018–T023）→ US1（T024–T026）→ US2（T027–T028）→ US3（T029–T030）→ US4（T031）→ US5（T032）→ US6（T033–T034）→ Polish（T035–T041）。
- `[P]` 任务可在其前置完成后并行：T013 与 T014；T017 可与 Rust 采集并行；T020 可与状态层并行。
- 核心逻辑测试任务先于对应实现：T006→T007、T013/T014 内部先测后实现、T021、T023 先测后实现、T018/T019 先行为测试。
- T039、T040 依赖硬件环境，不阻塞软件交付，但必须保持未勾选并写明阻塞原因。

## Parallel Example: Foundational

```text
# T007 完成后可并行：
T013  NVML 映射测试与实现
T014  AMD sysfs 夹具测试与实现
T017  格式化工具与单测（Flutter 侧）
```

## Implementation Strategy

- **MVP 优先**：T001–T026 完成即可得到可用的概览应用；随后每个用户故事独立可验收。
- **增量交付**：每完成一个故事，其页面测试与对应契约检查通过后才进入下一个。
- **真实证据**：所有勾选必须在任务下留有实际命令结果或简短记录；环境阻塞项不勾选。

## 实际验证记录（2026-12-18）

- **T003**：`flutter pub get`（经 PUB_HOSTED_URL 镜像）成功；`flutter analyze` 无问题；`cargo test --manifest-path rust/Cargo.toml --workspace` 通过；`flutter build linux --debug` 成功生成 `build/linux/x64/debug/bundle/pulse_monitor`。
- **T004**：`research.md` R10 已回填 Cargo.lock/pubspec.lock 实际版本与 FRB 生成命令；`AGENTS.md`、`quickstart.md` 已补充 PATH/PUB_HOSTED_URL/NO_PROXY 与镜像说明；三条核心命令实测可执行。
- **T005–T017**：`monitor-core` 44 项测试全部通过，覆盖模型 serde 往返、RateTracker 边界、系统/CPU/内存/磁盘/网络/进程采集、GPU 注册表、NVML 映射/失败保留 stale/设备移除/初始化错误分类、AMD sysfs 夹具、Monitor 集成不变量；CLI 3 项测试通过；`--samples 5 --interval-ms 1000 --json` 实测输出 5 份合法 JSON（首份速率与进程 CPU 为 null，第二份起有值），单次耗时 9.4–12.4 ms，非法参数退出码 2；`test/format_test.dart` 与文案 `lib/core/strings.dart` 通过。
- **T018**：`monitor-ffi` 4 项测试通过（间隔越界拒绝、system_info 幂等、连续采样 monotonic 递增且含两条 provider、并发调用串行不交错）；`flutter_rust_bridge_codegen generate` 重新生成 `lib/src/rust/`（`type_64bit_int: true`，DTO 字段映射为 Dart 具名类型），`flutter analyze` 无问题。
- **T019–T023**：`test/repository_test.dart`、`test/theme_test.dart`、`test/history_test.dart`、`test/settings_test.dart`、`test/monitor_controller_test.dart` 全部通过，覆盖 Fake 异常与队列、明暗 token、600 点上限/窗口裁剪/重复丢弃/回环汇总重算/GPU 过滤、设置校验/持久化/写入失败保留会话值、串行轮询/间隔重排/stale 与恢复/error/重试/销毁忽略迟到结果。
- **T024–T034**：`test/shell_test.dart`、`test/widgets_test.dart`、`test/overview_page_test.dart`、`test/cpu_memory_pages_test.dart`、`test/disk_network_pages_test.dart`、`test/gpu_processes_pages_test.dart`、`test/settings_responsive_test.dart`、`test/widget_test.dart` 全部通过；验证 1280 完整侧栏/1000 图标栏/仅挂载当前页、状态指示器四态、未知值 Tooltip 与空状态、图表数据不足/NaN 不崩溃、概览五卡与 Top5、CPU 逐核/负载、内存口径与交换未启用、磁盘过滤/回退/无 I/O、网络回环重算与接口保留、GPU 原因/stale/设备切换曲线隔离、进程排序搜索与只读、设置五项生效与持久化及写入失败提示、900×640 与 1280×820 八页无溢出。
- **T038**：`README.md` 重写为快速开始、文档索引、GPU 支持矩阵与许可说明；`quickstart.md` 含实际验证记录与环境限制；`AGENTS.md` 命令已校准；文档链接路径均存在。
- **T039 / T040**：本机 NVIDIA 驱动未加载、无 AMD 设备，保持阻塞未勾选。
- **T041**：最终门禁实测：`cargo fmt --manifest-path rust/Cargo.toml --all -- --check` 通过；`cargo test --manifest-path rust/Cargo.toml --workspace` 通过（51 项：3+44+4）；`flutter analyze` 无问题；`flutter test` 76 项全部通过。生成文件未手改，未发现调试打印、密钥或外部请求代码。

