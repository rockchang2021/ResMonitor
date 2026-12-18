import 'package:material_ui/material_ui.dart';

import '../../core/format/formatters.dart';
import '../../core/strings.dart';
import '../../core/theme/app_theme.dart';
import '../../state/monitor_controller.dart';
import '../widgets/dashboard_widgets.dart';

class CpuPage extends StatelessWidget {
  const CpuPage({super.key});

  @override
  Widget build(BuildContext context) {
    return MonitorPageBuilder(
      builder: (context, state, settings, controller) {
        return _CpuContent(state: state);
      },
    );
  }
}

class _CpuContent extends StatelessWidget {
  const _CpuContent({required this.state});

  final MonitorState state;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final snapshot = state.snapshot!;
    final cpu = snapshot.cpu;
    final xValues = state.history.map((s) => s.monotonicMs).toList();
    final cpuValues = state.history.map((s) => s.cpuPercent).toList();

    return PageBody(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionCard(
            title: kLabelCpuUsage,
            icon: Icons.memory,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                RingGauge(value: cpu.usagePercent, color: tokens.cpuColor),
                const SizedBox(width: AppSpacing.xl),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${state.systemInfo?.logicalCores ?? cpu.perCoreUsagePercent.length} $kLabelLogicalCores',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        kLabelCpuHistory,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: tokens.textTertiary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      HistoryChart(
                        xValues: xValues,
                        fixedMaxY: 100,
                        height: 150,
                        series: [
                          ChartSeries(
                            label: kLabelCpuUsage,
                            color: tokens.cpuColor,
                            values: cpuValues,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          LayoutBuilder(
            builder: (context, constraints) {
              const spacing = AppSpacing.lg;
              final columns = constraints.maxWidth >= 900 ? 4 : 2;
              final itemWidth =
                  (constraints.maxWidth - spacing * (columns - 1)) / columns;
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  SizedBox(
                    width: itemWidth,
                    child: MetricCard(
                      title: kLabelFrequency,
                      icon: Icons.speed,
                      color: tokens.cpuColor,
                      value: formatMhz(cpu.frequencyMhz),
                      valueReason: kReasonSystemNotProvided,
                    ),
                  ),
                  SizedBox(
                    width: itemWidth,
                    child: MetricCard(
                      title: kLabelLoad1,
                      icon: Icons.timer_outlined,
                      color: tokens.accent,
                      value: formatLoadAvg(cpu.loadAvg1),
                      valueReason: kReasonSystemNotProvided,
                    ),
                  ),
                  SizedBox(
                    width: itemWidth,
                    child: MetricCard(
                      title: kLabelLoad5,
                      icon: Icons.timer_outlined,
                      color: tokens.accent,
                      value: formatLoadAvg(cpu.loadAvg5),
                      valueReason: kReasonSystemNotProvided,
                    ),
                  ),
                  SizedBox(
                    width: itemWidth,
                    child: MetricCard(
                      title: kLabelLoad15,
                      icon: Icons.timer_outlined,
                      color: tokens.accent,
                      value: formatLoadAvg(cpu.loadAvg15),
                      valueReason: kReasonSystemNotProvided,
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: AppSpacing.lg),
          SectionCard(
            title: kLabelPerCore,
            icon: Icons.grid_view,
            child: cpu.perCoreUsagePercent.isEmpty
                ? const EmptyState(
                    icon: Icons.memory,
                    title: kEmptyCpuCoresTitle,
                    message: kEmptyCpuCoresMessage,
                  )
                : LayoutBuilder(
                    builder: (context, constraints) {
                      const spacing = AppSpacing.md;
                      final columns = constraints.maxWidth >= 620 ? 3 : 2;
                      final itemWidth =
                          (constraints.maxWidth - spacing * (columns - 1)) /
                          columns;
                      return Wrap(
                        spacing: spacing,
                        runSpacing: spacing,
                        children: [
                          for (var i = 0; i < cpu.perCoreUsagePercent.length; i++)
                            SizedBox(
                              width: itemWidth,
                              child: _CoreTile(
                                index: i,
                                value: cpu.perCoreUsagePercent[i],
                                color: tokens.cpuColor,
                              ),
                            ),
                        ],
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _CoreTile extends StatelessWidget {
  const _CoreTile({
    required this.index,
    required this.value,
    required this.color,
  });

  final int index;
  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: tokens.pageBackground,
        borderRadius: BorderRadius.circular(AppRadius.control),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '$kLabelCore $index',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: tokens.textSecondary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                formatPercent(value),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  fontFeatures: kTabularFigures,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          ProgressBar(value: value, color: color, height: 6),
        ],
      ),
    );
  }
}
