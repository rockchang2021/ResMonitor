# Quickstart: 本地电脑资源监视器

**Feature**: 001-resource-monitor | **Date**: 2026-12-18

## 前提

- Linux 桌面（当前验证环境 Ubuntu 24.04，X11），Flutter 3.50.1 位于 `$HOME/development/flutter`，Rust 工具链与 Linux 桌面构建依赖已就绪。
- 工具 shell 不加载 `.bashrc`，且本机代理会影响本地回环连接与 pub 下载，每个新 shell 先执行：

```bash
export PATH="$HOME/development/flutter/bin:$PATH"
export PUB_HOSTED_URL=https://pub.flutter-io.cn
export NO_PROXY=localhost,127.0.0.1,::1 no_proxy=localhost,127.0.0.1,::1
```

- Cargo 依赖镜像已写入根目录 `.cargo/config.toml`（rsproxy 稀疏索引）；如可直连 crates.io 可删除该文件。
- 首次安装依赖需要访问 pub/crates 镜像；运行时不需要网络。若代理导致下载失败，先解决代理或使用本地缓存，不要修改代理配置以外的系统设置。
- NVIDIA 读数需要可用的 NVIDIA 驱动与 NVML；AMD 读数需要 `amdgpu` 暴露的 sysfs 文件。普通用户权限即可，不要用 `sudo` 运行应用。

## 核心独立验证（不需要 Flutter 界面）

```bash
cargo test --manifest-path rust/Cargo.toml --workspace
cargo run --manifest-path rust/Cargo.toml -p monitor-cli -- --samples 5 --interval-ms 1000 --json
```

- 第一条运行速率差分、GPU 映射/夹具、模型与集成不变量测试。NVIDIA 真机用例默认标记忽略，不属于本机通过范围。
- 第二条连续输出 5 份快照 JSON；首份中磁盘/网络速率与进程 CPU 应为 `null`，第二份起有真实值（无对应硬件或权限时仍可为 `null` 并带状态说明）。CLI 同时把采样耗时写到 stderr，便于核对单次耗时。
- 去掉 `--json` 可看人类可读摘要；`--samples 1` 可用于快速冒烟。

## 生成绑定与运行界面

```bash
flutter pub get
flutter_rust_bridge_codegen generate   # 仅在修改 Rust FFI API 后需要；生成文件不手改
flutter analyze
flutter test
flutter run -d linux
```

- 实际 codegen 命令若因 FRB 版本不同而调整，以 `AGENTS.md` 与 `research.md` 中的校准记录为准。
- 当前校准：`flutter_rust_bridge_codegen 2.13.0` 需要 `PATH` 中能找到 `flutter`；`flutter_rust_bridge.yaml` 已设 `type_64bit_int: true`。FFI 的 DTO 位于 `rust/monitor-ffi/src/api/models.rs`，生成目录 `lib/src/rust/**` 不手改。
- 首次 Linux 桌面构建会编译 Rust 与 Flutter 引擎产物，耗时较长；后续增量构建较快。
- Release 构建：

```bash
flutter build linux --release
```

产物位于 `build/linux/x64/release/bundle/`。

## 与系统工具对照（SC-003）

在应用运行时另开终端，使用相同时间窗对照：

```bash
top -b -n 2 -d 1 | grep -E '^%Cpu|^top'
free -b
df -B1 -x squashfs -x tmpfs -x overlay
cat /proc/net/dev
nvidia-smi    # 仅在 NVIDIA 驱动可用的机器上
```

- 内存总量、磁盘容量与 `free`/`df` 的相对误差应小于 1%（注意 `free` 的 used 含缓存，与本应用"已用 = 总量 − 可用"口径不同）。
- CPU 取 10 秒平均总使用率与 `top` 比较，偏差不超过 5 个百分点（在高负载下更容易对齐）。
- 网络取 10 秒平均速率与 `/proc/net/dev` 的累计字节差除以时间比较，偏差不超过 10%。
- GPU 在受支持设备上与 `nvidia-smi` 对照显存总量和使用率方向；本机无可用驱动，只验证不可用原因展示。

## 界面验收清单

| 场景 | 步骤 | 期望 |
|---|---|---|
| 启动与概览（SC-001） | `flutter run -d linux` | 2 秒内进入概览页，主机、CPU、内存、磁盘、GPU、网络卡片与 Top 5 进程显示；无空白卡片 |
| 首次采样（FR-004） | 首次出现概览时观察速率与进程 CPU | 速率显示 `—`，下一次采样后填入；CPU/内存/容量立即可用 |
| 刷新状态（FR-006） | 正常运行时观察状态；可临时阻塞 FFI（仅开发调试）或单元测试模拟失败 | 正常显示“实时”；连续两次失败后出现“数据已过期”并保留旧值；恢复后自动清除 |
| CPU/内存（US2） | 打开两页并与系统工具对照 | 总使用率、逐核、频率、负载、内存/交换与口径说明齐全；切页后历史保留 |
| 磁盘/网络（US3） | 打开两页，制造磁盘读写与网络流量；切换回环/挂载点显示设置 | 容量、速率、逐接口与趋势正确；回环汇总与历史随设置立即重算；默认隐藏伪/重复挂载 |
| 显卡（US4） | 在无可用驱动机器打开显卡页；在有设备机器上逐字段核对 | 无设备时显示 NVIDIA/AMD 两条检测途径的原因；有设备时缺失字段显示 `—`，整卡失败保留旧值并标过期 |
| 进程（US5） | 搜索进程、按各列排序 | 结果与排序正确；CPU 口径说明可见；不存在任何写操作按钮 |
| 设置（US6/SC-007） | 修改主题、间隔、历史窗口、回环、挂载点后重启 | 五项设置保留；间隔与历史窗口立即生效 |
| 响应式（SC-006） | 将窗口调到 900×640 与 1280×820，逐页查看 | 无横向溢出与关键内容截断；<1200 为图标栏、≥1200 为完整侧栏 |
| 离线与权限（SC-008） | 断网并以普通用户运行 5 分钟 | 功能正常，无外部网络请求，无提权提示 |

