import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pulse_monitor/core/strings.dart';
import 'package:pulse_monitor/state/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('MonitorSettings', () {
    test('默认值符合契约', () {
      const d = MonitorSettings.defaults;
      expect(d.themePreference, ThemePreference.system);
      expect(d.sampleIntervalMs, 1000);
      expect(d.historyWindowSeconds, 60);
      expect(d.includeLoopbackInTotals, isFalse);
      expect(d.showAllMounts, isFalse);
    });

    test('非法间隔、窗口与主题回退默认', () {
      final sanitized = MonitorSettings.sanitized(
        sampleIntervalMs: 123,
        historyWindowSeconds: 42,
        includeLoopbackInTotals: true,
        showAllMounts: true,
      );
      expect(sanitized.sampleIntervalMs, 1000);
      expect(sanitized.historyWindowSeconds, 60);
      expect(sanitized.includeLoopbackInTotals, isTrue);
      expect(sanitized.showAllMounts, isTrue);
      expect(sanitized.themePreference, ThemePreference.system);
      expect(MonitorSettings.sanitized(sampleIntervalMs: 5000).sampleIntervalMs, 5000);
      expect(MonitorSettings.sanitized(historyWindowSeconds: 300).historyWindowSeconds, 300);
    });
  });

  group('SharedPreferencesSettingsStore', () {
    test('保存后可被新实例读取', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final store = SharedPreferencesSettingsStore(prefs);
      const saved = MonitorSettings(
        themePreference: ThemePreference.dark,
        sampleIntervalMs: 2000,
        historyWindowSeconds: 300,
        includeLoopbackInTotals: true,
        showAllMounts: true,
      );
      await store.save(saved);

      final prefsAgain = await SharedPreferences.getInstance();
      final loaded = await SharedPreferencesSettingsStore(prefsAgain).load();
      expect(loaded, saved);
    });

    test('存储中的非法值回退默认', () async {
      SharedPreferences.setMockInitialValues({
        'settings.theme': 'neon',
        'settings.sample_interval_ms': 12345,
        'settings.history_window_seconds': 999,
      });
      final prefs = await SharedPreferences.getInstance();
      final loaded = await SharedPreferencesSettingsStore(prefs).load();
      expect(loaded, MonitorSettings.defaults);
    });
  });

  group('SettingsController', () {
    test('修改立即生效并持久化', () async {
      final store = InMemorySettingsStore();
      final container = ProviderContainer(
        overrides: [settingsStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);
      final notifier = container.read(settingsControllerProvider.notifier);
      expect(container.read(settingsControllerProvider).settings, MonitorSettings.defaults);

      final next = MonitorSettings.defaults.copyWith(
        themePreference: ThemePreference.dark,
        sampleIntervalMs: 500,
      );
      await notifier.update(next);
      expect(container.read(settingsControllerProvider).settings, next);
      expect(container.read(settingsControllerProvider).persistenceError, isNull);
      expect(await store.load(), next);
    });

    test('存储失败保留会话值并给出非阻塞提示', () async {
      final store = InMemorySettingsStore()..failWrites = true;
      final container = ProviderContainer(
        overrides: [settingsStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);
      final notifier = container.read(settingsControllerProvider.notifier);
      final next = MonitorSettings.defaults.copyWith(showAllMounts: true);
      await notifier.update(next);

      final state = container.read(settingsControllerProvider);
      expect(state.settings, next);
      expect(state.persistenceError, kSettingsSaveFailed);
      expect(await store.load(), MonitorSettings.defaults);
    });
  });
}
