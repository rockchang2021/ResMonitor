# ResMonitor（pulse_monitor）

本地桌面资源监视器：Flutter 界面 + Rust 采集核心，通过 `flutter_rust_bridge` 桥接。只读监控 CPU、内存、磁盘、显卡、网络与进程，历史仅保存在内存，无遥测与外部网络请求。

## 快速开始

```bash
export PATH="$HOME/development/flutter/bin:$PATH"
export PUB_HOSTED_URL=https://pub.flutter-io.cn
export NO_PROXY=localhost,127.0.0.1,::1 no_proxy=localhost,127.0.0.1,::1

cargo test --manifest-path rust/Cargo.toml --workspace
flutter pub get
flutter analyze
flutter test
flutter run -d linux
```

无界面验证：

```bash
cargo run --manifest-path rust/Cargo.toml -p monitor-cli -- --samples 5 --interval-ms 1000 --json
```

完整的依赖安装、验证步骤、系统工具对照与已知环境限制见 [quickstart.md](specs/001-resource-monitor/quickstart.md)。

## 文档索引

- [AGENTS.md](AGENTS.md) — 人与 AI 贡献者的统一入口、命令与边界
- [.specify/memory/constitution.md](.specify/memory/constitution.md) — 五条不可违反的原则
- [spec.md](specs/001-resource-monitor/spec.md) — 用户故事、功能需求与验收场景
- [plan.md](specs/001-resource-monitor/plan.md) — 架构、技术选型与 Constitution Check
- [research.md](specs/001-resource-monitor/research.md) — 技术取舍与依赖版本记录
- [data-model.md](specs/001-resource-monitor/data-model.md) — 字段语义与派生模型
- [contracts/ffi.md](specs/001-resource-monitor/contracts/ffi.md) — 桥接接口、错误与生命周期
- [contracts/metrics.md](specs/001-resource-monitor/contracts/metrics.md) — 指标口径与降级规则
- [contracts/ui-states.md](specs/001-resource-monitor/contracts/ui-states.md) — 状态、格式化与交互契约
- [tasks.md](specs/001-resource-monitor/tasks.md) — 任务清单、验证与阻塞记录
- [quickstart.md](specs/001-resource-monitor/quickstart.md) — 运行、对照与验收记录

## GPU 支持矩阵

| 检测途径 | 厂商/平台 | 利用率 | 显存 | 温度 | 功耗 | 风扇 | 不可用时的表现 |
|---|---|---|---|---|---|---|---|
| `nvidia-nvml` | NVIDIA / Linux（NVML 动态加载） | 支持 | 支持 | 支持 | 支持（含上限） | 占空比（设备支持时） | `DriverUnavailable` / `PermissionDenied` 等状态与 `detail` 原因 |
| `amd-sysfs` | AMD / Linux（`amdgpu` sysfs） | 支持 | 支持 | 支持（hwmon） | 支持（hwmon，无上限） | 转速 RPM | `NoDevice` / `PermissionDenied` 等状态与 `detail` 原因 |
| Intel / 其他 | — | 不在 v1 范围 | — | — | — | — | 不显示伪造读数，仅列出 NVIDIA/AMD 两条检测途径状态 |

字段缺失时界面显示 `—` 并给出原因；整卡读取失败保留上次读数并标记“读数已过期”；设备移除后条目消失。无可用驱动时应用正常运行。

## 目录

- `rust/monitor-core/` — 纯采集、模型与计算（不依赖 Flutter/FFI）
- `rust/monitor-ffi/` — 最小桥接与 DTO 转发（`api/models.rs`、`api/monitor.rs`）
- `rust/monitor-cli/` — 无界面验证工具（JSON 与采样耗时）
- `lib/` — Flutter 状态层、主题、格式化与页面；`lib/src/rust/` 为生成绑定，不手改
- `specs/`、`.specify/` — SDD 规格与流程的唯一来源

## 许可说明

本项目为原创实现，不包含 FlClash 或其他 GPL 项目的源码、Logo、图标、字体或截图素材，也未打包第三方字体文件。界面字体使用系统默认与中文回退（Noto Sans CJK SC、PingFang SC、Microsoft YaHei）。仓库当前未附开源许可证文件；如需要对外分发，请先补充许可证并核对依赖许可（Flutter、Rust crates 与 pub 包各自遵循其原始许可）。
