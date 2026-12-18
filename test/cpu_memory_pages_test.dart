import 'package:flutter_test/flutter_test.dart';
import 'package:pulse_monitor/core/strings.dart';
import 'package:pulse_monitor/ui/pages/cpu_page.dart';
import 'package:pulse_monitor/ui/pages/memory_page.dart';

import 'support/fakes.dart';
import 'support/harness.dart';

void main() {
  group('CPU 页面', () {
    testWidgets('逐核数量与快照一致并展示频率与负载', (tester) async {
      await pumpMonitorApp(
        tester,
        repository: FakeMonitorRepository(),
        home: const CpuPage(),
      );
      expect(find.text(kLabelCpuUsage), findsOneWidget);
      for (var i = 0; i < 4; i++) {
        expect(find.text('$kLabelCore $i'), findsOneWidget);
      }
      expect(find.text('核心 4'), findsNothing);
      expect(find.text('3200 MHz'), findsOneWidget);
      expect(find.text('0.50'), findsOneWidget);
      expect(find.text('0.40'), findsOneWidget);
      expect(find.text('0.30'), findsOneWidget);
      expect(find.text(kLabelCpuHistory), findsOneWidget);
    });

    testWidgets('缺失频率与负载显示破折号与原因', (tester) async {
      final snapshot = buildSnapshot(
        frequencyMhz: null,
        load1: null,
        load5: null,
        load15: null,
      );
      await pumpMonitorApp(
        tester,
        repository: FakeMonitorRepository(snapshot: snapshot),
        home: const CpuPage(),
      );
      expect(find.text('—'), findsWidgets);
      expect(find.byTooltip(kReasonSystemNotProvided), findsWidgets);
    });

    testWidgets('无逐核数据时显示空状态', (tester) async {
      final snapshot = buildSnapshot(perCore: const []);
      await pumpMonitorApp(
        tester,
        repository: FakeMonitorRepository(snapshot: snapshot),
        home: const CpuPage(),
      );
      expect(find.text(kEmptyCpuCoresTitle), findsOneWidget);
      expect(find.text(kEmptyCpuCoresMessage), findsOneWidget);
    });
  });

  group('内存页面', () {
    testWidgets('展示口径、内存数值与交换空间', (tester) async {
      await pumpMonitorApp(
        tester,
        repository: FakeMonitorRepository(),
        home: const MemoryPage(),
      );
      expect(find.text(kLabelMemoryFormula), findsOneWidget);
      expect(find.text('50.0%'), findsWidgets);
      expect(find.text('8.0 GiB'), findsWidgets);
      expect(find.text('16.0 GiB'), findsWidgets);
      expect(find.text(kLabelSwap), findsOneWidget);
      expect(find.text(kEmptySwitch), findsNothing);
    });

    testWidgets('交换总量为 0 时显示未启用交换空间', (tester) async {
      final snapshot = buildSnapshot(swapTotal: 0, swapUsed: 0);
      await pumpMonitorApp(
        tester,
        repository: FakeMonitorRepository(snapshot: snapshot),
        home: const MemoryPage(),
      );
      expect(find.text(kEmptySwitch), findsOneWidget);
    });

    testWidgets('内存总量未知时显示空状态而非 0', (tester) async {
      final snapshot = buildSnapshot(
        memTotal: null,
        memUsed: null,
        memAvailable: null,
      );
      await pumpMonitorApp(
        tester,
        repository: FakeMonitorRepository(snapshot: snapshot),
        home: const MemoryPage(),
      );
      expect(find.text(kEmptyMemoryTitle), findsOneWidget);
      expect(find.text(kEmptyMemoryMessage), findsOneWidget);
    });
  });
}
