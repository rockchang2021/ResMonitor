import 'package:material_ui/material_ui.dart';

import '../../core/format/formatters.dart';
import '../../core/strings.dart';
import '../../core/theme/app_theme.dart';
import '../../state/derived.dart';
import '../../state/history.dart';
import '../../state/monitor_controller.dart';
import '../../state/settings.dart';
import '../../src/rust/api/models.dart';
import '../widgets/dashboard_widgets.dart';

enum _TrendMetric { cpu, memory, network, vram }

class OverviewPage extends StatelessWidget {
  const OverviewPage({super.key});

  @override
  Widget build(BuildContext context) {
    return MonitorPageBuilder(
      builder: (context, state, settings, controller) {
        return _OverviewContent(
          state: state,
          settings: settings,
          controller: controller,
        );
      },
    );
  }
}

class _OverviewContent extends StatefulWidget {
  const _OverviewContent({
    required this.state,
    required this.settings,
    required this.controller,
  });

  final MonitorState state;
  final MonitorSettings settings;
  final MonitorController controller;

  @override
  State<_OverviewContent> createState() => _OverviewContentState();
}

class _OverviewContentState extends State<_OverviewContent> {
  _TrendMetric _metric = _TrendMetric.cpu;

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final settings = widget.settings;
    final snapshot = state.snapshot!;
    final tokens = AppTokens.of(context);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final columns = screenWidth >= 1200 ? 3 : 2;

    final hasGpu = snapshot.gpus.devices.isNotEmpty;
    final effectiveMetric = !hasGpu && _metric == _TrendMetric.vram
        ? _TrendMetric.cpu
        : _metric;

    return PageBody(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _HostCard(state: state, snapshot: snapshot),
          const SizedBox(height: AppSpacing.lg),
          LayoutBuilder(
            builder: (context, constraints) {
              const spacing = AppSpacing.lg;
              final itemWidth =
                  (constraints.maxWidth - spacing * (columns - 1)) / columns;
              final cards = <Widget>[
                _CpuCard(state: state, snapshot: snapshot),
                _MemoryCard(state: state, snapshot: snapshot),
                _DiskCard(snapshot: snapshot, settings: settings),
                _GpuCard(
                  state: state,
                  snapshot: snapshot,
                  settings: settings,
                ),
                _NetworkCard(
                  state: state,
                  snapshot: snapshot,
                  settings: settings,
                ),
              ];
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  for (final card in cards)
                    SizedBox(width: itemWidth, child: card),
                ],
              );
            },
          ),
          const SizedBox(height: AppSpacing.lg),
          SectionCard(
            title: kLabelTrend,
            icon: Icons.show_chart,
            trailing: Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                _trendChip(context, _TrendMetric.cpu, kOverviewTrendCpu),
                _trendChip(context, _TrendMetric.memory, kOverviewTrendMemory),
                _trendChip(context, _TrendMetric.network, kOverviewTrendNetwork),
                if (hasGpu)
                  _trendChip(context, _TrendMetric.vram, kOverviewTrendVram),
              ],
            ),
            child: _TrendChart(
              metric: effectiveMetric,
              history: state.history,
              settings: settings,
              snapshot: snapshot,
              tokens: tokens,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          _TopProcessesCard(state: state),
        ],
      ),
    );
  }

  Widget _trendChip(BuildContext context, _TrendMetric metric, String label) {
    final effective = _metric == _TrendMetric.vram && !widget.state.snapshot!.gpus.devices.isNotEmpty
        ? _TrendMetric.cpu
        : _metric;
    return ChoiceChip(
      label: Text(label),
      selected: effective == metric,
      onSelected: (_) => setState(() => _metric = metric),
    );
  }
}

class _HostCard extends StatelessWidget {
  const _HostCard({required this.state, required this.snapshot});

  final MonitorState state;
  final Snapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final info = state.systemInfo;
    return SectionCard(
      title: kLabelHost,
      icon: Icons.computer,
      trailing: StatusIndicator(state: state),
      child: Wrap(
        spacing: AppSpacing.xxl,
        runSpacing: AppSpacing.md,
        children: [
          _HostField(label: '主机名', value: hostNameLabel(info)),
          _HostField(label: kLabelSystemVersion, value: hostSystemLabel(info)),
          _HostField(
            label: kLabelUptime,
            value: formatUptime(snapshot.uptimeSeconds),
          ),
          _HostField(
            label: kLabelLogicalCores,
            value:
                '${info?.logicalCores ?? kUnknownValue}'
                '${info?.physicalCores != null ? '（${info!.physicalCores} 物理核心）' : ''}',          ),
          _HostField(
            label: kLabelKernel,
            value: info?.kernelVersion.isNotEmpty == true
                ? info!.kernelVersion
                : kUnknownValue,
            reason: kReasonSystemNotProvided,
          ),
        ],
      ),
    );
  }
}

