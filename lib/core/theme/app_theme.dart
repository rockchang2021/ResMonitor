import 'package:material_ui/material_ui.dart';

/// 设计 token。页面只引用这里与 ThemeData，不硬编码颜色与圆角。
@immutable
class AppTokens extends ThemeExtension<AppTokens> {
  const AppTokens({
    required this.pageBackground,
    required this.cardBackground,
    required this.cardBorder,
    required this.track,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.accent,
    required this.success,
    required this.warning,
    required this.danger,
    required this.cpuColor,
    required this.memoryColor,
    required this.netDownColor,
    required this.netUpColor,
    required this.diskReadColor,
    required this.diskWriteColor,
    required this.gpuColor,
  });

  final Color pageBackground;
  final Color cardBackground;
  final Color cardBorder;
  final Color track;
  final Color textPrimary;
  final Color textSecondary;
  final Color textTertiary;
  final Color accent;
  final Color success;
  final Color warning;
  final Color danger;
  final Color cpuColor;
  final Color memoryColor;
  final Color netDownColor;
  final Color netUpColor;
  final Color diskReadColor;
  final Color diskWriteColor;
  final Color gpuColor;

  static const AppTokens light = AppTokens(
    pageBackground: Color(0xFFF5F6FA),
    cardBackground: Color(0xFFFFFFFF),
    cardBorder: Color(0xFFE7E9F0),
    track: Color(0xFFE9EBF2),
    textPrimary: Color(0xFF14161C),
    textSecondary: Color(0xFF5E6475),
    textTertiary: Color(0xFF8A90A0),
    accent: Color(0xFF5B6CFF),
    success: Color(0xFF1DA97A),
    warning: Color(0xFFD98A0B),
    danger: Color(0xFFD64545),
    cpuColor: Color(0xFF5B6CFF),
    memoryColor: Color(0xFF8B5CF6),
    netDownColor: Color(0xFF4B7BFF),
    netUpColor: Color(0xFF16A6A0),
    diskReadColor: Color(0xFFF59E0B),
    diskWriteColor: Color(0xFF3B82F6),
    gpuColor: Color(0xFF10B981),
  );

  static const AppTokens dark = AppTokens(
    pageBackground: Color(0xFF111318),
    cardBackground: Color(0xFF1A1D24),
    cardBorder: Color(0xFF282C37),
    track: Color(0xFF2A2F3B),
    textPrimary: Color(0xFFF2F4F8),
    textSecondary: Color(0xFFA8AFBF),
    textTertiary: Color(0xFF737B8D),
    accent: Color(0xFF8B96FF),
    success: Color(0xFF3BC99A),
    warning: Color(0xFFF0A93B),
    danger: Color(0xFFEF6B6B),
    cpuColor: Color(0xFF8B96FF),
    memoryColor: Color(0xFFA78BFA),
    netDownColor: Color(0xFF7CA2FF),
    netUpColor: Color(0xFF3CC7C1),
    diskReadColor: Color(0xFFF7B84B),
    diskWriteColor: Color(0xFF6BA6FF),
    gpuColor: Color(0xFF3DD6A3),
  );

  static AppTokens of(BuildContext context) {
    final tokens = Theme.of(context).extension<AppTokens>();
    assert(tokens != null, 'AppTokens 未注册到 ThemeData.extensions');
    return tokens ??
        (Theme.of(context).brightness == Brightness.dark ? dark : light);
  }

