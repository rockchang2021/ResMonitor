import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/formatters.dart';
import '../../core/strings.dart';
import '../../core/theme/app_theme.dart';
import '../../state/monitor_controller.dart';
import '../../state/settings.dart';
import '../pages/cpu_page.dart';
import '../pages/disk_page.dart';
import '../pages/gpu_page.dart';
import '../pages/memory_page.dart';
import '../pages/network_page.dart';
import '../pages/overview_page.dart';
import '../pages/processes_page.dart';
import '../pages/settings_page.dart';
import '../widgets/dashboard_widgets.dart';

enum AppPage {
  overview(kNavOverview, kPageOverviewSubtitle, Icons.dashboard_outlined),
  cpu(kNavCpu, kPageCpuSubtitle, Icons.memory),
  memory(kNavMemory, kPageMemorySubtitle, Icons.developer_board),
  disk(kNavDisk, kPageDiskSubtitle, Icons.storage),
  gpu(kNavGpu, kPageGpuSubtitle, Icons.videocam_outlined),
  network(kNavNetwork, kPageNetworkSubtitle, Icons.network_check),
  processes(kNavProcesses, kPageProcessesSubtitle, Icons.list_alt),
  settings(kNavSettings, kPageSettingsSubtitle, Icons.settings_outlined);

  const AppPage(this.label, this.subtitle, this.icon);

