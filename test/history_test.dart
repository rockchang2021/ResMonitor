import 'package:flutter_test/flutter_test.dart';
import 'package:pulse_monitor/state/history.dart';
import 'package:pulse_monitor/src/rust/api/models.dart';

import 'support/fakes.dart';

HistorySample sampleAt(
  int monotonicMs, {
  double? cpu = 10,
  double? netRx = 100,
  double? netTx = 50,
  double? loRx = 10,
  double? loTx = 5,
  double? gpuUtil = 20,
}) {
  return HistorySample(
    monotonicMs: monotonicMs,
    cpuPercent: cpu,
    memoryPercent: 50,
    networks: {
      'eth0': RatePair(
        receivedBytesPerSec: netRx,
        transmittedBytesPerSec: netTx,
      ),
      'lo': RatePair(
        receivedBytesPerSec: loRx,
        transmittedBytesPerSec: loTx,
      ),
    },
    loopbackNetworks: {'lo'},
    diskIo: const {
      '/dev/sda1|/': RatePair(
        receivedBytesPerSec: 1024,
        transmittedBytesPerSec: 2048,
      ),
    },
    gpus: {
      'nvidia:GPU-1': GpuHistoryPoint(
        utilizationPercent: gpuUtil,
        memoryPercent: 25,
      ),
    },
  );
}

void main() {
  group('HistoryBuffer', () {
    test('追加按单调时间，重复与倒退被丢弃', () {
      final buffer = HistoryBuffer();
      expect(buffer.add(sampleAt(1000), windowSeconds: 60), isTrue);
      expect(buffer.add(sampleAt(1000), windowSeconds: 60), isFalse);
      expect(buffer.add(sampleAt(900), windowSeconds: 60), isFalse);
      expect(buffer.add(sampleAt(2000), windowSeconds: 60), isTrue);
      expect(buffer.samples.map((s) => s.monotonicMs), [1000, 2000]);
    });

    test('按时窗裁剪且窗口缩小立即生效', () {
      final buffer = HistoryBuffer();
      for (var t = 0; t <= 61000; t += 1000) {
        buffer.add(sampleAt(t), windowSeconds: 60);
      }
      // 61s 时保留 1s..61s 共 61 个点
      expect(buffer.samples.first.monotonicMs, 1000);
      expect(buffer.samples.last.monotonicMs, 61000);

      buffer.trim(60);
      expect(buffer.samples.length, 61);

      // 再添加更晚样本，旧点被裁掉
      buffer.add(sampleAt(70000), windowSeconds: 60);
      expect(buffer.samples.first.monotonicMs, 10000);
      expect(buffer.samples.last.monotonicMs, 70000);
    });

    test('超过窗口的点在追加时被裁剪', () {
      final buffer = HistoryBuffer();
      buffer.add(sampleAt(0), windowSeconds: 60);
      buffer.add(sampleAt(61000), windowSeconds: 60);
      expect(buffer.samples.map((s) => s.monotonicMs), [61000]);
    });

    test('硬上限 600 点', () {
      final buffer = HistoryBuffer();
      for (var i = 0; i < 700; i++) {
        buffer.add(sampleAt(i * 100), windowSeconds: 300);
      }
      expect(buffer.samples.length, 600);
      expect(buffer.samples.first.monotonicMs, 100 * 100);
      expect(buffer.samples.last.monotonicMs, 699 * 100);
    });

    test('points 按时间窗口与当前时间过滤', () {
      final buffer = HistoryBuffer();
      buffer.add(sampleAt(1000), windowSeconds: 60);
      buffer.add(sampleAt(5000), windowSeconds: 60);
      buffer.add(sampleAt(70000), windowSeconds: 300);
      final points = buffer.points(windowSeconds: 60);
      expect(points.map((s) => s.monotonicMs), [70000]);
      final wide = buffer.points(windowSeconds: 300);
      expect(wide.map((s) => s.monotonicMs), [1000, 5000, 70000]);
      final narrowedNow = buffer.points(windowSeconds: 60, nowMonotonicMs: 15000);
      expect(narrowedNow.map((s) => s.monotonicMs), [1000, 5000]);
    });
  });

  group('HistorySample 派生', () {
    test('fromSnapshot 保留逐接口速率、回环标记、磁盘与 GPU', () {
      final snapshot = buildSnapshot(
        monotonicMs: 5000,
        gpuProviders: defaultGpuProviders(available: true),
        gpuDevices: defaultGpuDevices(),
      );
      final sample = HistorySample.fromSnapshot(snapshot);
      expect(sample.monotonicMs, 5000);
      expect(sample.cpuPercent, 25.0);
      expect(sample.memoryPercent, 50.0);
      expect(sample.networks.keys, containsAll(['eth0', 'lo']));
      expect(sample.loopbackNetworks, {'lo'});
      expect(sample.diskIo['/dev/sda1|/']?.receivedBytesPerSec, 1024);
      expect(sample.diskIo['/dev/sda1|/']?.transmittedBytesPerSec, 2048);
      expect(sample.gpus['nvidia:GPU-1']?.utilizationPercent, 35.0);
      expect(sample.gpus['nvidia:GPU-1']?.memoryPercent, 25.0);
    });

    test('网络汇总按回环设置重算，忽略 null 但计入 0', () {
      final sample = sampleAt(1000, netRx: 100, netTx: 50, loRx: 10, loTx: 5);
      expect(
        sample.networkTotal(down: true, includeLoopback: false),
        100,
      );
      expect(
        sample.networkTotal(down: false, includeLoopback: false),
        50,
      );
      expect(
        sample.networkTotal(down: true, includeLoopback: true),
        110,
      );
      expect(
        sample.networkTotal(down: false, includeLoopback: true),
        55,
      );

      final none = sampleAt(2000, netRx: null, netTx: null, loRx: null, loTx: 0);
      expect(none.networkTotal(down: true, includeLoopback: true), isNull);
      expect(none.networkTotal(down: false, includeLoopback: true), 0);
      expect(none.networkTotal(down: false, includeLoopback: false), isNull);
    });

    test('GPU 历史按设备过滤且允许缺失指标', () {
      final sample = HistorySample.fromSnapshot(
        buildSnapshot(
          gpuProviders: defaultGpuProviders(available: true),
          gpuDevices: [
            ...defaultGpuDevices(),
            const GpuDeviceSnapshot(
              id: 'amd:0000:03:00.0',
              providerId: 'amd-sysfs',
              name: 'RX Test',
              vendor: 'AMD',
              stale: false,
            ),
          ],
        ),
      );
      expect(sample.gpus['nvidia:GPU-1']?.utilizationPercent, 35.0);
      expect(sample.gpus['amd:0000:03:00.0']?.utilizationPercent, isNull);
      expect(sample.gpus['amd:0000:03:00.0']?.memoryPercent, isNull);
    });
  });
}
