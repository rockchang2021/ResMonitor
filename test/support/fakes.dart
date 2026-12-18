import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:pulse_monitor/data/monitor_repository.dart';
import 'package:pulse_monitor/src/rust/api/models.dart';
import 'package:pulse_monitor/state/monitor_controller.dart';

const int kGiB = 1024 * 1024 * 1024;

SystemInfo buildSystemInfo({
  String hostname = 'test-host',
  String osName = 'Linux',
  String osVersion = 'TestOS 1.0',
  int logicalCores = 8,
}) {
  return SystemInfo(
    hostname: hostname,
    osName: osName,
    osVersion: osVersion,
    kernelVersion: '6.8.0-test',
    physicalCores: 4,
    logicalCores: logicalCores,
    totalMemoryBytes: 16 * kGiB,
  );
}

Snapshot buildSnapshot({
  int monotonicMs = 1000,
  int sampledAtUnixMs = 1734566400000,
  int uptimeSeconds = 90061,
  double? cpuUsage = 25.0,
  List<double>? perCore = const [25.0, 25.0, 25.0, 25.0],
  int? frequencyMhz = 3200,
  double? load1 = 0.5,
  double? load5 = 0.4,
  double? load15 = 0.3,
  int? memTotal = 16 * kGiB,
  int? memUsed = 8 * kGiB,
  int? memAvailable = 8 * kGiB,
  int? swapTotal = 4 * kGiB,
  int? swapUsed = 1 * kGiB,
  List<DiskSnapshot>? disks,
  List<NetworkSnapshot>? networks,
  List<GpuProviderStatus>? gpuProviders,
  List<GpuDeviceSnapshot>? gpuDevices,
  List<ProcessSnapshot>? processes,
}) {
  return Snapshot(
    sampledAtUnixMs: sampledAtUnixMs,
    monotonicMs: monotonicMs,
    uptimeSeconds: uptimeSeconds,
    cpu: CpuSnapshot(
      usagePercent: cpuUsage,
      perCoreUsagePercent: Float64List.fromList(perCore ?? const []),
      frequencyMhz: frequencyMhz,
      loadAvg1: load1,
      loadAvg5: load5,
      loadAvg15: load15,
    ),
    memory: MemorySnapshot(
      totalBytes: memTotal,
      usedBytes: memUsed,
      availableBytes: memAvailable,
      swapTotalBytes: swapTotal,
      swapUsedBytes: swapUsed,
    ),
    disks: disks ?? defaultDisks(),
    networks: networks ?? defaultNetworks(),
    gpus: GpuSection(
      providers: gpuProviders ?? defaultGpuProviders(),
      devices: gpuDevices ?? const [],
    ),
    processes: processes ?? defaultProcesses(),
  );
}

List<DiskSnapshot> defaultDisks() => const [
  DiskSnapshot(
    id: '/dev/sda1|/',
    name: '/dev/sda1',
    mountPoint: '/',
    fileSystem: 'ext4',
    kind: 'SSD',
    isRemovable: false,
    isReadOnly: false,
    isPseudo: false,
    isDuplicate: false,
    totalBytes: 100 * kGiB,
    usedBytes: 40 * kGiB,
    availableBytes: 60 * kGiB,
    readBytesPerSec: 1024,
    writeBytesPerSec: 2048,
  ),
  DiskSnapshot(
    id: 'tmpfs|/run',
    name: 'tmpfs',
    mountPoint: '/run',
    fileSystem: 'tmpfs',
    kind: 'Unknown',
    isRemovable: false,
    isReadOnly: false,
    isPseudo: true,
    isDuplicate: false,
    totalBytes: 1024 * 1024 * 1024,
    usedBytes: 64 * 1024 * 1024,
    availableBytes: 960 * 1024 * 1024,
  ),
  DiskSnapshot(
    id: '/dev/sda1|/mnt/root-copy',
    name: '/dev/sda1',
    mountPoint: '/mnt/root-copy',
    fileSystem: 'ext4',
    kind: 'SSD',
    isRemovable: false,
    isReadOnly: false,
    isPseudo: false,
    isDuplicate: true,
    totalBytes: 100 * kGiB,
    usedBytes: 40 * kGiB,
    availableBytes: 60 * kGiB,
  ),
];

