import 'package:material_ui/material_ui.dart';

import '../../core/format/formatters.dart';
import '../../core/strings.dart';
import '../../core/theme/app_theme.dart';
import '../../state/derived.dart';
import '../../state/monitor_controller.dart';
import '../../src/rust/api/models.dart';
import '../widgets/dashboard_widgets.dart';

enum _ProcessColumn { pid, name, cpu, memory }

class ProcessesPage extends StatelessWidget {
  const ProcessesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return MonitorPageBuilder(
      builder: (context, state, settings, controller) {
        return _ProcessesContent(state: state);
      },
    );
  }
}

class _ProcessesContent extends StatefulWidget {
  const _ProcessesContent({required this.state});

  final MonitorState state;

  @override
  State<_ProcessesContent> createState() => _ProcessesContentState();
}

class _ProcessesContentState extends State<_ProcessesContent> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  _ProcessColumn _sortColumn = _ProcessColumn.cpu;
  bool _ascending = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  int _compare(ProcessSnapshot a, ProcessSnapshot b) {
    int result;
    switch (_sortColumn) {
      case _ProcessColumn.pid:
        result = a.pid.compareTo(b.pid);
        if (!_ascending) result = -result;
      case _ProcessColumn.name:
        result = processNameLabel(a).toLowerCase().compareTo(
          processNameLabel(b).toLowerCase(),
        );
        if (!_ascending) result = -result;
      case _ProcessColumn.cpu:
        result = _compareNullable(a.cpuPercent, b.cpuPercent);
      case _ProcessColumn.memory:
        result = _compareNullable(a.memoryBytes, b.memoryBytes);
    }
    if (result != 0) return result;
    return a.pid.compareTo(b.pid);
  }

  /// 未知值（None）无论升降序都排在最后。
  int _compareNullable(num? a, num? b) {
    if (a == null && b == null) return 0;
    if (a == null) return 1;
    if (b == null) return -1;
    final result = a.compareTo(b);
    return _ascending ? result : -result;
  }

  void _setSort(_ProcessColumn column) {
    setState(() {
      if (_sortColumn == column) {
        _ascending = !_ascending;
      } else {
        _sortColumn = column;
        _ascending = column == _ProcessColumn.name || column == _ProcessColumn.pid;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final snapshot = widget.state.snapshot!;
    final all = snapshot.processes;
    final query = _query.trim().toLowerCase();
    final filtered = all.where((process) {
      if (query.isEmpty) return true;
      final nameMatch = processNameLabel(process).toLowerCase().contains(query);
      final pidMatch = process.pid.toString().startsWith(query);
      return nameMatch || pidMatch;
    }).toList();

    if (filtered.isNotEmpty) {
      filtered.sort(_compare);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final padding = constraints.maxWidth < 1000
            ? AppSpacing.pageNarrow
            : AppSpacing.page;
        return Padding(
          padding: EdgeInsets.all(padding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionCard(
                padding: AppSpacing.lg,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: AppSpacing.lg,
                      runSpacing: AppSpacing.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '${all.length} $kLabelProcessCount',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          kLabelProcessCpuNote,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: tokens.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    SizedBox(
                      height: 40,
                      child: TextField(
                        controller: _searchController,
                        onChanged: (value) => setState(() => _query = value),
                        decoration: InputDecoration(
                          hintText: kLabelSearchProcess,
                          prefixIcon: const Icon(Icons.search, size: 18),
                          isDense: true,
                          filled: true,
                          fillColor: tokens.pageBackground,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppRadius.control),
                            borderSide: BorderSide(color: tokens.cardBorder),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppRadius.control),
                            borderSide: BorderSide(color: tokens.cardBorder),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                            vertical: AppSpacing.sm,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Expanded(
                child: SectionCard(
                  padding: AppSpacing.md,
                  fill: true,
                  child: Column(
                    children: [
                      _HeaderRow(
                        sortColumn: _sortColumn,
                        ascending: _ascending,
                        onSort: _setSort,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Expanded(
                        child: all.isEmpty
                            ? const EmptyState(
                                icon: Icons.list_alt,
                                title: kEmptyProcessesTitle,
                                message: kEmptyProcessesMessage,
                              )
                            : filtered.isEmpty
                            ? const EmptyState(
                                icon: Icons.search_off,
                                title: kNoProcessMatchTitle,
                                message: kNoProcessMatchMessage,
                              )
                            : ListView.separated(
                                itemCount: filtered.length,
                                separatorBuilder: (_, _) =>
                                    Divider(height: 1, color: tokens.cardBorder),
                                itemBuilder: (context, index) =>
                                    _ProcessRow(process: filtered[index]),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _HeaderRow extends StatelessWidget {
  const _HeaderRow({
    required this.sortColumn,
    required this.ascending,
    required this.onSort,
  });

  final _ProcessColumn sortColumn;
  final bool ascending;
  final void Function(_ProcessColumn column) onSort;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        children: [
          _HeaderCell(
            label: kLabelPid,
            column: _ProcessColumn.pid,
            width: 76,
            sortColumn: sortColumn,
            ascending: ascending,
            onSort: onSort,
            tokens: tokens,
          ),
          Expanded(
            child: _HeaderCell(
              label: kLabelName,
              column: _ProcessColumn.name,
              sortColumn: sortColumn,
              ascending: ascending,
              onSort: onSort,
              tokens: tokens,
            ),
          ),
          _HeaderCell(
            label: kLabelCpuPercent,
            column: _ProcessColumn.cpu,
            width: 112,
            sortColumn: sortColumn,
            ascending: ascending,
            onSort: onSort,
            tokens: tokens,
          ),
          _HeaderCell(
            label: kLabelMemoryColumn,
            column: _ProcessColumn.memory,
            width: 120,
            sortColumn: sortColumn,
            ascending: ascending,
            onSort: onSort,
            tokens: tokens,
          ),
        ],
      ),
    );
  }
}

class _HeaderCell extends StatelessWidget {
  const _HeaderCell({
    required this.label,
    required this.column,
    required this.sortColumn,
    required this.ascending,
    required this.onSort,
    required this.tokens,
    this.width,
  });

  final String label;
  final _ProcessColumn column;
  final _ProcessColumn sortColumn;
  final bool ascending;
  final void Function(_ProcessColumn column) onSort;
  final AppTokens tokens;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final active = sortColumn == column;
    final content = InkWell(
      onTap: () => onSort(column),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: 8),
        child: Row(
          mainAxisAlignment: width == null
              ? MainAxisAlignment.start
              : MainAxisAlignment.end,
          children: [
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: active ? tokens.accent : tokens.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 2),
            Icon(
              active
                  ? (ascending ? Icons.arrow_upward : Icons.arrow_downward)
                  : Icons.unfold_more,
              size: 14,
              color: active ? tokens.accent : tokens.textTertiary,
              semanticLabel: active
                  ? (ascending ? '升序' : '降序')
                  : '未排序',
            ),
          ],
        ),
      ),
    );
    final sized = width == null ? content : SizedBox(width: width, child: content);
    return Semantics(
      button: true,
      selected: active,
      label: '按$label排序',
      child: sized,
    );
  }
}

class _ProcessRow extends StatelessWidget {
  const _ProcessRow({required this.process});

  final ProcessSnapshot process;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final name = processNameLabel(process);
    return SizedBox(
      height: 44,
      child: Row(
        children: [
          SizedBox(
            width: 76,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              child: Text(
                '${process.pid}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: tokens.textTertiary,
                  fontFeatures: kTabularFigures,
                ),
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              child: Tooltip(
                message: name,
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ),
          ),
          SizedBox(
            width: 112,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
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
          ),
          SizedBox(
            width: 120,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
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
          ),
        ],
      ),
    );
  }
}
