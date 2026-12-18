import 'package:material_ui/material_ui.dart';

import '../../core/format/formatters.dart';
import '../../core/strings.dart';
import '../../core/theme/app_theme.dart';
import '../../state/derived.dart';
import '../../state/monitor_controller.dart';
import '../../state/settings.dart';
import '../../src/rust/api/models.dart';
import '../widgets/dashboard_widgets.dart';

class NetworkPage extends StatelessWidget {
  const NetworkPage({super.key});

  @override
  Widget build(BuildContext context) {
    return MonitorPageBuilder(
      builder: (context, state, settings, controller) {
        return _NetworkContent(state: state, settings: settings);
      },
    );
  }
}

class _NetworkContent extends StatelessWidget {
  const _NetworkContent({required this.state, required this.settings});

  final MonitorState state;
  final MonitorSettings settings;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final snapshot = state.snapshot!;
    final totals = networkTotals(
      snapshot,
      includeLoopback: settings.includeLoopbackInTotals,
    );
    final reason = rateUnknownReason(state.successCount);
    final xValues = state.history.map((s) => s.monotonicMs).toList();
    final downValues = state.history
        .map(
          (s) => s.networkTotal(
            down: true,
            includeLoopback: settings.includeLoopbackInTotals,
          ),
        )
        .toList();
    final upValues = state.history
        .map(
          (s) => s.networkTotal(
            down: false,
            includeLoopback: settings.includeLoopbackInTotals,
          ),
        )
        .toList();

    return PageBody(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionCard(
            title: kLabelNetSummary,
            icon: Icons.network_check,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: AppSpacing.xxl,
                  runSpacing: AppSpacing.md,
                  children: [
                    _SummaryValue(
                      label: kLabelDownRate,
                      value: formatRate(totals.down),
                      reason: reason,
                      color: tokens.netDownColor,
                      icon: Icons.arrow_downward,
                    ),
                    _SummaryValue(
                      label: kLabelUpRate,
                      value: formatRate(totals.up),
                      reason: reason,
                      color: tokens.netUpColor,
                      icon: Icons.arrow_upward,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  kLabelNetTrend,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: tokens.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                HistoryChart(
                  xValues: xValues,
                  series: [
                    ChartSeries(
                      label: kLabelDownRate,
                      color: tokens.netDownColor,
                      values: downValues,
                    ),
                    ChartSeries(
                      label: kLabelUpRate,
                      color: tokens.netUpColor,
                      values: upValues,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          if (snapshot.networks.isEmpty)
            const SectionCard(
              child: EmptyState(
                icon: Icons.lan_outlined,
                title: kEmptyNetworksTitle,
                message: kEmptyNetworksMessage,
              ),
            )
          else
            Column(
              children: [
                for (final network in snapshot.networks)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: _NetworkCard(
                      network: network,
                      reason: reason,
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _SummaryValue extends StatelessWidget {
  const _SummaryValue({
    required this.label,
    required this.value,
    required this.reason,
    required this.color,
    required this.icon,
  });

  final String label;
  final String value;
  final String reason;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: AppSpacing.xs),
            Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: tokens.textSecondary,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        UnknownValue(
          text: value,
          reason: reason,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: tokens.textPrimary,
            fontFeatures: kTabularFigures,
          ),
        ),
      ],
    );
  }
}

class _NetworkCard extends StatelessWidget {
  const _NetworkCard({required this.network, required this.reason});

  final NetworkSnapshot network;
  final String reason;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final addresses = [
      ...network.ipv4Addresses,
      ...network.ipv6Addresses,
    ];
    final (statusLabel, statusIcon, statusColor) = switch (network.isUp) {
      true => (kUp, Icons.check_circle_outline, tokens.success),
      false => (kDown, Icons.block, tokens.textSecondary),
      null => (kLinkUnknown, Icons.help_outline, tokens.warning),
    };

    return SectionCard(
      padding: AppSpacing.lg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.lan_outlined, size: 18, color: tokens.accent),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  network.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (network.isLoopback) ...[
                const SizedBox(width: AppSpacing.sm),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: tokens.track,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Text(
                    kLoopbackTag,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                ),
              ],
              const SizedBox(width: AppSpacing.md),
              Icon(statusIcon, size: 16, color: statusColor),
              const SizedBox(width: 4),
              Text(
                statusLabel,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: statusColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            addresses.isEmpty ? kNoAddress : addresses.join('  ·  '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: tokens.textSecondary,
              fontFeatures: kTabularFigures,
            ),
          ),
          if (network.macAddress.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              network.macAddress,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: tokens.textTertiary,
                fontFeatures: kTabularFigures,
              ),
            ),
          ],
          const Divider(height: AppSpacing.xl),
          Wrap(
            spacing: AppSpacing.xxl,
            runSpacing: AppSpacing.sm,
            children: [
              _RateBlock(
                label: kLabelDownRate,
                value: formatRate(network.receivedBytesPerSec),
                reason: reason,
                color: tokens.netDownColor,
              ),
              _RateBlock(
                label: kLabelUpRate,
                value: formatRate(network.transmittedBytesPerSec),
                reason: reason,
                color: tokens.netUpColor,
              ),
              _RateBlock(
                label: kLabelReceivedTotal,
                value: formatBytes(network.totalReceivedBytes),
                reason: reason,
                color: tokens.textSecondary,
              ),
              _RateBlock(
                label: kLabelTransmittedTotal,
                value: formatBytes(network.totalTransmittedBytes),
                reason: reason,
                color: tokens.textSecondary,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RateBlock extends StatelessWidget {
  const _RateBlock({
    required this.label,
    required this.value,
    required this.reason,
    required this.color,
  });

  final String label;
  final String value;
  final String reason;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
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
            color: color,
            fontFeatures: kTabularFigures,
          ),
        ),
      ],
    );
  }
}