  final String label;
  final String subtitle;
  final IconData icon;
}

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  AppPage _page = AppPage.overview;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final settingsState = ref.watch(settingsControllerProvider);
    final controller = ref.watch(monitorControllerProvider);
    final settings = settingsState.settings;

    return Scaffold(
      backgroundColor: tokens.pageBackground,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final expanded = constraints.maxWidth >= AppLayout.expandedBreakpoint;
          return Row(
            children: [
              _Sidebar(
                expanded: expanded,
                selected: _page,
                themePreference: settings.themePreference,
                controller: controller,
                onSelect: (page) => setState(() => _page = page),
              ),
              Expanded(
                child: Column(
                  children: [
                    _TopBar(page: _page, controller: controller),
                    Expanded(
                      child: Column(
                        children: [
                          ListenableBuilder(
                            listenable: controller,
                            builder: (context, _) {
                              final state = controller.state;
                              if (state.status != MonitorStatus.stale) {
                                return const SizedBox.shrink();
                              }
                              final sampledAt = state.lastSuccessSampledAtUnixMs;
                              final detail = sampledAt == null
                                  ? null
                                  : '$kLastSuccessLabel ${formatClock(DateTime.fromMillisecondsSinceEpoch(sampledAt))}';
                              return Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  AppSpacing.page,
                                  AppSpacing.md,
                                  AppSpacing.page,
                                  0,
                                ),
                                child: StatusBanner(
                                  title: kStaleBannerTitle,
                                  message: state.lastError ?? kReasonUnknown,
                                  detail: detail,
                                  onRetry: controller.retry,
                                ),
                              );
                            },
                          ),
                          Expanded(child: _buildPage(_page)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildPage(AppPage page) {
    return switch (page) {
      AppPage.overview => const OverviewPage(),
      AppPage.cpu => const CpuPage(),
      AppPage.memory => const MemoryPage(),
      AppPage.disk => const DiskPage(),
      AppPage.gpu => const GpuPage(),
      AppPage.network => const NetworkPage(),
      AppPage.processes => const ProcessesPage(),
      AppPage.settings => const SettingsPage(),
    };
  }
}

class _Sidebar extends ConsumerWidget {
  const _Sidebar({
    required this.expanded,
    required this.selected,
    required this.themePreference,
    required this.controller,
    required this.onSelect,
  });

  final bool expanded;
  final AppPage selected;
  final ThemePreference themePreference;
  final MonitorController controller;
  final ValueChanged<AppPage> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = AppTokens.of(context);
    final width = expanded
        ? AppLayout.sidebarExpandedWidth
        : AppLayout.sidebarRailWidth;
    return Container(
      width: width,
      decoration: BoxDecoration(
        color: tokens.cardBackground,
        border: Border(right: BorderSide(color: tokens.cardBorder)),
      ),
      child: Column(
        children: [
          SizedBox(
            height: 72,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: expanded ? 18 : 0),
              child: Row(
                mainAxisAlignment: expanded
                    ? MainAxisAlignment.start
                    : MainAxisAlignment.center,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: tokens.accent.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(AppRadius.control),
                    ),
                    child: Icon(
                      Icons.monitor_heart_outlined,
                      size: 19,
                      color: tokens.accent,
                    ),
                  ),
                  if (expanded) ...[
                    const SizedBox(width: AppSpacing.sm),
                    Flexible(
                      child: Text(
                        kAppTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: tokens.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: Column(
                children: [
                  for (final page in AppPage.values)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                      child: _NavItem(
                        page: page,
                        expanded: expanded,
                        selected: page == selected,
                        onTap: () => onSelect(page),
                      ),
                    ),
                ],
              ),
            ),
          ),
          ListenableBuilder(
            listenable: controller,
            builder: (context, _) {
              return Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  children: [
                    if (expanded) ...[
                      StatusIndicator(state: controller.state),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                    _ThemeToggle(
                      expanded: expanded,
                      preference: themePreference,
                      onCycle: () {
                        final values = ThemePreference.values;
                        final next = values[
                            (values.indexOf(themePreference) + 1) % values.length];
                        final settings = ref
                            .read(settingsControllerProvider)
                            .settings;
                        ref
                            .read(settingsControllerProvider.notifier)
                            .update(settings.copyWith(themePreference: next));
                      },
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.page,
    required this.expanded,
    required this.selected,
    required this.onTap,
  });

  final AppPage page;
  final bool expanded;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final content = Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.control),
        child: Container(
          height: 42,
          padding: EdgeInsets.symmetric(horizontal: expanded ? AppSpacing.md : 0),
          decoration: BoxDecoration(
            color: selected
                ? tokens.accent.withValues(alpha: 0.14)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
          child: Row(
            mainAxisAlignment: expanded
                ? MainAxisAlignment.start
                : MainAxisAlignment.center,
            children: [
              Icon(
                page.icon,
                size: 20,
                color: selected ? tokens.accent : tokens.textSecondary,
              ),
              if (expanded) ...[
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    page.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: selected ? tokens.accent : tokens.textSecondary,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    return Tooltip(
      message: expanded ? '' : page.label,
      child: Semantics(
        button: true,
        selected: selected,
        label: page.label,
        child: KeyedSubtree(key: Key('nav-${page.name}'), child: content),
      ),
    );
  }
}

class _ThemeToggle extends StatelessWidget {
  const _ThemeToggle({
    required this.expanded,
    required this.preference,
    required this.onCycle,
  });

  final bool expanded;
  final ThemePreference preference;
  final VoidCallback onCycle;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final icon = switch (preference) {
      ThemePreference.system => Icons.brightness_auto_outlined,
      ThemePreference.light => Icons.light_mode_outlined,
      ThemePreference.dark => Icons.dark_mode_outlined,
    };
    return Tooltip(
      message: '$kSettingsTheme：${preference.label}',
      child: InkWell(
        onTap: onCycle,
        borderRadius: BorderRadius.circular(AppRadius.control),
        child: Container(
          height: 38,
          width: double.infinity,
          padding: EdgeInsets.symmetric(horizontal: expanded ? AppSpacing.sm : 0),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.control),
            border: Border.all(color: tokens.cardBorder),
          ),
          child: Row(
            mainAxisAlignment: expanded
                ? MainAxisAlignment.start
                : MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: tokens.textSecondary),
              if (expanded) ...[
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    preference.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.page, required this.controller});

  final AppPage page;
  final MonitorController controller;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.page,
        vertical: AppSpacing.md,
      ),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: tokens.cardBorder)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  page.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: tokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  page.subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: tokens.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.lg),
          ListenableBuilder(
            listenable: controller,
            builder: (context, _) => StatusIndicator(state: controller.state),
          ),
        ],
      ),
    );
  }
}
