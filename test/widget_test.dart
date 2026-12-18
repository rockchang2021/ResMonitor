import 'package:flutter_test/flutter_test.dart';
import 'package:pulse_monitor/core/strings.dart';
import 'package:pulse_monitor/ui/app.dart';
import 'package:pulse_monitor/ui/pages/overview_page.dart';
import 'package:pulse_monitor/ui/shell/app_shell.dart';

import 'support/fakes.dart';
import 'support/harness.dart';

void main() {
  testWidgets('app skeleton renders shell and overview', (WidgetTester tester) async {
    final repository = FakeMonitorRepository();
    await pumpMonitorApp(tester, repository: repository);
    expect(find.byType(PulseMonitorApp), findsOneWidget);
    expect(find.byType(AppShell), findsOneWidget);
    expect(find.byType(OverviewPage), findsOneWidget);
    expect(find.text(kNavOverview), findsWidgets);
    expect(find.text(kStatusLive), findsWidgets);
  });
}
