import 'package:pulse_monitor/src/rust/api/monitor.dart' as rust;
import 'package:pulse_monitor/src/rust/api/models.dart';

/// 桥接调用失败时抛出的可读异常。
class MonitorRepositoryException implements Exception {
  const MonitorRepositoryException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 上层只依赖这两个查询；测试用 Fake 替换。
abstract class MonitorRepository {
  Future<SystemInfo> systemInfo();

  Future<Snapshot> sampleSnapshot(int sampleIntervalMs);
}

/// 将底层任意异常映射为 [MonitorRepositoryException]。
MonitorRepositoryException mapBridgeError(Object error) {
  final raw = error.toString().replaceFirst(RegExp(r'^Exception:\s*'), '').trim();
  final message = raw.isEmpty ? '桥接调用失败（无错误详情）' : raw;
  return MonitorRepositoryException(message);
}

class FrbMonitorRepository implements MonitorRepository {
  const FrbMonitorRepository();

  @override
  Future<SystemInfo> systemInfo() async {
    try {
      return await rust.systemInfo();
    } catch (error) {
      throw mapBridgeError(error);
    }
  }

  @override
  Future<Snapshot> sampleSnapshot(int sampleIntervalMs) async {
    try {
      return await rust.sampleSnapshot(sampleIntervalMs: sampleIntervalMs);
    } catch (error) {
      throw mapBridgeError(error);
    }
  }
}
