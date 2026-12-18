import '../core/format/formatters.dart';
import '../core/strings.dart';
import '../src/rust/api/models.dart';

List<DiskSnapshot> visibleDisks(Snapshot snapshot, {required bool showAllMounts}) {
  if (showAllMounts) return snapshot.disks;
  return snapshot.disks
      .where((disk) => !disk.isPseudo && !disk.isDuplicate)
      .toList(growable: false);
}

({double? down, double? up}) networkTotals(
  Snapshot snapshot, {
  required bool includeLoopback,
}) {
  double? down;
  double? up;
  for (final network in snapshot.networks) {
    if (!includeLoopback && network.isLoopback) continue;
    final rx = network.receivedBytesPerSec;
    if (rx != null && rx.isFinite) down = (down ?? 0.0) + rx;
    final tx = network.transmittedBytesPerSec;
    if (tx != null && tx.isFinite) up = (up ?? 0.0) + tx;
  }
  return (down: down, up: up);
}

GpuDeviceSnapshot? primaryGpu(List<GpuDeviceSnapshot> devices) {
  if (devices.isEmpty) return null;
  for (final device in devices) {
    if (!device.stale) return device;
  }
  return devices.first;
}

String providerStateLabel(GpuProviderState state) {
  return switch (state) {
    GpuProviderState.available => kGpuProviderAvailable,
    GpuProviderState.noDevice => kGpuProviderNoDevice,
    GpuProviderState.driverUnavailable => kGpuProviderDriverUnavailable,
    GpuProviderState.permissionDenied => kGpuProviderPermissionDenied,
    GpuProviderState.unsupported => kGpuProviderUnsupported,
    GpuProviderState.error => kGpuProviderError,
  };
}

String hostSystemLabel(SystemInfo? info) {
  if (info == null) return kUnknownSystem;
  if (info.osVersion.isNotEmpty) return info.osVersion;
  if (info.osName.isNotEmpty) return info.osName;
  return kUnknownSystem;
}

String hostNameLabel(SystemInfo? info) {
  if (info == null || info.hostname.isEmpty) return kUnknownHost;
  return info.hostname;
}

double? diskUsagePercent(DiskSnapshot disk) {
  return percentOf(disk.usedBytes, disk.totalBytes);
}

double? gpuMemoryPercent(GpuDeviceSnapshot device) {
  return percentOf(device.memoryUsedBytes, device.memoryTotalBytes);
}

String gpuNameLabel(GpuDeviceSnapshot device) {
  return device.name.trim().isEmpty ? kUnknownDevice : device.name;
}

String gpuUnknownReason(GpuDeviceSnapshot device) {
  final note = device.note;
  if (note != null && note.isNotEmpty) return note;
  return kReasonGpuFieldUnknown;
}

String processNameLabel(ProcessSnapshot process) {
  return process.name.isEmpty ? kUnknownDevice : process.name;
}

int compareProcessCpuDesc(ProcessSnapshot a, ProcessSnapshot b) {
  final aCpu = a.cpuPercent;
  final bCpu = b.cpuPercent;
  if (aCpu != null && bCpu != null) {
    final cmp = bCpu.compareTo(aCpu);
    if (cmp != 0) return cmp;
  } else if (aCpu != null) {
    return -1;
  } else if (bCpu != null) {
    return 1;
  }
  final aMem = a.memoryBytes;
  final bMem = b.memoryBytes;
  if (aMem != null && bMem != null) {
    final cmp = bMem.compareTo(aMem);
    if (cmp != 0) return cmp;
  } else if (aMem != null) {
    return -1;
  } else if (bMem != null) {
    return 1;
  }
  return a.pid.compareTo(b.pid);
}

List<ProcessSnapshot> topProcesses(
  List<ProcessSnapshot> processes, {
  int limit = 5,
}) {
  final sorted = [...processes]..sort(compareProcessCpuDesc);
  return sorted.take(limit).toList(growable: false);
}
