/// 应用设置模型、持久化存储与控制器。
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/strings.dart';

enum ThemePreference { system, light, dark }

extension ThemePreferenceX on ThemePreference {
  ThemeMode get themeMode => switch (this) {
    ThemePreference.system => ThemeMode.system,
    ThemePreference.light => ThemeMode.light,
    ThemePreference.dark => ThemeMode.dark,
  };

  String get label => switch (this) {
    ThemePreference.system => kThemeSystem,
    ThemePreference.light => kThemeLight,
    ThemePreference.dark => kThemeDark,
  };

  String get storageValue => name;
}

class MonitorSettings {
  const MonitorSettings({
    required this.themePreference,
    required this.sampleIntervalMs,
    required this.historyWindowSeconds,
    required this.includeLoopbackInTotals,
    required this.showAllMounts,
  });

  static const List<int> allowedIntervalsMs = [500, 1000, 2000, 5000];
  static const List<int> allowedHistoryWindowsSeconds = [60, 300];

  static const MonitorSettings defaults = MonitorSettings(
    themePreference: ThemePreference.system,
    sampleIntervalMs: 1000,
    historyWindowSeconds: 60,
    includeLoopbackInTotals: false,
    showAllMounts: false,
  );

  final ThemePreference themePreference;
  final int sampleIntervalMs;
  final int historyWindowSeconds;
  final bool includeLoopbackInTotals;
  final bool showAllMounts;

  MonitorSettings copyWith({
    ThemePreference? themePreference,
    int? sampleIntervalMs,
    int? historyWindowSeconds,
    bool? includeLoopbackInTotals,
    bool? showAllMounts,
  }) {
    return MonitorSettings(
      themePreference: themePreference ?? this.themePreference,
      sampleIntervalMs: sampleIntervalMs ?? this.sampleIntervalMs,
      historyWindowSeconds: historyWindowSeconds ?? this.historyWindowSeconds,
      includeLoopbackInTotals:
          includeLoopbackInTotals ?? this.includeLoopbackInTotals,
      showAllMounts: showAllMounts ?? this.showAllMounts,
    );
  }

  /// 对来自存储的值做校验，非法值回退默认。
  static MonitorSettings sanitized({
    ThemePreference? themePreference,
    int? sampleIntervalMs,
    int? historyWindowSeconds,
    bool? includeLoopbackInTotals,
    bool? showAllMounts,
  }) {
    return MonitorSettings(
      themePreference: themePreference ?? defaults.themePreference,
      sampleIntervalMs: allowedIntervalsMs.contains(sampleIntervalMs)
          ? sampleIntervalMs!
          : defaults.sampleIntervalMs,
      historyWindowSeconds: allowedHistoryWindowsSeconds.contains(historyWindowSeconds)
          ? historyWindowSeconds!
          : defaults.historyWindowSeconds,
      includeLoopbackInTotals:
          includeLoopbackInTotals ?? defaults.includeLoopbackInTotals,
      showAllMounts: showAllMounts ?? defaults.showAllMounts,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MonitorSettings &&
          themePreference == other.themePreference &&
          sampleIntervalMs == other.sampleIntervalMs &&
          historyWindowSeconds == other.historyWindowSeconds &&
          includeLoopbackInTotals == other.includeLoopbackInTotals &&
          showAllMounts == other.showAllMounts;

  @override
  int get hashCode => Object.hash(
    themePreference,
    sampleIntervalMs,
    historyWindowSeconds,
    includeLoopbackInTotals,
    showAllMounts,
  );
}

abstract class SettingsStore {
  Future<MonitorSettings> load();

  Future<void> save(MonitorSettings settings);
}

class InMemorySettingsStore implements SettingsStore {
  InMemorySettingsStore([this._settings = MonitorSettings.defaults]);

  MonitorSettings _settings;
  bool failWrites = false;

  @override
  Future<MonitorSettings> load() async => _settings;

  @override
  Future<void> save(MonitorSettings settings) async {
    if (failWrites) {
      throw const _SettingsPersistenceException();
    }
    _settings = settings;
  }
}

class _SettingsPersistenceException implements Exception {
  const _SettingsPersistenceException();
}

class SharedPreferencesSettingsStore implements SettingsStore {
  SharedPreferencesSettingsStore(this._prefs);

  static const _themeKey = 'settings.theme';
  static const _intervalKey = 'settings.sample_interval_ms';
  static const _windowKey = 'settings.history_window_seconds';
  static const _loopbackKey = 'settings.include_loopback';
  static const _mountsKey = 'settings.show_all_mounts';

  final SharedPreferences _prefs;

  @override
  Future<MonitorSettings> load() async {
    ThemePreference? theme;
    final rawTheme = _prefs.getString(_themeKey);
    for (final value in ThemePreference.values) {
      if (value.name == rawTheme) theme = value;
    }
    return MonitorSettings.sanitized(
      themePreference: theme,
      sampleIntervalMs: _prefs.containsKey(_intervalKey)
          ? _prefs.getInt(_intervalKey)
          : null,
      historyWindowSeconds: _prefs.containsKey(_windowKey)
          ? _prefs.getInt(_windowKey)
          : null,
      includeLoopbackInTotals: _prefs.getBool(_loopbackKey),
      showAllMounts: _prefs.getBool(_mountsKey),
    );
  }

  @override
  Future<void> save(MonitorSettings settings) async {
    await _prefs.setString(_themeKey, settings.themePreference.name);
    await _prefs.setInt(_intervalKey, settings.sampleIntervalMs);
    await _prefs.setInt(_windowKey, settings.historyWindowSeconds);
    await _prefs.setBool(_loopbackKey, settings.includeLoopbackInTotals);
    await _prefs.setBool(_mountsKey, settings.showAllMounts);
  }
}

class SettingsState {
  const SettingsState({required this.settings, this.persistenceError});

  final MonitorSettings settings;
  final String? persistenceError;
}

final settingsStoreProvider = Provider<SettingsStore>((ref) {
  throw UnimplementedError('settingsStoreProvider 需要在应用根部覆盖');
});

final initialSettingsProvider = Provider<MonitorSettings>(
  (ref) => MonitorSettings.defaults,
);

class SettingsController extends Notifier<SettingsState> {
  late SettingsStore _store;

  @override
  SettingsState build() {
    _store = ref.watch(settingsStoreProvider);
    final initial = ref.watch(initialSettingsProvider);
    return SettingsState(settings: initial);
  }

  Future<void> update(MonitorSettings next) async {
    final validated = MonitorSettings.sanitized(
      themePreference: next.themePreference,
      sampleIntervalMs: next.sampleIntervalMs,
      historyWindowSeconds: next.historyWindowSeconds,
      includeLoopbackInTotals: next.includeLoopbackInTotals,
      showAllMounts: next.showAllMounts,
    );
    state = SettingsState(settings: validated);
    try {
      await _store.save(validated);
      if (state.settings == validated) {
        state = SettingsState(settings: validated);
      }
    } catch (_) {
      if (state.settings == validated) {
        state = SettingsState(
          settings: validated,
          persistenceError: kSettingsSaveFailed,
        );
      }
    }
  }

  void clearPersistenceError() {
    if (state.persistenceError != null) {
      state = SettingsState(settings: state.settings);
    }
  }
}

final settingsControllerProvider =
    NotifierProvider<SettingsController, SettingsState>(SettingsController.new);
