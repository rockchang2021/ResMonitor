import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/strings.dart';
import '../../core/theme/app_theme.dart';
import '../../state/settings.dart';
import '../widgets/dashboard_widgets.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settingsState = ref.watch(settingsControllerProvider);
    final settings = settingsState.settings;
    final notifier = ref.read(settingsControllerProvider.notifier);
    final tokens = AppTokens.of(context);

    Future<void> update(MonitorSettings next) => notifier.update(next);

    return PageBody(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (settingsState.persistenceError != null) ...[
            StatusBanner(
              title: settingsState.persistenceError!,
              message: kSettingsSaveFailed,
              isError: false,
            ),
            const SizedBox(height: AppSpacing.lg),
          ],
          SectionCard(
            title: kSettingsAppearance,
            icon: Icons.palette_outlined,
            child: _SettingBlock(
              label: kSettingsTheme,
              child: Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  for (final value in ThemePreference.values)
                    ChoiceChip(
                      label: Text(value.label),
                      selected: settings.themePreference == value,
                      onSelected: (_) => update(
                        settings.copyWith(themePreference: value),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          SectionCard(
            title: kSettingsSampling,
            icon: Icons.tune,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SettingBlock(
                  label: kSettingsSampleInterval,
                  child: Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.xs,
                    children: [
                      for (final ms in MonitorSettings.allowedIntervalsMs)
                        ChoiceChip(
                          label: Text(sampleIntervalLabel(ms)),
                          selected: settings.sampleIntervalMs == ms,
                          onSelected: (_) => update(
                            settings.copyWith(sampleIntervalMs: ms),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                _SettingBlock(
                  label: kSettingsHistoryWindow,
                  child: Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.xs,
                    children: [
                      for (final seconds
                          in MonitorSettings.allowedHistoryWindowsSeconds)
                        ChoiceChip(
                          label: Text(historyWindowLabel(seconds)),
                          selected: settings.historyWindowSeconds == seconds,
                          onSelected: (_) => update(
                            settings.copyWith(historyWindowSeconds: seconds),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          SectionCard(
            title: kSettingsDisplay,
            icon: Icons.visibility_outlined,
            child: Column(
              children: [
                Material(
                  color: Colors.transparent,
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(kSettingsIncludeLoopback),
                    value: settings.includeLoopbackInTotals,
                    onChanged: (value) => update(
                      settings.copyWith(includeLoopbackInTotals: value),
                    ),
                  ),
                ),
                Divider(height: 1, color: tokens.cardBorder),
                Material(
                  color: Colors.transparent,
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(kSettingsShowAllMounts),
                    subtitle: const Text(kSettingsShowAllMountsHint),
                    value: settings.showAllMounts,
                    onChanged: (value) =>
                        update(settings.copyWith(showAllMounts: value)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          SectionCard(
            title: kSettingsAbout,
            icon: Icons.info_outline,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(kSettingsVersion),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  kSettingsMetricsNote,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: tokens.textSecondary,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  kSettingsPrivacyNote,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: tokens.textSecondary,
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

class _SettingBlock extends StatelessWidget {
  const _SettingBlock({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: tokens.textSecondary,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        child,
      ],
    );
  }
}
