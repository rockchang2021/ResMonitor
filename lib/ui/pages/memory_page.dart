import 'package:material_ui/material_ui.dart';

import '../../core/format/formatters.dart';
import '../../core/strings.dart';
import '../../core/theme/app_theme.dart';
import '../../state/monitor_controller.dart';
import '../widgets/dashboard_widgets.dart';

class MemoryPage extends StatelessWidget {
  const MemoryPage({super.key});

  @override
  Widget build(BuildContext context) {
    return MonitorPageBuilder(
      builder: (context, state, settings, controller) {
        return _MemoryContent(state: state);
      },
    );
  }
}

class _MemoryContent extends StatelessWidget {
  const _MemoryContent({required this.state});

  final MonitorState state;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final snapshot = state.snapshot!;
    final memory = snapshot.memory;
    final total = memory.totalBytes;
    final percent = percentOf(memory.usedBytes, total);
    final xValues = state.history.map((s) => s.monotonicMs).toList();
    final memoryValues = state.history.map((s) => s.memoryPercent).toList();

    return PageBody(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionCard(
            title: kLabelMemory,
            icon: Icons.developer_board,
            child: total == null || total <= 0
                ? const EmptyState(
                    icon: Icons.developer_board,
                    title: kEmptyMemoryTitle,
                    message: kEmptyMemoryMessage,
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: AppSpacing.xxl,
                        runSpacing: AppSpacing.lg,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          RingGauge(value: percent, color: tokens.memoryColor),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              DetailRow(
                                label: kLabelUsedMemory,
                                value: formatBytes(memory.usedBytes),
                                reason: kReasonSystemNotProvided,
                              ),
                              DetailRow(
                                label: kLabelAvailableMemory,
                                value: formatBytes(memory.availableBytes),
                                reason: kReasonSystemNotProvided,
                              ),
                              DetailRow(
                                label: kLabelTotalMemory,
                                value: formatBytes(memory.totalBytes),
                                reason: kReasonSystemNotProvided,
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      ProgressBar(value: percent, color: tokens.memoryColor),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        kLabelMemoryFormula,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: tokens.textTertiary,
                        ),
                      ),
                    ],
                  ),
          ),
          const SizedBox(height: AppSpacing.lg),
          SectionCard(
            title: kLabelSwap,
            icon: Icons.swap_horiz,
            child: _SwapSection(
              swapTotal: memory.swapTotalBytes,
              swapUsed: memory.swapUsedBytes,
              tokens: tokens,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          SectionCard(
            title: kLabelMemoryHistory,
            icon: Icons.show_chart,
            child: HistoryChart(
              xValues: xValues,
              fixedMaxY: 100,
              series: [
                ChartSeries(
                  label: kLabelMemory,
                  color: tokens.memoryColor,
                  values: memoryValues,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SwapSection extends StatelessWidget {
  const _SwapSection({
    required this.swapTotal,
    required this.swapUsed,
    required this.tokens,
  });

  final int? swapTotal;
  final int? swapUsed;
  final AppTokens tokens;

  @override
  Widget build(BuildContext context) {
    if (swapTotal == 0) {
      return Row(
        children: [
          Icon(Icons.info_outline, size: 18, color: tokens.textTertiary),
          const SizedBox(width: AppSpacing.sm),
          Text(
            kEmptySwitch,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: tokens.textSecondary,
            ),
          ),
        ],
      );
    }
    if (swapTotal == null) {
      return DetailRow(
        label: kLabelSwap,
        value: kUnknownValue,
        reason: kReasonSystemNotProvided,
      );
    }
    final percent = percentOf(swapUsed, swapTotal);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DetailRow(
          label: kLabelUsedMemory,
          value: formatBytes(swapUsed),
          reason: kReasonSystemNotProvided,
        ),
        DetailRow(
          label: kLabelTotalMemory,
          value: formatBytes(swapTotal),
        ),
        const SizedBox(height: AppSpacing.sm),
        ProgressBar(value: percent, color: tokens.memoryColor),
        const SizedBox(height: AppSpacing.xs),
        Text(
          formatPercent(percent),
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: tokens.textSecondary,
            fontFeatures: kTabularFigures,
          ),
        ),
      ],
    );
  }
}
