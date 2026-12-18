# Contract: Flutter ↔ Rust 桥接接口

**Feature**: 001-resource-monitor | **Date**: 2026-12-18

桥接层只暴露两个函数，不提供流、事件总线或额外查询。结构体字段以 `data-model.md` 为准。

## 接口

```rust
// 概念签名；FRB 生成 Dart 时的命名风格由工具决定，Repository 负责封装差异。
async fn system_info() -> Result<SystemInfo, String>;

async fn sample_snapshot(sample_interval_ms: u64) -> Result<Snapshot, String>;
```

### `system_info()`

- 首次调用时惰性创建全局 `Monitor`（预热 CPU 基线、初始化 GPU providers），然后返回缓存的静态 `SystemInfo`。
- 后续调用直接返回同一份数据，不重新枚举系统。
- 可以与其他调用并发发起；内部通过互斥锁串行化初始化，不产生多份引擎。

### `sample_snapshot(sample_interval_ms)`

- 参数是调用方当前配置的采样间隔，单位毫秒；用于速率基线的超长间隔判定。合法范围 `100..=60_000`（含端点），超出范围返回 `Err`，不执行采样。
- 每次调用都执行一次采样并返回新 `Snapshot`，不缓存上一次结果；`monotonic_ms` 严格递增（调用间隔过短时也至少 +1）。
- 采样是阻塞操作，必须在阻塞线程池执行，不占用异步执行线程；与 `system_info()` 共用同一把互斥锁。
- 调用方保证同一时刻最多一个 `sample_snapshot` 在途；并发调用即使发生也只是排队，不报错、不交错状态。
- 单次采样耗时超过 100 ms 不构成错误；调用方在下次采样前不会重复发起。

### 错误语义

`Err` 仅用于：

1. 全局引擎无法初始化（正常系统不应发生）；
2. 互斥锁中毒（此前采样线程 panic，属于缺陷）；
3. `sample_interval_ms` 超出合法范围。

任何采集器、系统接口、GPU 驱动/文件的失败都不得让函数返回 `Err`，必须降级进入快照的 `Option`、状态或 `note` 字段（见 `contracts/metrics.md`、`data-model.md`）。错误字符串可读，包含失败阶段；不要在错误中泄露环境变量或用户数据。

### 生命周期与取消

- 没有 `shutdown`/`close` 接口；引擎生命周期与进程一致。应用退出由进程终止处理。
- 调用方在 Future 完成前关闭窗口或取消订阅时，Rust 侧已开始的采样不会被中断，但不会影响下次启动；Dart 控制器必须忽略已销毁控制器之后返回的结果。
- 不保存历史；历史完全由 Dart 侧维护。

## 全局引擎

- 引擎单例（进程内唯一），内部持有 `Monitor`、静态 `SystemInfo` 与互斥锁。
- `Monitor::new()` 完成一次 CPU 预热（两次刷新、间隔不小于 sysinfo 的最小值，通常约 200 ms），使首份快照的 CPU 使用率可用；网络/磁盘速率与进程 CPU 仍按“至少两次采样”规则为未知。
- FFI 层不包含指标计算、过滤、单位换算或归一化；这些属于 `monitor-core` 或界面派生模型。

## 测试义务

- Rust 单元/集成测试验证：合法/非法间隔；连续两次调用 `monotonic_ms` 递增；多次调用 `system_info()` 返回相同结果；未初始化 GPU 环境下 `sample_snapshot` 仍成功并包含 provider 状态；两个并发调用不会交错破坏状态。
- Dart 侧在 Repository 测试中用假实现验证异常到错误状态的映射；组件测试不调用真实 FFI。
- 生成绑定（`lib/src/rust/**`）只由 codegen 产生；若生成签名因 FRB 版本略有差异（如 Future 包装），以本契约的行为语义为准并在 `research.md` 记录。
