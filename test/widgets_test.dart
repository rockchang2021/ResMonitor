import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulse_monitor/core/strings.dart';
import 'package:pulse_monitor/core/theme/app_theme.dart';
import 'package:pulse_monitor/ui/widgets/dashboard_widgets.dart';

Widget wrap(Widget child, {double width = 600, double height = 300}) {
  return MaterialApp(
    theme: buildAppTheme(Brightness.light),
    home: Scaffold(
      body: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(width: width, height: height, child: child),
      ),
    ),
  );
}

void main() {
  testWidgets('UnknownValue 未知显示破折号并带 Tooltip 原因', (tester) async {
    await tester.pumpWidget(
      wrap(const Center(child: UnknownValue(text: '—', reason: '自定义原因'))),
    );
    expect(find.text('—'), findsOneWidget);
    expect(find.byTooltip('自定义原因'), findsOneWidget);

    await tester.pumpWidget(
      wrap(const Center(child: UnknownValue(text: '12.5%'))),
    );
    expect(find.text('12.5%'), findsOneWidget);
  });

  testWidgets('EmptyState 显示标题与说明', (tester) async {
    await tester.pumpWidget(
      wrap(
        const EmptyState(
          icon: Icons.inbox,
          title: '空标题',
          message: '空说明',
        ),
      ),
    );
    expect(find.text('空标题'), findsOneWidget);
    expect(find.text('空说明'), findsOneWidget);
    expect(find.byIcon(Icons.inbox), findsOneWidget);
  });

  testWidgets('HistoryChart 数据不足或含 NaN 时显示积累提示且不崩溃', (tester) async {
    await tester.pumpWidget(
      wrap(
        HistoryChart(
          xValues: const [0],
          series: const [
            ChartSeries(label: 's', color: Colors.blue, values: [10]),
          ],
        ),
      ),
    );
    expect(find.text(kAccumulatingHistory), findsOneWidget);

    await tester.pumpWidget(
      wrap(
        HistoryChart(
          xValues: const [0, 1000],
          series: const [
            ChartSeries(label: 's', color: Colors.blue, values: [double.nan, null]),
          ],
        ),
      ),
    );
    expect(find.text(kAccumulatingHistory), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      wrap(
        HistoryChart(
          xValues: const [0, 1000, 2000],
          series: const [
            ChartSeries(label: 's', color: Colors.blue, values: [10, 40, 30]),
          ],
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(LineChart), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('RingGauge / Sparkline / ProgressBar 可渲染', (tester) async {
    await tester.pumpWidget(
      wrap(
        Column(
          children: [
            RingGauge(value: 42, color: AppTokens.light.cpuColor, size: 100),
            const SizedBox(height: 8),
            Sparkline(
              values: const [1, 2, null, 4, 3],
              color: AppTokens.light.cpuColor,
            ),
            const SizedBox(height: 8),
            ProgressBar(value: 60, color: AppTokens.light.memoryColor),
          ],
        ),
      ),
    );
    expect(find.byType(RingGauge), findsOneWidget);
    expect(find.byType(Sparkline), findsOneWidget);
    expect(find.byType(ProgressBar), findsOneWidget);
    expect(find.text('42.0%'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('MetricCard 长标题与长数值在窄宽度下不溢出', (tester) async {
    await tester.pumpWidget(
      wrap(
        MetricCard(
          title: '非常非常非常非常非常非常非常非常长的卡片标题',
          value: '123.4 GiB',
          subtitle: '一段很长很长的说明文字用于验证省略号与不溢出',
          child: const SizedBox(height: 10),
        ),
        width: 220,
        height: 260,
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