  @override
  AppTokens copyWith({
    Color? pageBackground,
    Color? cardBackground,
    Color? cardBorder,
    Color? track,
    Color? textPrimary,
    Color? textSecondary,
    Color? textTertiary,
    Color? accent,
    Color? success,
    Color? warning,
    Color? danger,
    Color? cpuColor,
    Color? memoryColor,
    Color? netDownColor,
    Color? netUpColor,
    Color? diskReadColor,
    Color? diskWriteColor,
    Color? gpuColor,
  }) {
    return AppTokens(
      pageBackground: pageBackground ?? this.pageBackground,
      cardBackground: cardBackground ?? this.cardBackground,
      cardBorder: cardBorder ?? this.cardBorder,
      track: track ?? this.track,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textTertiary: textTertiary ?? this.textTertiary,
      accent: accent ?? this.accent,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      danger: danger ?? this.danger,
      cpuColor: cpuColor ?? this.cpuColor,
      memoryColor: memoryColor ?? this.memoryColor,
      netDownColor: netDownColor ?? this.netDownColor,
      netUpColor: netUpColor ?? this.netUpColor,
      diskReadColor: diskReadColor ?? this.diskReadColor,
      diskWriteColor: diskWriteColor ?? this.diskWriteColor,
      gpuColor: gpuColor ?? this.gpuColor,
    );
  }

  @override
  AppTokens lerp(covariant AppTokens? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t) ?? b;
    return AppTokens(
      pageBackground: mix(pageBackground, other.pageBackground),
      cardBackground: mix(cardBackground, other.cardBackground),
      cardBorder: mix(cardBorder, other.cardBorder),
      track: mix(track, other.track),
      textPrimary: mix(textPrimary, other.textPrimary),
      textSecondary: mix(textSecondary, other.textSecondary),
      textTertiary: mix(textTertiary, other.textTertiary),
      accent: mix(accent, other.accent),
      success: mix(success, other.success),
      warning: mix(warning, other.warning),
      danger: mix(danger, other.danger),
      cpuColor: mix(cpuColor, other.cpuColor),
      memoryColor: mix(memoryColor, other.memoryColor),
      netDownColor: mix(netDownColor, other.netDownColor),
      netUpColor: mix(netUpColor, other.netUpColor),
      diskReadColor: mix(diskReadColor, other.diskReadColor),
      diskWriteColor: mix(diskWriteColor, other.diskWriteColor),
      gpuColor: mix(gpuColor, other.gpuColor),
    );
  }
}

class AppRadius {
  static const double card = 20;
  static const double control = 12;
  static const double pill = 999;
}

class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double page = 24;
  static const double pageNarrow = 16;
}

class AppLayout {
  static const double minWindowWidth = 900;
  static const double minWindowHeight = 640;
  static const double defaultWindowWidth = 1280;
  static const double defaultWindowHeight = 820;
  static const double sidebarExpandedWidth = 220;
  static const double sidebarRailWidth = 76;
  static const double expandedBreakpoint = 1200;
}

const List<String> kFontFallback = [
  'Noto Sans CJK SC',
  'Noto Sans SC',
  'PingFang SC',
  'Microsoft YaHei',
  'sans-serif',
];

const List<FontFeature> kTabularFigures = [FontFeature.tabularFigures()];

ThemeData buildAppTheme(Brightness brightness) {
  final tokens = brightness == Brightness.dark
      ? AppTokens.dark
      : AppTokens.light;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: tokens.accent,
        brightness: brightness,
      ).copyWith(
        surface: tokens.cardBackground,
        onSurface: tokens.textPrimary,
        primary: tokens.accent,
        error: tokens.danger,
      );

  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: tokens.pageBackground,
    fontFamilyFallback: kFontFallback,
    visualDensity: VisualDensity.standard,
  );

  return base.copyWith(
    extensions: [tokens],
    textTheme: base.textTheme.apply(
      bodyColor: tokens.textPrimary,
      displayColor: tokens.textPrimary,
      fontFamilyFallback: kFontFallback,
    ),
    dividerTheme: DividerThemeData(color: tokens.cardBorder, thickness: 1),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 350),
      decoration: BoxDecoration(
        color: brightness == Brightness.dark
            ? const Color(0xFF303542)
            : const Color(0xFF242833),
        borderRadius: BorderRadius.circular(8),
      ),
      textStyle: const TextStyle(
        color: Colors.white,
        fontSize: 12,
        height: 1.35,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    ),
    splashFactory: NoSplash.splashFactory,
  );
}