## 性能与稳定性（SC-005）

- CLI 连续采样的单次耗时应在 100 ms 以内；如超出，按 `contracts/metrics.md` 第 9 节先优化进程刷新频率并记录。
- 桌面端连续运行 30 分钟，记录 RSS 与历史点数：预热后 RSS 增长不超过 20 MiB，历史点数不超过 600。
- 没有条件完成的长时测试必须在 `tasks.md` 对应任务保持未勾选并写明已运行时长与阻塞原因。

## 硬件相关验收（单独任务）

- **NVIDIA 真机**：在有可用 NVIDIA 驱动的机器上启动应用，显卡页应识别设备并显示利用率、显存、温度、功耗、风扇（驱动支持的字段）；运行 `cargo test --manifest-path rust/Cargo.toml -p monitor-core -- --ignored` 执行真机读取测试。本机无可用驱动，此任务保持阻塞。
- **AMD 真机**：在有 AMD GPU 且 `amdgpu` 已加载的 Linux 机器上验证 sysfs 读数与界面；映射逻辑的夹具测试通过不等同于真机验证。本机无 AMD 设备，此任务保持阻塞。

## 常见问题

- **`flutter: command not found`**：工具 shell 未设置 `PATH`，执行前提中的 `export`。
- **`flutter test` 报 `WebSocketException: Invalid WebSocket upgrade request`**：本机 `HTTP_PROXY` 影响了 `flutter_tester` 的回环连接，按前提设置 `NO_PROXY`/`no_proxy` 后重跑。
- **`flutter pub get` 下载失败**：本机代理对 pub.dev 返回 502/超时，按前提设置 `PUB_HOSTED_URL=https://pub.flutter-io.cn`。
- **GPU 页显示驱动不可用**：本机 NVIDIA 驱动不通信或未安装；这是预期降级，不是应用崩溃。不要为验证而安装/修改系统驱动。
- **采样间隔从 0.5 秒改为 5 秒后速率是否会出现 `—`**：不会仅因调大间隔而未知。超长间隔阈值按当前配置间隔的 5 倍计算（5 秒间隔对应 25 秒），下一次正常采样直接按实际间隔计算（见 `contracts/metrics.md` 第 2 节）。
- **FD/端口占用**：应用不监听端口；如遇构建进程残留，先结束 `flutter run` 再重试。

## 实际验证记录（2026-12-18）

- `cargo test --manifest-path rust/Cargo.toml --workspace`：通过（monitor-core 44、monitor-ffi 4、monitor-cli 3）。
- `cargo run --manifest-path rust/Cargo.toml -p monitor-cli -- --samples 5 --interval-ms 1000 --json`：输出 5 份合法 JSON；首份磁盘/网络速率与进程 CPU 为 `null`，第二份起有数值；单次采样耗时 9.4–12.4 ms（<100 ms）。非法参数 `--interval-ms 50` 退出码 2 并打印范围说明。
- `flutter analyze`：`No issues found!`；`flutter test`：76 项全部通过（含 900×640、1280×820 八页无溢出与 1000 宽度图标栏测试）。
- `flutter build linux --debug`：成功生成 `build/linux/x64/debug/bundle/pulse_monitor`。启动后窗口标题“资源监视器”、尺寸 1280×820 已创建，NVIDIA 检测结果为 `driver_unavailable`（`NVIDIA driver is not loaded`），AMD 为 `no_device`。
- 系统工具对照（CLI 第二份快照）：内存总量 33,406,025,728 B 与 `free -b` 完全一致；已用 18,982,334,464 B 与 `free` 的“总量 − 可用”18,987,802,624 B 相差约 0.03%；根分区总量 982,240,026,624 B 与 `df -B1 /` 一致，可用 696,543,092,736 B 与 `df` 的 696,543,080,448 B 相差 <1%（`df` 的 used 含保留块，本应用口径为 总量 − 可用）；CPU 4.23%、负载 1.32。
- 环境限制：当前 X 显示缺少可用 GLX/EGL 上下文（`Failed to create EGL context` / `X_GLXCreateNewContext` 失败），桌面渲染面无法创建，无法完成逐页可视验收、release 启动冒烟与 30 分钟桌面长时运行；这些项在 `tasks.md` 中保持未勾选并注明原因。真实 NVIDIA/AMD 设备验收同样保持阻塞。
