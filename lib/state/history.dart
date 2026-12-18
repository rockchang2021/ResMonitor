import '../core/format/formatters.dart';
import '../src/rust/api/models.dart';

/// 一条网络接口的双向速率。
class RatePair {
  const RatePair({this.receivedBytesPerSec, this.transmittedBytesPerSec});

  final double? receivedBytesPerSec;
  final double? transmittedBytesPerSec;
}

/// 磁盘读写速率对（复用 [RatePair] 的字段语义：received=读，transmitted=写）。
typedef DiskRatePair = RatePair;

/// 单张显卡在一个历史点的指标。
class GpuHistoryPoint {
  const GpuHistoryPoint({
    this.utilizationPercent,
    this.memoryPercent,
    this.temperatureCelsius,
    this.powerWatts,
  });

  final double? utilizationPercent;
  final double? memoryPercent;
  final double? temperatureCelsius;
  final double? powerWatts;
}

/// 图表所需的最小历史样本。
class HistorySample {
  const HistorySample({
    required this.monotonicMs,
    this.cpuPercent,
    this.memoryPercent,
    this.networks = const {},
    this.loopbackNetworks = const {},
    this.diskIo = const {},
    this.gpus = const {},
  });

  final int monotonicMs;
  final double? cpuPercent;
  final double? memoryPercent;
  final Map<String, RatePair> networks;
  final Set<String> loopbackNetworks;
  final Map<String, DiskRatePair> diskIo;
  final Map<String, GpuHistoryPoint> gpus;

  factory HistorySample.fromSnapshot(Snapshot snapshot) {
    final networks = <String, RatePair>{};
    final loopbacks = <String>{};
    for (final network in snapshot.networks) {
      networks[network.name] = RatePair(
        receivedBytesPerSec: network.receivedBytesPerSec,
        transmittedBytesPerSec: network.transmittedBytesPerSec,
      );
      if (network.isLoopback) loopbacks.add(network.name);
    }
    final diskIo = <String, DiskRatePair>{};
    for (final disk in snapshot.disks) {
      diskIo[disk.id] = DiskRatePair(
        receivedBytesPerSec: disk.readBytesPerSec,
        transmittedBytesPerSec: disk.writeBytesPerSec,
      );
    }
    final gpus = <String, GpuHistoryPoint>{};
    for (final gpu in snapshot.gpus.devices) {
      gpus[gpu.id] = GpuHistoryPoint(
        utilizationPercent: gpu.utilizationPercent,
        memoryPercent: percentOf(gpu.memoryUsedBytes, gpu.memoryTotalBytes),
        temperatureCelsius: gpu.temperatureCelsius,
        powerWatts: gpu.powerWatts,
      );
    }
    return HistorySample(
      monotonicMs: snapshot.monotonicMs,
      cpuPercent: snapshot.cpu.usagePercent,
      memoryPercent: percentOf(
        snapshot.memory.usedBytes,
        snapshot.memory.totalBytes,
      ),
      networks: networks,
      loopbackNetworks: loopbacks,
      diskIo: diskIo,
      gpus: gpus,
    );
  }

  /// 按当前回环过滤口径重算汇总速率；无任何非空值时为 `null`。
  double? networkTotal({required bool down, required bool includeLoopback}) {
    double? total;
    networks.forEach((name, pair) {
      if (!includeLoopback && loopbackNetworks.contains(name)) return;
      final value = down
          ? pair.receivedBytesPerSec
          : pair.transmittedBytesPerSec;
      if (value == null || !value.isFinite) return;
      total = (total ?? 0.0) + value;
    });
    return total;
  }
}

/// 内存历史缓冲：按时窗裁剪、硬上限 600 点、丢弃重复/倒退时间戳。
class HistoryBuffer {
  static const int hardCap = 600;

  final List<HistorySample> _samples = [];

  List<HistorySample> get samples => List.unmodifiable(_samples);

  int get length => _samples.length;

  bool get isEmpty => _samples.isEmpty;

  /// 追加一个样本；`monotonicMs` 非递增时丢弃并返回 `false`。
  bool add(HistorySample sample, {required int windowSeconds}) {
    if (_samples.isNotEmpty &&
        sample.monotonicMs <= _samples.last.monotonicMs) {
      return false;
    }
    _samples.add(sample);
    _enforceLimits(windowSeconds);
    return true;
  }

  /// 窗口缩小后立即裁剪。
  void trim(int windowSeconds) {
    _enforceLimits(windowSeconds);
  }

  void clear() {
    _samples.clear();
  }

  void _enforceLimits(int windowSeconds) {
    if (_samples.isNotEmpty) {
      final windowMs = (windowSeconds < 1 ? 1 : windowSeconds) * 1000;
      final cutoff = _samples.last.monotonicMs - windowMs;
      _samples.removeWhere((sample) => sample.monotonicMs < cutoff);
    }
    while (_samples.length > hardCap) {
      _samples.removeAt(0);
    }
  }

  List<HistorySample> points({required int windowSeconds, int? nowMonotonicMs}) {
    if (_samples.isEmpty) return const [];
    final now = nowMonotonicMs ?? _samples.last.monotonicMs;
    final cutoff = now - (windowSeconds < 1 ? 1 : windowSeconds) * 1000;
    return _samples
        .where(
          (sample) =>
              sample.monotonicMs >= cutoff && sample.monotonicMs <= now,
        )
        .toList(growable: false);
  }
}