class _HostField extends StatelessWidget {
  const _HostField({required this.label, required this.value, this.reason});

  final String label;
  final String value;
  final String? reason;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 120, maxWidth: 260),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: tokens.textTertiary,
            ),
          ),
          const SizedBox(height: 2),
          UnknownValue(
            text: value,
            reason: reason,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: tokens.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _CpuCard extends StatelessWidget {
  const _CpuCard({required this.state, required this.snapshot});

  final MonitorState state;
  final Snapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final cpu = snapshot.cpu;
    return MetricCard(
      title: kLabelCpuUsage,
      icon: Icons.memory,
      color: tokens.cpuColor,
      value: formatPercent(cpu.usagePercent),
      valueReason: kReasonSystemNotProvided,
      subtitle:
          '${state.systemInfo?.logicalCores ?? snapshot.cpu.perCoreUsagePercent.length} $kLabelLogicalCores',
      child: Sparkline(
        values: state.history.map((s) => s.cpuPercent).toList(),
        color: tokens.cpuColor,
      ),
    );
  }
}

class _MemoryCard extends StatelessWidget {
  const _MemoryCard({required this.state, required this.snapshot});

  final MonitorState state;
  final Snapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final memory = snapshot.memory;
    final percent = percentOf(memory.usedBytes, memory.totalBytes);
    return MetricCard(
      title: kLabelMemory,
      icon: Icons.developer_board,
      color: tokens.memoryColor,
      value: formatPercent(percent),
      valueReason: kReasonSystemNotProvided,
      subtitle:
          '${formatBytes(memory.usedBytes)} / ${formatBytes(memory.totalBytes)}',
      child: Sparkline(
        values: state.history.map((s) => s.memoryPercent).toList(),
        color: tokens.memoryColor,
      ),
    );
  }
}

class _DiskCard extends StatelessWidget {
  const _DiskCard({required this.snapshot, required this.settings});

  final Snapshot snapshot;
  final MonitorSettings settings;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final disks = visibleDisks(snapshot, showAllMounts: settings.showAllMounts);
    DiskSnapshot? top;
    double? topPercent;
    for (final disk in disks) {
      final percent = diskUsagePercent(disk);
      if (percent != null && (topPercent == null || percent > topPercent)) {
        top = disk;
        topPercent = percent;
      }
    }
    return MetricCard(
      title: kLabelDisk,
      icon: Icons.storage,
      color: tokens.diskReadColor,
      value: formatPercent(topPercent),
      valueReason: kReasonSystemNotProvided,
      subtitle: top == null
          ? kOverviewDiskNone
          : '${top.mountPoint} · ${formatBytes(top.usedBytes)} / ${formatBytes(top.totalBytes)}',
      child: ProgressBar(
        value: topPercent,
        color: tokens.diskReadColor,
        height: 6,
      ),
    );
  }
}

class _GpuCard extends StatelessWidget {
  const _GpuCard({
    required this.state,
    required this.snapshot,
    required this.settings,
  });

  final MonitorState state;
  final Snapshot snapshot;
  final MonitorSettings settings;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final gpus = snapshot.gpus;
    final device = primaryGpu(gpus.devices);
    if (device == null) {
      final reasons = gpus.providers
          .map((p) => '${p.displayName}：${p.detail ?? providerStateLabel(p.state)}')
          .join('\n');
      return MetricCard(
        title: kLabelGpu,
        icon: Icons.videocam_outlined,
        color: tokens.gpuColor,
        value: kUnknownValue,
        valueReason: kOverviewGpuNoData,
        subtitle: '$kOverviewGpuNoData\n$reasons',
      );
    }
    final memoryPercent = gpuMemoryPercent(device);
    final historyValues = state.history
        .map((s) => s.gpus[device.id]?.utilizationPercent)
        .toList();
    return MetricCard(
      title: kLabelGpu,
      icon: Icons.videocam_outlined,
      color: tokens.gpuColor,
      value: formatPercent(device.utilizationPercent),
      valueReason: gpuUnknownReason(device),
      subtitle:
          '${gpuNameLabel(device)} · $kLabelGpuMemory ${formatPercent(memoryPercent)}'
          '${device.stale ? ' · $kGpuStaleTag' : ''}',
      child: Sparkline(values: historyValues, color: tokens.gpuColor),
    );
  }
}

