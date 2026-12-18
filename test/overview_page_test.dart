import 'package:flutter_test/flutter_test.dart';
import 'package:pulse_monitor/data/monitor_repository.dart';
import 'package:pulse_monitor/core/strings.dart';
import 'package:pulse_monitor/src/rust/api/models.dart';

import 'support/fakes.dart';
import 'support/harness.dart';

void main() {
  testWidgets('概览展示主机、资源卡片、不可用 GPU 原因与 Top 5 排序', (tester) async {
    final repository = FakeMonitorRepository();
    await pumpMonitorApp(tester, repository: repository);

    expect(find.text('test-host'), findsOneWidget);
    expect(find.text('TestOS 1.0'), findsOneWidget);
    expect(find.text('25.0%'), findsWidgets);
    expect(find.textContaining('8.0 GiB / 16.0 GiB'), findsOneWidget);
    expect(find.textContaining('40.0%'), findsWidgets);
    expect(find.textContaining('/ · 40.0 GiB'), findsOneWidget);
    expect(find.textContaining(kOverviewGpuNoData), findsWidgets);
    expect(
      find.textContaining('NVIDIA 驱动不可用：NVIDIA driver is not loaded'),
      findsOneWidget,
    );
    expect(find.textContaining('2.0 KiB/s'), findsWidgets);
    expect(find.textContaining('1.0 KiB/s'), findsWidgets);

    // Top 5：alpha(12.5) -> gamma(3.0) -> beta(—)
    final alphaY = tester.getTopLeft(find.text('alpha')).dy;
    final gammaY = tester.getTopLeft(find.text('gamma')).dy;
    final betaY = tester.getTopLeft(find.text('beta')).dy;
    expect(alphaY, lessThan(gammaY));
    expect(gammaY, lessThan(betaY));
    expect(find.text(kLabelTopProcesses), findsOneWidget);
  });

  testWidgets('首份加载显示加载提示；无快照失败两次显示错误并可重试', (tester) async {
    final repository = FakeMonitorRepository()
      ..sampleError = const MonitorRepositoryException('引擎初始化失败');
    final app = await pumpMonitorApp(
      tester,
      repository: repository,
      settleInitial: false,
    );
    await tester.pump();
    // 首次失败仍为 loading（失败不足两次）
    expect(find.text(kLoadingFirstSample), findsOneWidget);

    await settle(tester);
    expect(find.text(kLoadingFirstSample), findsOneWidget);

    repository.sampleError = const MonitorRepositoryException('引擎初始化失败');
    await firePoll(tester, app.scheduler);
    expect(find.text(kErrorBannerTitle), findsWidgets);
    expect(find.text('引擎初始化失败'), findsOneWidget);
    expect(find.text(kRetry), findsOneWidget);
  });

  testWidgets('过期时保留数值并显示横幅，恢复后清除', (tester) async {
    final repository = FakeMonitorRepository();
    final app = await pumpMonitorApp(tester, repository: repository);
    expect(find.text(kStatusLive), findsWidgets);
    expect(find.text('25.0%'), findsWidgets);

    repository.sampleError = const MonitorRepositoryException('采集超时');
    await firePoll(tester, app.scheduler);
    expect(find.text(kStaleBannerTitle), findsNothing);

    await firePoll(tester, app.scheduler);
    expect(find.text(kStaleBannerTitle), findsWidgets);
    expect(find.textContaining('采集超时'), findsOneWidget);
    expect(find.text(kRetry), findsOneWidget);
    // 过期保留旧值
    expect(find.text('25.0%'), findsWidgets);

    repository.sampleError = null;
    await tester.tap(find.text(kRetry));
    await settle(tester);
    expect(find.text(kStaleBannerTitle), findsNothing);
    expect(find.text(kStatusLive), findsWidgets);
  });

  testWidgets('无 GPU 时历史趋势不出现显存选项', (tester) async {
    await pumpMonitorApp(tester, repository: FakeMonitorRepository());
    expect(find.text(kOverviewTrendVram), findsNothing);
    expect(find.text(kOverviewTrendCpu), findsWidgets);
  });

  testWidgets('快照含 GPU 设备时显示设备利用率与显存', (tester) async {
    final repository = FakeMonitorRepository(
      snapshot: buildSnapshot(
        gpuProviders: defaultGpuProviders(available: true),
        gpuDevices: defaultGpuDevices(),
      ),
    );
    await pumpMonitorApp(tester, repository: repository);
    expect(find.textContaining('Test RTX'), findsOneWidget);
    expect(find.textContaining('显存 25.0%'), findsOneWidget);
    expect(find.text(kOverviewTrendVram), findsOneWidget);
  });

  testWidgets('速率未知时显示破折号与原因', (tester) async {
    final snapshot = buildSnapshot(
      disks: [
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
        ),
      ],
      networks: const [
        NetworkSnapshot(
          name: 'eth0',
          isUp: true,
          isLoopback: false,
          macAddress: '',
          ipv4Addresses: [],
          ipv6Addresses: [],
          totalReceivedBytes: 0,
          totalTransmittedBytes: 0,
        ),
      ],
    );
    await pumpMonitorApp(
      tester,
      repository: FakeMonitorRepository(snapshot: snapshot),
    );
    expect(find.byTooltip(kReasonWaitingNextSample), findsWidgets);
  });
}
