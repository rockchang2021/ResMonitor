import 'package:material_ui/material_ui.dart';

import '../../core/format/formatters.dart';
import '../../core/strings.dart';
import '../../core/theme/app_theme.dart';
import '../../state/derived.dart';
import '../../state/monitor_controller.dart';
import '../../state/settings.dart';
import '../../src/rust/api/models.dart';
import '../widgets/dashboard_widgets.dart';

class DiskPage extends StatelessWidget {
  const DiskPage({super.key});

  @override
  Widget build(BuildContext context) {
    return MonitorPageBuilder(
      builder: (context, state, settings, controller) {
        return _DiskContent(state: state, settings: settings);
      },
    );
  }
}

class _DiskContent extends StatefulWidget {
  const _DiskContent({required this.state, required this.settings});

  final MonitorState state;
  final MonitorSettings settings;

  @override
  State<_DiskContent> createState() => _DiskContentState();
}

class _DiskContentState extends State<_DiskContent> {
  String? _selectedId;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final snapshot = widget.state.snapshot!;
    final disks = visibleDisks(
      snapshot,
      showAllMounts: widget.settings.showAllMounts,
    );
    if (disks.isEmpty) {
      return const PageBody(
        child: SectionCard(
          child: EmptyState(
            icon: Icons.storage,
            title: kEmptyDisksTitle,
            message: kEmptyDisksMessage,
          ),
        ),
      );
    }

    DiskSnapshot selected = disks.first;
    if (_selectedId != null) {
      for (final disk in disks) {
        if (disk.id == _selectedId) {
          selected = disk;
          break;
        }
      }
    }

    final history = widget.state.history;
    final xValues = history.map((s) => s.monotonicMs).toList();
    final readValues = history
        .map((s) => s.diskIo[selected.id]?.receivedBytesPerSec)
        .toList();
    final writeValues = history
        .map((s) => s.diskIo[selected.id]?.transmittedBytesPerSec)
        .toList();
    final hasIoHistory = [
      ...readValues,
      ...writeValues,
    ].any((value) => value != null && value.isFinite);
    final rateReason = rateUnknownReason(widget.state.successCount);

    return PageBody(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionCard(
            title: kLabelDisk,
            icon: Icons.storage,
            child: Column(
              children: [
                for (final disk in disks)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: _DiskTile(
                      disk: disk,
                      selected: disk.id == selected.id,
                      onTap: () => setState(() => _selectedId = disk.id),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          SectionCard(
            title: kLabelDiskDetails,
            icon: Icons.info_outline,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Tooltip(
                        message: selected.mountPoint,
                        child: Text(
                          selected.mountPoint.isEmpty
                              ? kUnknownDevice
                              : selected.mountPoint,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    _DiskTags(disk: selected),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  '${selected.fileSystem.isEmpty ? kUnknownDevice : selected.fileSystem} · ${selected.kind.isEmpty ? 'Unknown' : selected.kind}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: tokens.textSecondary,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                ProgressBar(
                  value: diskUsagePercent(selected),
                  color: tokens.diskReadColor,
                ),
                const SizedBox(height: AppSpacing.md),
                DetailRow(
                  label: kLabelTotalSpace,
                  value: formatBytes(selected.totalBytes),
                ),
                DetailRow(
                  label: kLabelUsedSpace,
                  value: formatBytes(selected.usedBytes),
                ),
                DetailRow(
                  label: kLabelAvailableSpace,
                  value: formatBytes(selected.availableBytes),
                ),
                const Divider(height: AppSpacing.xxl),
                DetailRow(
                  label: kLabelReadRate,
                  value: formatRate(selected.readBytesPerSec),
                  reason: rateReason,
                ),
                DetailRow(
                  label: kLabelWriteRate,
                  value: formatRate(selected.writeBytesPerSec),
                  reason: rateReason,
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  kLabelDiskTrend,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: tokens.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                if (!hasIoHistory)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
                    child: Center(
                      child: Text(
                        kNoDiskIoData,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: tokens.textTertiary,
                        ),
                      ),
                    ),
                  )
                else
                  HistoryChart(
                    xValues: xValues,
                    series: [
                      ChartSeries(
                        label: kLabelReadRate,
                        color: tokens.diskReadColor,
                        values: readValues,
                      ),
                      ChartSeries(
                        label: kLabelWriteRate,
                        color: tokens.diskWriteColor,
                        values: writeValues,
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DiskTile extends StatelessWidget {
  const _DiskTile({
    required this.disk,
    required this.selected,
    required this.onTap,
  });

  final DiskSnapshot disk;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final percent = diskUsagePercent(disk);
    return Material(
      color: selected
          ? tokens.accent.withValues(alpha: 0.10)
          : tokens.pageBackground,
      borderRadius: BorderRadius.circular(AppRadius.control),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.control),
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.control),
            border: Border.all(
              color: selected ? tokens.accent : tokens.cardBorder,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.storage,
                    size: 17,
                    color: selected ? tokens.accent : tokens.textSecondary,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Tooltip(
                      message: disk.mountPoint,
                      child: Text(
                        disk.mountPoint.isEmpty
                            ? kUnknownDevice
                            : disk.mountPoint,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  _DiskTags(disk: disk),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    formatPercent(percent),
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      fontFeatures: kTabularFigures,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              ProgressBar(value: percent, color: tokens.diskReadColor, height: 6),
              const SizedBox(height: AppSpacing.xs),
              Text(
                '${disk.fileSystem.isEmpty ? kUnknownDevice : disk.fileSystem} · '
                '${formatBytes(disk.usedBytes)} / ${formatBytes(disk.totalBytes)}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: tokens.textSecondary,
                  fontFeatures: kTabularFigures,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DiskTags extends StatelessWidget {
  const _DiskTags({required this.disk});

  final DiskSnapshot disk;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final tags = <String>[
      if (disk.isPseudo) kPseudoFsTag,
      if (disk.isDuplicate) kDuplicateMountTag,
      if (disk.isReadOnly) kReadOnlyTag,
      if (disk.isRemovable) kRemovableTag,
    ];
    if (tags.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: AppSpacing.xs,
      runSpacing: AppSpacing.xs,
      children: [
        for (final tag in tags)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: tokens.track,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Text(
              tag,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: tokens.textSecondary,
              ),
            ),
          ),
      ],
    );
  }
}
