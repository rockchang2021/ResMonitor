import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/strings.dart';
import '../core/theme/app_theme.dart';
import '../state/settings.dart';
import 'shell/app_shell.dart';

class PulseMonitorApp extends ConsumerWidget {
  const PulseMonitorApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preference = ref.watch(
      settingsControllerProvider.select((s) => s.settings.themePreference),
    );
    return MaterialApp(
      title: kAppTitle,
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(Brightness.light),
      darkTheme: buildAppTheme(Brightness.dark),
      themeMode: preference.themeMode,
      home: const AppShell(),
    );
  }
}