List<NetworkSnapshot> defaultNetworks() => const [
  NetworkSnapshot(
    name: 'eth0',
    isUp: true,
    isLoopback: false,
    macAddress: '00:11:22:33:44:55',
    ipv4Addresses: ['192.168.1.20'],
    ipv6Addresses: ['fe80::1'],
    receivedBytesPerSec: 2048,
    transmittedBytesPerSec: 1024,
    totalReceivedBytes: 10 * 1024 * 1024,
    totalTransmittedBytes: 5 * 1024 * 1024,
  ),
  NetworkSnapshot(
    name: 'lo',
    isUp: null,
    isLoopback: true,
    macAddress: '',
    ipv4Addresses: ['127.0.0.1'],
    ipv6Addresses: ['::1'],
    receivedBytesPerSec: 512,
    transmittedBytesPerSec: 256,
    totalReceivedBytes: 1024 * 1024,
    totalTransmittedBytes: 512 * 1024,
  ),
];

List<GpuProviderStatus> defaultGpuProviders({bool available = false}) => [
  GpuProviderStatus(
    providerId: 'nvidia-nvml',
    displayName: 'NVIDIA（NVML）',
    state: available
        ? GpuProviderState.available
        : GpuProviderState.driverUnavailable,
    detail: available ? null : 'NVIDIA 驱动不可用：NVIDIA driver is not loaded',
  ),
  const GpuProviderStatus(
    providerId: 'amd-sysfs',
    displayName: 'AMD（Linux sysfs）',
    state: GpuProviderState.noDevice,
    detail: '未发现 AMD 显卡（vendor 0x1002）',
  ),
];

List<GpuDeviceSnapshot> defaultGpuDevices() => const [
  GpuDeviceSnapshot(
    id: 'nvidia:GPU-1',
    providerId: 'nvidia-nvml',
    name: 'Test RTX',
    vendor: 'NVIDIA',
    utilizationPercent: 35.0,
    memoryTotalBytes: 8 * kGiB,
    memoryUsedBytes: 2 * kGiB,
    temperatureCelsius: 55.0,
    powerWatts: 120.0,
    powerLimitWatts: 180.0,
    fanPercent: 40.0,
    stale: false,
  ),
];

List<ProcessSnapshot> defaultProcesses() => const [
  ProcessSnapshot(
    pid: 100,
    name: 'alpha',
    cpuPercent: 12.5,
    memoryBytes: 200 * 1024 * 1024,
  ),
  ProcessSnapshot(
    pid: 200,
    name: 'beta',
    cpuPercent: null,
    memoryBytes: 100 * 1024 * 1024,
  ),
  ProcessSnapshot(
    pid: 300,
    name: 'gamma',
    cpuPercent: 3.0,
    memoryBytes: null,
  ),
];

class FakeMonitorRepository implements MonitorRepository {
  FakeMonitorRepository({
    SystemInfo? info,
    Snapshot? snapshot,
    this.onSystemInfo,
    this.onSample,
  }) : info = info ?? buildSystemInfo(),
       snapshot = snapshot ?? buildSnapshot();

  SystemInfo info;
  Snapshot snapshot;
  Future<SystemInfo> Function()? onSystemInfo;
  Future<Snapshot> Function(int sampleIntervalMs)? onSample;
  Object? systemInfoError;
  Object? sampleError;

  int systemInfoCalls = 0;
  int sampleCalls = 0;
  final List<int> requestedIntervals = [];

  @override
  Future<SystemInfo> systemInfo() async {
    systemInfoCalls++;
    if (systemInfoError != null) throw systemInfoError!;
    if (onSystemInfo != null) return onSystemInfo!();
    return info;
  }

  @override
  Future<Snapshot> sampleSnapshot(int sampleIntervalMs) async {
    sampleCalls++;
    requestedIntervals.add(sampleIntervalMs);
    if (sampleError != null) throw sampleError!;
    if (onSample != null) return onSample!(sampleIntervalMs);
    return snapshot;
  }
}

/// 测试用轮询调度器：不创建真实 Timer，由测试显式触发。
class ManualScheduler implements PollScheduler {
  Duration? pendingDelay;
  VoidCallback? callback;
  int scheduleCalls = 0;
  int cancelCalls = 0;
  bool disposed = false;

  bool get hasPending => callback != null;

  @override
  void schedule(Duration delay, VoidCallback callback) {
    pendingDelay = delay;
    this.callback = callback;
    scheduleCalls++;
  }

  @override
  void cancel() {
    cancelCalls++;
    callback = null;
  }

  @override
  void dispose() {
    disposed = true;
    cancel();
  }

  /// 触发当前挂起的轮询，并让微任务跑完。
  Future<void> fire() async {
    final current = callback;
    callback = null;
    current?.call();
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }
}

class SequenceCompleter {
  Completer<Snapshot>? _current;

  Completer<Snapshot> next() {
    final completer = Completer<Snapshot>();
    _current = completer;
    return completer;
  }

  Completer<Snapshot>? get current => _current;
}
