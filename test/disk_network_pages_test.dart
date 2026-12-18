import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pulse_monitor/core/strings.dart';
import 'package:pulse_monitor/state/settings.dart';
import 'package:pulse_monitor/src/rust/api/models.dart';
import 'package:pulse_monitor/ui/pages/disk_page.dart';
import 'package:pulse_monitor/ui/pages/network_page.dart';

import 'support/fakes.dart';
import 'support/harness.dart';

void main() {
  group('磁盘页面', () {
    testWidgets('默认隐藏伪与重复挂载，开启后带标签显示', (tester) async {
      await pumpMonitorApp(
        tester,
        repository: FakeMonitorRepository(),
        home: const DiskPage(),
      );
      expect(find.textContaining('/mnt/root-copy'), findsNothing);
      expect(find.text('/run'), findsNothing);
      expect(find.text('1.0 KiB/s'), findsOneWidget);
      expect(find.text('2.0 KiB/s'), findsOneWidget);
      expect(find.text(kNoDiskIoData), findsNothing);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(DiskPage)),
      );
      final settings = container.read(settingsControllerProvider).settings;
      await container
          .read(settingsControllerProvider.notifier)
          .update(settings.copyWith(showAllMounts: true));
      await tester.pump();

      expect(find.text('/run'), findsOneWidget);
      expect(find.textContaining('/mnt/root-copy'), findsOneWidget);
      expect(find.text(kPseudoFsTag), findsOneWidget);
      expect(find.text(kDuplicateMountTag), findsOneWidget);
    });

    testWidgets('选中项被隐藏后回退到首个可见项', (tester) async {
      await pumpMonitorApp(
        tester,
        repository: FakeMonitorRepository(),
        settings: MonitorSettings.defaults.copyWith(showAllMounts: true),
        home: const DiskPage(),
      );
      await tester.tap(find.text('/run'));
      await tester.pump();
      // 详情区显示 tmpfs
      expect(find.textContaining('tmpfs · Unknown'), findsOneWidget);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(DiskPage)),
      );
      final settings = container.read(settingsControllerProvider).settings;
      await container
          .read(settingsControllerProvider.notifier)
          .update(settings.copyWith(showAllMounts: false));
      await tester.pump();

      expect(find.text('/run'), findsNothing);
      expect(find.textContaining('tmpfs · Unknown'), findsNothing);
      expect(find.textContaining('ext4 · SSD'), findsWidgets);
    });

    testWidgets('无磁盘显示空状态并提示设置', (tester) async {
      final snapshot = buildSnapshot(disks: const []);
      await pumpMonitorApp(
        tester,
        repository: FakeMonitorRepository(snapshot: snapshot),
        home: const DiskPage(),
      );
      expect(find.text(kEmptyDisksTitle), findsOneWidget);
      expect(find.textContaining('显示全部挂载点'), findsOneWidget);
    });

    testWidgets('无 I/O 数据时显示系统未提供说明且速率未知', (tester) async {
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
      );
      await pumpMonitorApp(
        tester,
        repository: FakeMonitorRepository(snapshot: snapshot),
        home: const DiskPage(),
      );
      expect(find.text(kNoDiskIoData), findsOneWidget);
      expect(find.text('—'), findsWidgets);
      expect(find.byTooltip(kReasonWaitingNextSample), findsWidgets);
    });
  });

  group('网络页面', () {
    testWidgets('切换回环设置后汇总变化而接口列表保留', (tester) async {
      await pumpMonitorApp(
        tester,
        repository: FakeMonitorRepository(),
        home: const NetworkPage(),
      );
      expect(find.text('eth0'), findsOneWidget);
      expect(find.text('lo'), findsOneWidget);
      expect(find.text(kLoopbackTag), findsOneWidget);
      expect(find.textContaining('2.0 KiB/s'), findsWidgets);
      expect(find.textContaining('192.168.1.20'), findsOneWidget);
      expect(find.text(kUp), findsOneWidget);
      expect(find.text(kLinkUnknown), findsOneWidget);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(NetworkPage)),
      );
      final settings = container.read(settingsControllerProvider).settings;
      await container
          .read(settingsControllerProvider.notifier)
          .update(settings.copyWith(includeLoopbackInTotals: true));
      await tester.pump();

      expect(find.textContaining('2.5 KiB/s'), findsWidgets);
      expect(find.text('eth0'), findsOneWidget);
      expect(find.text('lo'), findsOneWidget);
    });

    testWidgets('无地址时显示无地址，未知速率显示原因', (tester) async {
      final snapshot = buildSnapshot(
        networks: const [
          NetworkSnapshot(
            name: 'eth0',
            isUp: false,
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
        home: const NetworkPage(),
      );
      expect(find.text(kNoAddress), findsOneWidget);
      expect(find.text(kDown), findsOneWidget);
      expect(find.byTooltip(kReasonWaitingNextSample), findsWidgets);
    });

    testWidgets('无网络接口时显示空状态', (tester) async {
      final snapshot = buildSnapshot(networks: const []);
      await pumpMonitorApp(
        tester,
        repository: FakeMonitorRepository(snapshot: snapshot),
        home: const NetworkPage(),
      );
      expect(find.text(kEmptyNetworksTitle), findsOneWidget);
      expect(find.text(kEmptyNetworksMessage), findsOneWidget);
    });
  });
}
