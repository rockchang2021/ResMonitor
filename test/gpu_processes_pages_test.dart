import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulse_monitor/core/strings.dart';
import 'package:pulse_monitor/src/rust/api/models.dart';
import 'package:pulse_monitor/ui/pages/gpu_page.dart';
import 'package:pulse_monitor/ui/pages/processes_page.dart';
import 'package:pulse_monitor/ui/widgets/dashboard_widgets.dart';

import 'support/fakes.dart';
import 'support/harness.dart';

void main() {
  group('显卡页面', () {
    testWidgets('无设备时展示两条检测途径原因且不显示 0 指标图', (tester) async {
      await pumpMonitorApp(
        tester,
        repository: FakeMonitorRepository(),
        home: const GpuPage(),
      );
      expect(find.text('NVIDIA（NVML）'), findsOneWidget);
      expect(find.text('AMD（Linux sysfs）'), findsOneWidget);
      expect(find.text(kGpuProviderDriverUnavailable), findsOneWidget);
      expect(find.text(kGpuProviderNoDevice), findsOneWidget);
      expect(
        find.textContaining('NVIDIA 驱动不可用：NVIDIA driver is not loaded'),
        findsOneWidget,
      );
      expect(find.text(kEmptyGpuTitle), findsOneWidget);
      expect(find.text(kLabelGpuUtilization), findsNothing);
      expect(find.text('0.0%'), findsNothing);
    });

    testWidgets('部分字段缺失显示破折号与说明，stale 保留旧值并提示过期', (tester) async {
      final staleDevice = const GpuDeviceSnapshot(
        id: 'nvidia:GPU-9',
        providerId: 'nvidia-nvml',
        name: 'Stale GPU',
        vendor: 'NVIDIA',
        utilizationPercent: null,
        memoryTotalBytes: null,
        memoryUsedBytes: null,
        temperatureCelsius: 55.0,
        powerWatts: null,
        powerLimitWatts: null,
        fanPercent: null,
        fanRpm: null,
        stale: true,
        note: '本次读取失败，显示上次成功读数',
      );
      final snapshot = buildSnapshot(
        gpuProviders: defaultGpuProviders(available: true),
        gpuDevices: [staleDevice],
      );
      await pumpMonitorApp(
        tester,
        repository: FakeMonitorRepository(snapshot: snapshot),
        home: const GpuPage(),
      );
      expect(find.text(kGpuStaleTag), findsOneWidget);
      expect(find.textContaining('本次读取失败，显示上次成功读数'), findsOneWidget);
      expect(find.text('55.0 °C'), findsOneWidget);
      expect(find.text('—'), findsWidgets);
      expect(find.byTooltip('本次读取失败，显示上次成功读数'), findsWidgets);
    });

    testWidgets('切换设备后历史曲线只含当前设备数据', (tester) async {
      var tick = 0;
      final repository = FakeMonitorRepository(
        onSample: (_) async {
          tick++;
          final baseUtil = tick == 1 ? 35.0 : 50.0;
          final secondUtil = tick == 1 ? 70.0 : 90.0;
          return buildSnapshot(
            monotonicMs: tick * 10000,
            gpuProviders: defaultGpuProviders(available: true),
            gpuDevices: [
              const GpuDeviceSnapshot(
                id: 'nvidia:GPU-A',
                providerId: 'nvidia-nvml',
                name: 'Alpha GPU',
                vendor: 'NVIDIA',
                stale: false,
              ).copyWithRuntime(utilizationPercent: baseUtil),
              const GpuDeviceSnapshot(
                id: 'nvidia:GPU-B',
                providerId: 'nvidia-nvml',
                name: 'Beta GPU',
                vendor: 'NVIDIA',
                stale: false,
              ).copyWithRuntime(utilizationPercent: secondUtil),
            ],
          );
        },
      );

      final app = await pumpMonitorApp(
        tester,
        repository: repository,
        home: const GpuPage(),
      );
      await firePoll(tester, app.scheduler);
      expect(find.text('50.0%'), findsWidgets);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Beta GPU'));
      await tester.pump();
      expect(find.text('90.0%'), findsWidgets);

      final chart = tester.widget<HistoryChart>(find.byType(HistoryChart));
      expect(chart.series, hasLength(1));
      expect(chart.series.first.values, [70.0, 90.0]);
    });
  });

  group('进程页面', () {
    testWidgets('展示总数与口径说明，默认 CPU 降序且 None 在后', (tester) async {
      await pumpMonitorApp(
        tester,
        repository: FakeMonitorRepository(),
        home: const ProcessesPage(),
      );
      expect(find.textContaining('3 $kLabelProcessCount'), findsOneWidget);
      expect(find.text(kLabelProcessCpuNote), findsOneWidget);
      final alphaY = tester.getTopLeft(find.text('alpha')).dy;
      final gammaY = tester.getTopLeft(find.text('gamma')).dy;
      final betaY = tester.getTopLeft(find.text('beta')).dy;
      expect(alphaY, lessThan(gammaY));
      expect(gammaY, lessThan(betaY));
      expect(find.byTooltip(kReasonProcessCpuUnknown), findsWidgets);
      expect(find.byTooltip(kReasonProcessMemoryUnknown), findsWidgets);
    });

    testWidgets('点击表头切换升降序且 None 始终在后', (tester) async {
      await pumpMonitorApp(
        tester,
        repository: FakeMonitorRepository(),
        home: const ProcessesPage(),
      );
      await tester.tap(find.text(kLabelCpuPercent));
      await tester.pump();
      // 升序：gamma(3.0) -> alpha(12.5) -> beta(None)
      expect(
        tester.getTopLeft(find.text('gamma')).dy,
        lessThan(tester.getTopLeft(find.text('alpha')).dy),
      );
      expect(
        tester.getTopLeft(find.text('alpha')).dy,
        lessThan(tester.getTopLeft(find.text('beta')).dy),
      );

      await tester.tap(find.text(kLabelName));
      await tester.pump();
      // 名称升序：alpha -> beta -> gamma
      expect(
        tester.getTopLeft(find.text('alpha')).dy,
        lessThan(tester.getTopLeft(find.text('beta')).dy),
      );
      expect(
        tester.getTopLeft(find.text('beta')).dy,
        lessThan(tester.getTopLeft(find.text('gamma')).dy),
      );

      await tester.tap(find.text(kLabelName));
      await tester.pump();
      expect(
        tester.getTopLeft(find.text('gamma')).dy,
        lessThan(tester.getTopLeft(find.text('alpha')).dy),
      );
    });

    testWidgets('按名称与 PID 搜索，无匹配显示空状态', (tester) async {
      await pumpMonitorApp(
        tester,
        repository: FakeMonitorRepository(),
        home: const ProcessesPage(),
      );
      await tester.enterText(find.byType(TextField), 'GAM');
      await tester.pump();
      expect(find.text('gamma'), findsOneWidget);
      expect(find.text('alpha'), findsNothing);

      await tester.enterText(find.byType(TextField), '20');
      await tester.pump();
      expect(find.text('beta'), findsOneWidget);
      expect(find.text('gamma'), findsNothing);

      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pump();
      expect(find.text(kNoProcessMatchTitle), findsOneWidget);
    });

    testWidgets('空进程列表显示空状态，页面无任何写操作按钮', (tester) async {
      final snapshot = buildSnapshot(processes: const []);
      await pumpMonitorApp(
        tester,
        repository: FakeMonitorRepository(snapshot: snapshot),
        home: const ProcessesPage(),
      );
      expect(find.text(kEmptyProcessesTitle), findsOneWidget);
      expect(find.textContaining('结束'), findsNothing);
      expect(find.textContaining('挂起'), findsNothing);
      expect(find.textContaining('优先级'), findsNothing);
    });
  });
}

extension on GpuDeviceSnapshot {
  GpuDeviceSnapshot copyWithRuntime({double? utilizationPercent}) {
    return GpuDeviceSnapshot(
      id: id,
      providerId: providerId,
      name: name,
      vendor: vendor,
      utilizationPercent: utilizationPercent,
      memoryTotalBytes: memoryTotalBytes,
      memoryUsedBytes: memoryUsedBytes,
      temperatureCelsius: temperatureCelsius,
      powerWatts: powerWatts,
      powerLimitWatts: powerLimitWatts,
      fanPercent: fanPercent,
      fanRpm: fanRpm,
      stale: stale,
      note: note,
    );
  }
}
