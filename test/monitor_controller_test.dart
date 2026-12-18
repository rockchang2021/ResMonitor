import 'package:flutter_test/flutter_test.dart';
import 'package:pulse_monitor/data/monitor_repository.dart';
import 'package:pulse_monitor/state/monitor_controller.dart';

import 'support/fakes.dart';

MonitorController buildController({
  required FakeMonitorRepository repository,
  required ManualScheduler scheduler,
  int intervalMs = 1000,
  int windowSeconds = 60,
}) {
  return MonitorController(
    repository: repository,
    scheduler: scheduler,
    initialIntervalMs: intervalMs,
    historyWindowSeconds: windowSeconds,
  );
}

Future<void> pump() async {
  for (var i = 0; i < 6; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  group('MonitorController', () {
    test('首份加载：loading -> live，写入历史与 systemInfo', () async {
      final repo = FakeMonitorRepository();
      final scheduler = ManualScheduler();
      final controller = buildController(repository: repo, scheduler: scheduler);
      addTearDown(controller.dispose);

      expect(controller.state.status, MonitorStatus.loading);
      controller.start();
      await pump();

      expect(controller.state.status, MonitorStatus.live);
      expect(controller.state.snapshot, isNotNull);
      expect(controller.state.systemInfo?.hostname, 'test-host');
      expect(controller.state.successCount, 1);
      expect(controller.state.history, hasLength(1));
      expect(controller.state.consecutiveFailures, 0);
      expect(scheduler.hasPending, isTrue);
      expect(scheduler.pendingDelay, const Duration(milliseconds: 1000));
    });

    test('轮询串行不重叠：前一次未完成不发起下一次', () async {
      final completer = SequenceCompleter();
      final repo = FakeMonitorRepository(
        onSample: (_) => (completer.next()).future,
      );
      final scheduler = ManualScheduler();
      final controller = buildController(repository: repo, scheduler: scheduler);
      addTearDown(controller.dispose);

      controller.start();
      await pump();
      expect(repo.sampleCalls, 1);
      expect(scheduler.hasPending, isFalse);

      // 在途时重试只登记，不并发发起
      controller.retry();
      await pump();
      expect(repo.sampleCalls, 1);

      completer.current!.complete(buildSnapshot(monotonicMs: 1000));
      await pump();
      // 完成后补一次重试采样
      expect(repo.sampleCalls, 2);
      expect(scheduler.hasPending, isFalse);

      completer.current!.complete(buildSnapshot(monotonicMs: 2000));
      await pump();
      expect(scheduler.hasPending, isTrue);
      expect(controller.state.snapshot?.monotonicMs, 2000);
    });

    test('切换采样间隔重排下一次轮询', () async {
      final repo = FakeMonitorRepository();
      final scheduler = ManualScheduler();
      final controller = buildController(repository: repo, scheduler: scheduler);
      addTearDown(controller.dispose);

      controller.start();
      await pump();
      expect(scheduler.pendingDelay, const Duration(milliseconds: 1000));

      controller.updateSettings(sampleIntervalMs: 2000, historyWindowSeconds: 60);
      expect(scheduler.pendingDelay, const Duration(milliseconds: 2000));
      expect(scheduler.hasPending, isTrue);

      await scheduler.fire();
      expect(repo.requestedIntervals.last, 2000);
      expect(controller.state.snapshot, isNotNull);
    });

    test('在途时切换间隔，下一次按新间隔安排', () async {
      final completer = SequenceCompleter();
      final repo = FakeMonitorRepository(
        onSample: (_) => completer.next().future,
      );
      final scheduler = ManualScheduler();
      final controller = buildController(repository: repo, scheduler: scheduler);
      addTearDown(controller.dispose);

      controller.start();
      await pump();
      controller.updateSettings(sampleIntervalMs: 5000, historyWindowSeconds: 60);
      expect(scheduler.hasPending, isFalse);
      completer.current!.complete(buildSnapshot(monotonicMs: 1000));
      await pump();
      expect(scheduler.pendingDelay, const Duration(milliseconds: 5000));
    });

    test('失败一次保持 live，连续两次转 stale 并保留快照与历史', () async {
      var shouldFail = false;
      var tick = 0;
      final repo = FakeMonitorRepository(
        onSample: (_) async {
          if (shouldFail) throw const MonitorRepositoryException('采样失败');
          tick++;
          return buildSnapshot(monotonicMs: tick * 1000);
        },
      );
      final scheduler = ManualScheduler();
      final controller = buildController(repository: repo, scheduler: scheduler);
      addTearDown(controller.dispose);

      controller.start();
      await pump();
      final firstSnapshot = controller.state.snapshot;
      expect(controller.state.status, MonitorStatus.live);

      shouldFail = true;
      await scheduler.fire();
      expect(controller.state.status, MonitorStatus.live);
      expect(controller.state.consecutiveFailures, 1);
      expect(controller.state.lastError, '采样失败');
      expect(controller.state.snapshot, same(firstSnapshot));
      expect(controller.state.history, hasLength(1));

      await scheduler.fire();
      expect(controller.state.status, MonitorStatus.stale);
      expect(controller.state.consecutiveFailures, 2);
      expect(controller.state.snapshot, same(firstSnapshot));
      expect(controller.state.history, hasLength(1));

      shouldFail = false;
      await scheduler.fire();
      expect(controller.state.status, MonitorStatus.live);
      expect(controller.state.consecutiveFailures, 0);
      expect(controller.state.lastError, isNull);
      expect(controller.state.history, hasLength(2));
    });

    test('无快照时失败两次进入 error，之后成功恢复 live', () async {
      var shouldFail = true;
      final repo = FakeMonitorRepository(
        onSample: (_) async {
          if (shouldFail) throw const MonitorRepositoryException('引擎初始化失败');
          return buildSnapshot();
        },
      );
      final scheduler = ManualScheduler();
      final controller = buildController(repository: repo, scheduler: scheduler);
      addTearDown(controller.dispose);

      controller.start();
      await pump();
      expect(controller.state.status, MonitorStatus.loading);
      expect(controller.state.consecutiveFailures, 1);
      expect(controller.state.snapshot, isNull);

      await scheduler.fire();
      expect(controller.state.status, MonitorStatus.error);
      expect(controller.state.lastError, '引擎初始化失败');
      expect(controller.state.snapshot, isNull);

      shouldFail = false;
      await scheduler.fire();
      expect(controller.state.status, MonitorStatus.live);
      expect(controller.state.snapshot, isNotNull);
    });

    test('retry 立即采样而不等待定时器', () async {
      var tick = 0;
      final repo = FakeMonitorRepository(
        onSample: (_) async {
          tick++;
          return buildSnapshot(monotonicMs: tick * 1000);
        },
      );
      final scheduler = ManualScheduler();
      final controller = buildController(repository: repo, scheduler: scheduler);
      addTearDown(controller.dispose);

      controller.start();
      await pump();
      expect(repo.sampleCalls, 1);
      controller.retry();
      await pump();
      expect(repo.sampleCalls, 2);
      expect(controller.state.history, hasLength(2));
      expect(scheduler.hasPending, isTrue);
    });

    test('销毁后取消定时器并忽略迟到结果', () async {
      final completer = SequenceCompleter();
      final repo = FakeMonitorRepository(
        onSample: (_) => completer.next().future,
      );
      final scheduler = ManualScheduler();
      final controller = buildController(repository: repo, scheduler: scheduler);

      controller.start();
      await pump();
      expect(repo.sampleCalls, 1);
      controller.dispose();
      completer.current!.complete(buildSnapshot());
      await pump();
      expect(controller.state.snapshot, isNull);
      expect(controller.state.status, MonitorStatus.loading);
      expect(scheduler.hasPending, isFalse);
    });

    test('历史窗口缩小立即裁剪', () async {
      var ticks = 0;
      final repo = FakeMonitorRepository(
        onSample: (_) async {
          ticks++;
          final time = ticks * 10000;
          return buildSnapshot(
            monotonicMs: time,
            disks: const [],
            networks: const [],
            processes: const [],
          );
        },
      );
      final scheduler = ManualScheduler();
      final controller = buildController(repository: repo, scheduler: scheduler);
      addTearDown(controller.dispose);

      controller.start();
      await pump();
      for (var i = 0; i < 6; i++) {
        await scheduler.fire();
      }
      // 时间点 10s..70s 共 7 个，窗口 60s 全部保留
      expect(controller.state.history, hasLength(7));

      controller.updateSettings(sampleIntervalMs: 1000, historyWindowSeconds: 30);
      // 最新 70s，cutoff = 70s - 30s = 40s，保留 40s..70s
      expect(controller.state.history.map((s) => s.monotonicMs), [40000, 50000, 60000, 70000]);
    });
  });
}
