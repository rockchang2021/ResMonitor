import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';

import 'core/strings.dart';
import 'core/theme/app_theme.dart';
import 'src/rust/frb_generated.dart';
import 'state/settings.dart';
import 'ui/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await RustLib.init();

  final prefs = await SharedPreferences.getInstance();
  final store = SharedPreferencesSettingsStore(prefs);
  final initialSettings = await store.load();

  runApp(
    ProviderScope(
      overrides: [
        settingsStoreProvider.overrideWithValue(store),
        initialSettingsProvider.overrideWithValue(initialSettings),
      ],
      child: const PulseMonitorApp(),
    ),
  );

  await _configureWindow();
}

Future<void> _configureWindow() async {
  try {
    final window = WindowManager.instance.getCurrent();
    if (window == null) return;
    window.title = kAppTitle;
    window.setSize(
      const Size(
        AppLayout.defaultWindowWidth,
        AppLayout.defaultWindowHeight,
      ).toNative(),
      false,
    );
    window.minimumSize = const Size(
      AppLayout.minWindowWidth,
      AppLayout.minWindowHeight,
    ).toNative();
    window.center();
    window.show();
  } catch (error) {
    debugPrint('窗口初始化失败：$error');
  }
}
