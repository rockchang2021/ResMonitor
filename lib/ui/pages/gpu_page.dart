import 'package:material_ui/material_ui.dart';

import '../../core/format/formatters.dart';
import '../../core/strings.dart';
import '../../core/theme/app_theme.dart';
import '../../state/derived.dart';
import '../../state/history.dart';
import '../../state/monitor_controller.dart';
import '../../src/rust/api/models.dart';
import '../widgets/dashboard_widgets.dart';

enum _GpuMetric { utilization, memory, temperature, power }

class GpuPage extends StatelessWidget {
  const GpuPage({super.key});

  @override
  Widget build(BuildContext context) {
    return MonitorPageBuilder(
      builder: (context, state, settings, controller) {
        return _GpuContent(state: state);
      },
    );
  }
}

class _GpuContent extends StatefulWidget {
  const _GpuContent({required this.state});

  final MonitorState state;

  @override
  State<_GpuContent> createState() => _GpuContentState();
}

class _GpuContentState extends State<_GpuContent> {
  String? _selectedDeviceId;
  _GpuMetric _metric = _GpuMetric.utilization;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final snapshot = widget.state.snapshot!;
    final section = snapshot.gpus;
    final devices = section.devices;

    GpuDeviceSnapshot? selected;
    if (devices.isNotEmpty) {
      selected = devices.first;
      for (final device in devices) {
        if (device.id == _selectedDeviceId) {
          selected = device;
          break;
        }
      }
    }

