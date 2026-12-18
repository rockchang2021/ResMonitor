import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulse_monitor/core/strings.dart';
import 'package:pulse_monitor/core/theme/app_theme.dart';
import 'package:pulse_monitor/state/monitor_controller.dart';
import 'package:pulse_monitor/ui/pages/cpu_page.dart';
import 'package:pulse_monitor/ui/pages/overview_page.dart';
import 'package:pulse_monitor/ui/pages/processes_page.dart';
import 'package:pulse_monitor/ui/shell/app_shell.dart';
import 'package:pulse_monitor/ui/widgets/dashboard_widgets.dart';

import 'support/fakes.dart';
import 'support/harness.dart';

void main() {
  testWidgets('1280 宽度展开完整侧栏，点击切换仅挂载当前页', (tester) async {
    await pumpMonitorApp(tester, repository: FakeMonitorRepository());

    expect(find.byType(AppShell), findsOneWidget);
    for (final page in AppPage.values) {
      expect(find.byKey(Key('nav-${page.name}')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(Key('nav-${page.name}')),
          matching: find.text(page.label),
        ),
        findsOneWidget,
      );
    }
    expect(find.byType(OverviewPage), findsOneWidget);

    await tester.tap(find.byKey(const Key('nav-cpu')));
    await tester.pump();
    expect(find.byType(CpuPage), findsOneWidget);
    expect(find.byType(OverviewPage), findsNothing);

    await tester.tap(find.byKey(const Key('nav-processes')));
    await tester.pump();
    expect(find.byType(ProcessesPage), findsOneWidget);
    expect(find.byType(CpuPage), findsNothing);
  });

  testWidgets('1000 宽度收为图标栏，不显示导航文字', (tester) async {
    await pumpMonitorApp(
      tester,
      repository: FakeMonitorRepository(),
      size: const Size(1000, 700),
    );

    for (final page in AppPage.values) {
      expect(find.byKey(Key('nav-${page.name}')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(Key('nav-${page.name}')),
          matching: find.text(page.label),
        ),
        findsNothing,
      );
    }
    // 图标栏仍可点击切换
    await tester.tap(find.byKey(const Key('nav-memory')));
    await tester.pump();
    expect(find.text(kNavMemory), findsWidgets);
  });

  testWidgets('状态指示器随状态变化文字与图标', (tester) async {
    Future<void> pumpState(MonitorState state) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(Brightness.light),
          home: Scaffold(body: Center(child: StatusIndicator(state: state))),
        ),
      );
    }

    await pumpState(MonitorState.initial);
    expect(find.text(kStatusLoading), findsOneWidget);
    expect(find.byIcon(Icons.sync), findsOneWidget);

    await pumpState(
      MonitorState.initial.copyWith(status: MonitorStatus.live),
    );
    expect(find.text(kStatusLive), findsOneWidget);

    await pumpState(
      MonitorState.initial.copyWith(
        status: MonitorStatus.stale,
        lastError: '采样失败',
      ),
    );
    expect(find.text(kStatusStale), findsOneWidget);
    expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);

    await pumpState(
      MonitorState.initial.copyWith(
        status: MonitorStatus.error,
        lastError: '引擎初始化失败',
      ),
    );
    expect(find.text(kStatusError), findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
  });
}
