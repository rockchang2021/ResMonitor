# AGENTS.md — ResMonitor

本文件适用于整个仓库，是人类与 AI 贡献者的统一入口。细节只在规范文档中维护，本文件保持精炼。

## 开头必读

开始任何工作前，按顺序阅读：

1. `.specify/memory/constitution.md` — 五条不可违反的原则
2. `specs/001-resource-monitor/spec.md` — 用户故事、`FR-xxx`、验收场景
3. `specs/001-resource-monitor/plan.md` — 架构、技术选型、Constitution Check
4. `specs/001-resource-monitor/tasks.md` — 当前任务 ID、依赖与验证方式
5. 与当前任务相关的 `contracts/*.md` 与 `data-model.md`

`AGENTS.md` 与规范冲突时以 Constitution 为准；实现与规格冲突时先改文档再改代码。

## SDD 工作流

1. 从 `tasks.md` 取一个未完成、无前置阻塞的任务，确认它对应的 US/FR 和验收场景。
2. 规格有缺口或与代码矛盾时先停下补充 `spec.md`（新范围写入 Clarifications）；技术取舍写入 `plan.md`/`research.md`，不要猜。
3. 差分、GPU 映射、状态转换等核心逻辑先写失败测试，再写实现使其通过。
4. 完成任务后执行任务列出的验证命令，把真实结果写进任务或验收记录，再勾选 `- [x]`；未验证或失败的保持未勾选并说明原因。
5. 行为变化先改规格与验收；新功能另建 `specs/002-...`；缺陷先补回归测试。
6. 硬件依赖项（真实 NVIDIA/AMD 设备）单独保留为任务；本机无法验证时标记阻塞，不用假数据或单测冒充通过。

## 常用命令

工具 shell 不加载 `.bashrc`，且本机代理影响回环连接与 pub 下载，Flutter 命令前先执行：

```bash
export PATH="$HOME/development/flutter/bin:$PATH"
export PUB_HOSTED_URL=https://pub.flutter-io.cn
export NO_PROXY=localhost,127.0.0.1,::1 no_proxy=localhost,127.0.0.1,::1
```

```bash
cargo test --manifest-path rust/Cargo.toml --workspace
cargo run --manifest-path rust/Cargo.toml -p monitor-cli -- --samples 5 --interval-ms 1000 --json
flutter analyze
flutter test
flutter run -d linux
```

FRB 生成命令：`flutter_rust_bridge_codegen generate`（需 `flutter` 在 `PATH`，配置见 `flutter_rust_bridge.yaml`）。依赖安装与版本记录以 `specs/001-resource-monitor/quickstart.md` 与 `research.md` R10 为准。

## 目录与边界

- `rust/monitor-core/`：纯采集、模型与计算，不依赖 Flutter、FFI；单位与字段语义见 `data-model.md`。
- `rust/monitor-ffi/`：最小桥接接口，只做转发与线程调度，不含指标规则。
- `rust/monitor-cli/`：无界面验证工具，输出 JSON 与采样耗时。
- `lib/src/rust/` 与 `rust_builder/`：生成代码，禁止手改。
- `lib/data/`：Repository 接口与桥接实现；`lib/state/`：轮询、历史、设置。
- `lib/ui/`：页面与组件，只通过状态层取数据；`lib/core/`：主题、格式化、文案。
- `specs/`、`.specify/`：规格与流程的唯一来源；`README.md` 只放快速开始、文档索引、GPU 支持矩阵与许可。

## 编码约定

- 字段名带单位：`*_bytes`、`*_bytes_per_sec`、`*_mhz`、`*_celsius`、`*_watts`；百分比统一 `0–100`。
- 可能缺失的值用 `Option`/可空类型，禁止 `NaN` 和哨兵值；未知必须能给出原因。
- Rust 不对外部数据使用 `unwrap`/`expect`；采集失败降级为状态，不让单点失败拖垮快照。
- 速率使用单调时钟和实际间隔；计数器回绕、重置、超长间隔按 `contracts/metrics.md` 处理。
- 界面文案集中在 `lib/core/strings.dart`；颜色、圆角、间距取 `lib/core/theme/` 的 token。
- 页面测试通过 `MonitorRepository` 的 Fake 实现注入快照，不依赖真实系统采集。
- 指标口径、进程 CPU 归一化、内存"已用"定义必须与 `contracts/metrics.md` 一致，界面标注口径。

## 完成标准与禁止事项

完成标准：任务关联 US/FR；相关测试/命令已实际执行且有结果；`flutter analyze` 无错误；行为、字段和状态与规格及契约一致；任务清单与文档已更新。

禁止事项：

- 不得用伪造数据、占位 0、随机数据或假 GPU 读数让界面"看起来正常"。
- 不得复制 FlClash 或其他 GPL 项目的源码、Logo、图标、字体或截图素材。
- 不得加入结束进程、调频、风扇控制、遥测上传或需要管理员权限的行为。
- 不得跳过失败测试、隐藏未验证项，或把未执行的命令写成已通过。
- 不得手改生成文件，不得让 `monitor-core` 依赖界面/FFI 类型。

## 参考

- Constitution：`.specify/memory/constitution.md`
- 当前特性：`specs/001-resource-monitor/spec.md`
- 验证步骤：`specs/001-resource-monitor/quickstart.md`