    return PageBody(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionCard(
            title: kLabelProviderStatus,
            icon: Icons.sensors,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < section.providers.length; i++) ...[
                  if (i > 0) const Divider(height: AppSpacing.xl),
                  _ProviderRow(provider: section.providers[i]),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          if (devices.isEmpty)
            const SectionCard(
              child: EmptyState(
                icon: Icons.videocam_off_outlined,
                title: kEmptyGpuTitle,
                message: kEmptyGpuMessage,
              ),
            )
          else ...[
            SectionCard(
              title: kLabelGpu,
              icon: Icons.videocam_outlined,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.xs,
                    children: [
                      for (final device in devices)
                        ChoiceChip(
                          label: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 240),
                            child: Text(
                              gpuNameLabel(device),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          selected: device.id == selected!.id,
                          onSelected: (_) => setState(
                            () => _selectedDeviceId = device.id,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  _DeviceDetails(device: selected!, tokens: tokens),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            SectionCard(
              title: kLabelGpuHistory,
              icon: Icons.show_chart,
              trailing: Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  _metricChip(context, _GpuMetric.utilization, kLabelGpuUtilization),
                  _metricChip(context, _GpuMetric.memory, kOverviewTrendVram),
                  _metricChip(context, _GpuMetric.temperature, kLabelGpuTemperature),
                  _metricChip(context, _GpuMetric.power, kLabelGpuPower),
                ],
              ),
              child: _DeviceHistory(
                history: widget.state.history,
                deviceId: selected.id,
                metric: _metric,
                tokens: tokens,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _metricChip(BuildContext context, _GpuMetric metric, String label) {
    return ChoiceChip(
      label: Text(label),
      selected: _metric == metric,
      onSelected: (_) => setState(() => _metric = metric),
    );
  }
}

class _ProviderRow extends StatelessWidget {
  const _ProviderRow({required this.provider});

  final GpuProviderStatus provider;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final (color, icon) = switch (provider.state) {
      GpuProviderState.available => (tokens.success, Icons.check_circle_outline),
      GpuProviderState.noDevice => (tokens.textSecondary, Icons.search_off),
      GpuProviderState.driverUnavailable => (tokens.warning, Icons.warning_amber_rounded),
      GpuProviderState.permissionDenied => (tokens.danger, Icons.lock_outline),
      GpuProviderState.unsupported => (tokens.textSecondary, Icons.block),
      GpuProviderState.error => (tokens.danger, Icons.error_outline),
    };
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 19, color: color),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: AppSpacing.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    provider.displayName,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    providerStateLabel(provider.state),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              if (provider.detail != null && provider.detail!.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  provider.detail!,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: tokens.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _DeviceDetails extends StatelessWidget {
  const _DeviceDetails({required this.device, required this.tokens});

  final GpuDeviceSnapshot device;
  final AppTokens tokens;

  @override
  Widget build(BuildContext context) {
    final reason = gpuUnknownReason(device);
    final memoryPercent = gpuMemoryPercent(device);
    final powerValue = formatWatts(device.powerWatts);
    final powerSubtitle = device.powerLimitWatts != null
        ? '/ 上限 ${formatWatts(device.powerLimitWatts)}'
        : null;
    final tiles = <Widget>[
      MetricCard(
        title: kLabelGpuUtilization,
        icon: Icons.speed,
        color: tokens.gpuColor,
        value: formatPercent(device.utilizationPercent),
        valueReason: reason,
        padding: AppSpacing.lg,
      ),
      MetricCard(
        title: kLabelGpuMemory,
        icon: Icons.memory,
        color: tokens.memoryColor,
        value: formatPercent(memoryPercent),
        valueReason: reason,
        subtitle:
            '${formatBytes(device.memoryUsedBytes)} / ${formatBytes(device.memoryTotalBytes)}',
        padding: AppSpacing.lg,
        child: ProgressBar(value: memoryPercent, color: tokens.memoryColor, height: 6),
      ),
      MetricCard(
        title: kLabelGpuTemperature,
        icon: Icons.thermostat,
        color: tokens.warning,
        value: formatTemperature(device.temperatureCelsius),
        valueReason: reason,
        padding: AppSpacing.lg,
      ),
      MetricCard(
        title: kLabelGpuPower,
        icon: Icons.bolt,
        color: tokens.diskReadColor,
        value: powerValue,
        valueReason: reason,
        subtitle: powerSubtitle,
        padding: AppSpacing.lg,
      ),
      MetricCard(
        title: kLabelGpuFan,
        icon: Icons.air,
        color: tokens.accent,
        value: formatFan(device.fanPercent, device.fanRpm),
        valueReason: reason,
        padding: AppSpacing.lg,
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Tooltip(
              message: gpuNameLabel(device),
              child: Text(
                gpuNameLabel(device),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              device.vendor,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: tokens.textSecondary,
              ),
            ),
            if (device.stale)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: tokens.warning.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(
                  kGpuStaleTag,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: tokens.warning,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
        ),
        if (device.note != null && device.note!.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            device.note!,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: tokens.textSecondary,
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        LayoutBuilder(
          builder: (context, constraints) {
            const spacing = AppSpacing.md;
            final columns = constraints.maxWidth >= 760 ? 3 : 2;
            final width = (constraints.maxWidth - spacing * (columns - 1)) / columns;
            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                for (final tile in tiles) SizedBox(width: width, child: tile),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _DeviceHistory extends StatelessWidget {
  const _DeviceHistory({
    required this.history,
    required this.deviceId,
    required this.metric,
    required this.tokens,
  });

  final List<HistorySample> history;
  final String deviceId;
  final _GpuMetric metric;
  final AppTokens tokens;

  @override
  Widget build(BuildContext context) {
    final hasDeviceData = history.any((s) => s.gpus.containsKey(deviceId));
    if (!hasDeviceData) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxl),
        child: Center(
          child: Text(
            kAccumulatingDeviceHistory,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: tokens.textTertiary,
            ),
          ),
        ),
      );
    }
    final xValues = history.map((s) => s.monotonicMs).toList();
    List<double?> values;
    double? fixedMaxY;
    Color color;
    switch (metric) {
      case _GpuMetric.utilization:
        values = history
            .map((s) => s.gpus[deviceId]?.utilizationPercent)
            .toList();
        fixedMaxY = 100;
        color = tokens.gpuColor;
      case _GpuMetric.memory:
        values = history
            .map((s) => s.gpus[deviceId]?.memoryPercent)
            .toList();
        fixedMaxY = 100;
        color = tokens.memoryColor;
      case _GpuMetric.temperature:
        values = history
            .map((s) => s.gpus[deviceId]?.temperatureCelsius)
            .toList();
        color = tokens.warning;
      case _GpuMetric.power:
        values = history.map((s) => s.gpus[deviceId]?.powerWatts).toList();
        color = tokens.diskReadColor;
    }
    return HistoryChart(
      xValues: xValues,
      fixedMaxY: fixedMaxY,
      series: [ChartSeries(label: kLabelGpuHistory, color: color, values: values)],
    );
  }
}
