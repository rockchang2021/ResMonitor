import 'package:flutter_test/flutter_test.dart';
import 'package:pulse_monitor/data/monitor_repository.dart';

import 'support/fakes.dart';

void main() {
  test('FakeMonitorRepository 可按序返回快照或抛出异常', () async {
    final repository = FakeMonitorRepository();
    expect((await repository.systemInfo()).hostname, 'test-host');
    expect(repository.systemInfoCalls, 1);

    final first = await repository.sampleSnapshot(1000);
    expect(first.monotonicMs, 1000);
    expect(repository.requestedIntervals, [1000]);

    repository.sampleError = const MonitorRepositoryException('采集失败');
    await expectLater(
      repository.sampleSnapshot(500),
      throwsA(isA<MonitorRepositoryException>()),
    );
    expect(repository.requestedIntervals, [1000, 500]);
  });

  test('桥接异常映射为可读的 MonitorRepositoryException', () {
    final mapped = mapBridgeError(Exception(' 采样间隔 50 ms 超出允许范围 '));
    expect(mapped, isA<MonitorRepositoryException>());
    expect(mapped.message, '采样间隔 50 ms 超出允许范围');

    final empty = mapBridgeError(StateError(''));
    expect(empty.message, isNotEmpty);
  });
}
