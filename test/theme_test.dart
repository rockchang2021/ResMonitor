import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulse_monitor/core/theme/app_theme.dart';
import 'package:pulse_monitor/state/settings.dart';

void main() {
  test('浅色与深色主题注册 token 且明暗可读', () {
    final light = buildAppTheme(Brightness.light);
    final dark = buildAppTheme(Brightness.dark);

    expect(light.brightness, Brightness.light);
    expect(dark.brightness, Brightness.dark);
    expect(light.extension<AppTokens>(), same(AppTokens.light));
    expect(dark.extension<AppTokens>(), same(AppTokens.dark));
    expect(AppTokens.light.pageBackground, const Color(0xFFF5F6FA));
    expect(AppTokens.light.cardBackground, const Color(0xFFFFFFFF));
    expect(AppTokens.dark.pageBackground, const Color(0xFF111318));
    expect(AppTokens.dark.cardBackground, const Color(0xFF1A1D24));
    expect(light.scaffoldBackgroundColor, AppTokens.light.pageBackground);
    expect(dark.scaffoldBackgroundColor, AppTokens.dark.pageBackground);
    expect(light.colorScheme.brightness, Brightness.light);
    expect(dark.colorScheme.brightness, Brightness.dark);
    expect(light.textTheme.bodyMedium?.fontFamilyFallback, contains('Noto Sans CJK SC'));
    expect(kTabularFigures, isNotEmpty);
  });

  test('主题模式映射到 ThemeMode', () {
    expect(ThemePreference.system.themeMode, ThemeMode.system);
    expect(ThemePreference.light.themeMode, ThemeMode.light);
    expect(ThemePreference.dark.themeMode, ThemeMode.dark);
  });
}
