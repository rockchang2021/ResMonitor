import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulse_monitor/core/strings.dart';
import 'package:pulse_monitor/state/settings.dart';
import 'package:pulse_monitor/ui/pages/cpu_page.dart';
import 'package:pulse_monitor/ui/pages/disk_page.dart';
import 'package:pulse_monitor/ui/pages/gpu_page.dart';
import 'package:pulse_monitor/ui/pages/memory_page.dart';
import 'package:pulse_monitor/ui/pages/network_page.dart';
import 'package:pulse_monitor/ui/pages/overview_page.dart';
import 'package:pulse_monitor/ui/pages/processes_page.dart';
import 'package:pulse_monitor/ui/pages/settings_page.dart';
import 'package:pulse_monitor/src/rust/api/models.dart';

import 'support/fakes.dart';
import 'support/harness.dart';

void main() {
  testWidgets('设置页五项修改即时生效并写入存储，重建后恢复', (tester) async {
    final store = InMemorySettingsStore();
    await pumpMonitorApp(
      tester,
      repository: FakeMonitorRepository(),
      store: store,
    );
    await tester.tap(find.byKey(const Key('nav-settings')));
    await settle(tester);
    expect(find.byType(SettingsPage), findsOneWidget);

    await tester.tap(find.text(kThemeDark));
    await settle(tester);
    await tester.tap(find.text('2 秒'));
    await settle(tester);
    await tester.tap(find.text('5 分钟'));
    await settle(tester);
    await tester.tap(find.text(kSettingsIncludeLoopback));
    await settle(tester);
    await tester.tap(find.text(kSettingsShowAllMounts));
    await settle(tester);

    final expected = MonitorSettings.defaults.copyWith(
      themePreference: ThemePreference.dark,
      sampleIntervalMs: 2000,
      historyWindowSeconds: 300,
      includeLoopbackInTotals: true,
      showAllMounts: true,
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(SettingsPage)),
    );
    expect(container.read(settingsControllerProvider).settings, expected);
    expect(await store.load(), expected);

    // 主题即时应用
    final appWidget = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(appWidget.themeMode, ThemeMode.dark);

    // 模拟重启：新应用实例读取同一存储
    final loaded = await store.load();
    await tester.pumpWidget(const SizedBox.shrink());
    await pumpMonitorApp(
      tester,
      repository: FakeMonitorRepository(),
      settings: loaded,
      store: store,
    );
    await tester.tap(find.byKey(const Key('nav-settings')));
    await settle(tester);
    final chips = tester
        .widgetList<ChoiceChip>(find.byType(ChoiceChip))
        .where((chip) => chip.selected)
        .map((chip) => (chip.label as Text).data)
        .toList();
    expect(chips, containsAll([kThemeDark, '2 秒', '5 分钟']));
    final container2 = ProviderScope.containerOf(
      tester.element(find.byType(SettingsPage)),
    );
    expect(container2.read(settingsControllerProvider).settings, expected);
  });

  testWidgets('存储写入失败保留会话值并显示非阻塞提示', (tester) async {
    final store = InMemorySettingsStore()..failWrites = true;
    await pumpMonitorApp(
      tester,
      repository: FakeMonitorRepository(),
      home: const SettingsPage(),
      store: store,
    );
    await tester.tap(find.text(kThemeLight));
    await settle(tester);
    expect(find.textContaining(kSettingsSaveFailed), findsWidgets);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(SettingsPage)),
    );
    expect(
      container.read(settingsControllerProvider).settings.themePreference,
      ThemePreference.light,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('900x640 与 1280x820 渲染八个页面无溢出', (tester) async {
    final richSnapshot = buildSnapshot(
      disks: [
        ...defaultDisks(),
        const DiskSnapshot(
          id: 'very-long-device-name|/mnt/a-very-long-mount-point-for-testing-overflow',
          name: 'very-long-device-name',
          mountPoint: '/mnt/a-very-long-mount-point-for-testing-overflow',
          fileSystem: 'ext4',
          kind: 'SSD',
          isRemovable: true,
          isReadOnly: true,
          isPseudo: false,
          isDuplicate: false,
          totalBytes: 2 * kGiB,
          usedBytes: 1 * kGiB,
          availableBytes: 1 * kGiB,
          readBytesPerSec: 1024,
          writeBytesPerSec: 2048,
        ),
      ],
      networks: [
        ...defaultNetworks(),
        const NetworkSnapshot(
          name: 'very-long-network-interface-name-for-overflow',
          isUp: true,
          isLoopback: false,
          macAddress: '00:11:22:33:44:55',
          ipv4Addresses: ['192.168.100.200'],
          ipv6Addresses: ['2001:db8:85a3::8a2e:370:7334'],
          receivedBytesPerSec: 1024,
          transmittedBytesPerSec: 512,
          totalReceivedBytes: 1,
          totalTransmittedBytes: 1,
        ),
      ],
      gpuProviders: defaultGpuProviders(available: true),
      gpuDevices: const [
        GpuDeviceSnapshot(
          id: 'nvidia:GPU-1',
          providerId: 'nvidia-nvml',
          name: 'NVIDIA GeForce RTX 4090 Very Long Device Name For Overflow Testing',
          vendor: 'NVIDIA',
          utilizationPercent: 35.0,
          memoryTotalBytes: 24 * kGiB,
          memoryUsedBytes: 2 * kGiB,
          temperatureCelsius: 55.0,
          powerWatts: 120.0,
          powerLimitWatts: 450.0,
          fanPercent: 40.0,
          stale: false,
        ),
        GpuDeviceSnapshot(
          id: 'amd:0000:03:00.0',
          providerId: 'amd-sysfs',
          name: 'AMD Radeon RX 7900 XTX Very Long Device Name',
          vendor: 'AMD',
          utilizationPercent: 50.0,
          memoryTotalBytes: 24 * kGiB,
          memoryUsedBytes: 8 * kGiB,
          temperatureCelsius: 66.0,
          powerWatts: 250.0,
          fanRpm: 1200,
          stale: false,
        ),
      ],
      processes: [
        const ProcessSnapshot(
          pid: 1,
          name: 'a-very-long-process-name-that-needs-ellipsis-to-fit-in-the-row',
          cpuPercent: 12.5,
          memoryBytes: 200 * 1024 * 1024,
        ),
        ...defaultProcesses(),
      ],
    );
    final repository = FakeMonitorRepository(snapshot: richSnapshot);

    for (final size in const [Size(1280, 820), Size(900, 640)]) {
      await tester.pumpWidget(const SizedBox.shrink());
      await pumpMonitorApp(tester, repository: repository, size: size);
      final expanded = size.width >= 1200;
      for (final entry in {
        const Key('nav-overview'): OverviewPage,
        const Key('nav-cpu'): CpuPage,
        const Key('nav-memory'): MemoryPage,
        const Key('nav-disk'): DiskPage,
        const Key('nav-gpu'): GpuPage,
        const Key('nav-network'): NetworkPage,
        const Key('nav-processes'): ProcessesPage,
        const Key('nav-settings'): SettingsPage,
      }.entries) {
        await tester.tap(find.byKey(entry.key));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 20));
        expect(find.byType(entry.value), findsOneWidget);
        expect(tester.takeException(), isNull, reason: '$size ${entry.value}');
      }
      expect(
        find.descendant(
          of: find.byKey(const Key('nav-overview')),
          matching: find.text(kNavOverview),
        ),
        expanded ? findsOneWidget : findsNothing,
      );
    }
  });
}