class _NetworkCard extends StatelessWidget {
  const _NetworkCard({
    required this.state,
    required this.snapshot,
    required this.settings,
  });

  final MonitorState state;
  final Snapshot snapshot;
  final MonitorSettings settings;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final totals = networkTotals(
      snapshot,
      includeLoopback: settings.includeLoopbackInTotals,
    );
    final downValues = state.history
        .map(
          (s) => s.networkTotal(
            down: true,
            includeLoopback: settings.includeLoopbackInTotals,
          ),
        )
        .toList();
    final reason = rateUnknownReason(state.successCount);
    return MetricCard(
      title: kLabelNetwork,
      icon: Icons.network_check,
      color: tokens.netDownColor,
      value: formatRate(totals.down),
      valueReason: reason,
      subtitle:
          '$kLabelDownRate ${formatRate(totals.down)} · $kLabelUpRate ${formatRate(totals.up)}',
      child: Sparkline(values: downValues, color: tokens.netDownColor),
    );
  }
}

class _TrendChart extends StatelessWidget {
  const _TrendChart({
    required this.metric,
    required this.history,
    required this.settings,
    required this.snapshot,
    required this.tokens,
  });

  final _TrendMetric metric;
  final List<HistorySample> history;
  final MonitorSettings settings;
  final Snapshot snapshot;
  final AppTokens tokens;

  @override
  Widget build(BuildContext context) {
    final xValues = history.map((s) => s.monotonicMs).toList();
    switch (metric) {
      case _TrendMetric.cpu:
        return HistoryChart(
          xValues: xValues,
          fixedMaxY: 100,
          series: [
            ChartSeries(
              label: kLabelCpuUsage,
              color: tokens.cpuColor,
              values: history.map((s) => s.cpuPercent).toList(),
            ),
          ],
        );
      case _TrendMetric.memory:
        return HistoryChart(
          xValues: xValues,
          fixedMaxY: 100,
          series: [
            ChartSeries(
              label: kLabelMemory,
              color: tokens.memoryColor,
              values: history.map((s) => s.memoryPercent).toList(),
            ),
          ],
        );
      case _TrendMetric.network:
        return HistoryChart(
          xValues: xValues,
          series: [
            ChartSeries(
              label: kLabelDownRate,
              color: tokens.netDownColor,
              values: history
                  .map(
                    (s) => s.networkTotal(
                      down: true,
                      includeLoopback: settings.includeLoopbackInTotals,
                    ),
                  )
                  .toList(),
            ),
            ChartSeries(
              label: kLabelUpRate,
              color: tokens.netUpColor,
              values: history
                  .map(
                    (s) => s.networkTotal(
                      down: false,
                      includeLoopback: settings.includeLoopbackInTotals,
                    ),
                  )
                  .toList(),
            ),
          ],
        );
      case _TrendMetric.vram:
        final devices = snapshot.gpus.devices;
        return HistoryChart(
          xValues: xValues,
          fixedMaxY: 100,
          series: [
            for (var i = 0; i < devices.length; i++)
              ChartSeries(
                label: gpuNameLabel(devices[i]),
                color: i.isEven ? tokens.gpuColor : tokens.memoryColor,
                values: history
                    .map((s) => s.gpus[devices[i].id]?.memoryPercent)
                    .toList(),
              ),
          ],
        );
    }
  }
}

class _TopProcessesCard extends StatelessWidget {
  const _TopProcessesCard({required this.state});

  final MonitorState state;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final processes = state.snapshot?.processes ?? const <ProcessSnapshot>[];
    final top = topProcesses(processes);
    return SectionCard(
      title: kLabelTopProcesses,
      icon: Icons.list_alt,
      child: top.isEmpty
          ? const EmptyState(
              icon: Icons.list_alt,
              title: kEmptyProcessesTitle,
              message: kEmptyProcessesMessage,
              compact: true,
            )
          : Column(
              children: [
                for (final process in top)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 64,
                          child: Text(
                            '${process.pid}',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: tokens.textTertiary,
                              fontFeatures: kTabularFigures,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Tooltip(
                            message: processNameLabel(process),
                            child: Text(
                              processNameLabel(process),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        SizedBox(
                          width: 84,
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: UnknownValue(
                              text: formatPercent(process.cpuPercent),
                              reason: kReasonProcessCpuUnknown,
                              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                                fontFeatures: kTabularFigures,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        SizedBox(
                          width: 96,
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: UnknownValue(
                              text: formatBytes(process.memoryBytes),
                              reason: kReasonProcessMemoryUnknown,
                              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                fontFeatures: kTabularFigures,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}
