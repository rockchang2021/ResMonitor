import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulse_monitor/core/theme/app_theme.dart';
import 'package:pulse_monitor/state/monitor_controller.dart';
import 'package:pulse_monitor/state/settings.dart';
import 'package:pulse_monitor/ui/app.dart';

import 'fakes.dart';

class PumpedApp {
  PumpedApp({required this.store, required this.scheduler});

  final InMemorySettingsStore store;
  final ManualScheduler scheduler;
}

/// 启动完整应用（或单个页面），使用 Fake Repository 与手动调度器。
Future<PumpedApp> pumpMonitorApp(
  WidgetTester tester, {
  required FakeMonitorRepository repository,
  MonitorSettings settings = MonitorSettings.defaults,
  InMemorySettingsStore? store,
  Size size = const Size(1280, 820),
  Widget? home,
  bool settleInitial = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final scheduler = ManualScheduler();
  final effectiveStore = store ?? InMemorySettingsStore(settings);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        monitorRepositoryProvider.overrideWithValue(repository),
        settingsStoreProvider.overrideWithValue(effectiveStore),
        initialSettingsProvider.overrideWithValue(settings),
        pollSchedulerProvider.overrideWithValue(scheduler),
      ],
      child: home == null
          ? const PulseMonitorApp()
          : MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: buildAppTheme(Brightness.light),
              home: Scaffold(body: home),
            ),
    ),
  );
  if (settleInitial) {
    await settle(tester);
  }
  return PumpedApp(store: effectiveStore, scheduler: scheduler);
}

/// 等待首轮异步采样完成（不使用 pumpAndSettle，避免加载动画阻塞）。
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

/// 触发手动调度器中挂起的下一次轮询。
Future<void> firePoll(WidgetTester tester, ManualScheduler scheduler) async {
  final callback = scheduler.callback;
  scheduler.callback = null;
  callback?.call();
  await settle(tester);
}
