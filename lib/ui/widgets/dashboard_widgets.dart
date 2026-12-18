import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/formatters.dart';
import '../../core/strings.dart';
import '../../core/theme/app_theme.dart';
import '../../state/monitor_controller.dart';
import '../../state/settings.dart';

/// 滚动页面容器：窄窗口使用更小边距。
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final padding = constraints.maxWidth < 1000
            ? AppSpacing.pageNarrow
            : AppSpacing.page;
        return SingleChildScrollView(
          padding: EdgeInsets.all(padding),
          child: child,
        );
      },
    );
  }
}

class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    this.title,
    this.icon,
    this.trailing,
    this.padding = AppSpacing.xl,
    this.fill = false,
    required this.child,
  });

  final String? title;
  final IconData? icon;
  final Widget? trailing;
  final double padding;
  final bool fill;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return Container(
      decoration: BoxDecoration(
        color: tokens.cardBackground,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: tokens.cardBorder),
      ),
      padding: EdgeInsets.all(padding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (title != null || trailing != null) ...[
            Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 18, color: tokens.textSecondary),
                  const SizedBox(width: AppSpacing.sm),
                ],
                Expanded(
                  child: Text(
                    title ?? '',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: tokens.textPrimary,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: AppSpacing.sm),
                  trailing!,
                ],
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
          ],
          if (fill) Expanded(child: child) else child,
        ],
      ),
    );
  }
}

/// 未知值统一显示 `—`，原因通过 Tooltip 与语义标签提供。
class UnknownValue extends StatelessWidget {
  const UnknownValue({
    super.key,
    required this.text,
    this.reason,
    this.style,
    this.maxLines = 1,
  });

  final String text;
  final String? reason;
  final TextStyle? style;
  final int maxLines;

  bool get isUnknown => text == kUnknownValue;

  @override
  Widget build(BuildContext context) {
    final effectiveStyle = (style ?? const TextStyle()).copyWith(
      fontFeatures: kTabularFigures,
    );
    if (!isUnknown) {
      return Text(
        text,
        style: effectiveStyle,
        maxLines: maxLines,
        overflow: TextOverflow.ellipsis,
      );
    }
    final effectiveReason = reason ?? kReasonUnknown;
    return Tooltip(
      message: effectiveReason,
      child: Semantics(
        label: '未知：$effectiveReason',
        child: Text(kUnknownValue, style: effectiveStyle),
      ),
    );
  }
}

class MetricCard extends StatelessWidget {
  const MetricCard({
    super.key,
    required this.title,
    required this.value,
    this.unit,
    this.icon,
    this.color,
    this.subtitle,
    this.valueReason,
    this.child,
    this.padding = AppSpacing.xl,
  });

  final String title;
  final String value;
  final String? unit;
  final IconData? icon;
  final Color? color;
  final String? subtitle;
  final String? valueReason;
  final Widget? child;
  final double padding;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final accent = color ?? tokens.accent;
    final valueStyle = Theme.of(context).textTheme.headlineMedium?.copyWith(
      fontWeight: FontWeight.w700,
      fontFeatures: kTabularFigures,
      color: tokens.textPrimary,
    );
    return SectionCard(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(AppRadius.control),
                  ),
                  child: Icon(icon, size: 17, color: accent),
                ),
                const SizedBox(width: AppSpacing.sm),
              ],
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: tokens.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                UnknownValue(
                  text: value,
                  reason: valueReason,
                  style: valueStyle,
                ),
                if (unit != null && value != kUnknownValue) ...[
                  const SizedBox(width: AppSpacing.xs),
                  Text(
                    unit!,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              subtitle!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: tokens.textTertiary,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (child != null) ...[
            const SizedBox(height: AppSpacing.md),
            child!,
          ],
        ],
      ),
    );
  }
}

class ProgressBar extends StatelessWidget {
  const ProgressBar({super.key, this.value, required this.color, this.height = 8});

  final double? value;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final fraction = (value == null || !value!.isFinite)
        ? 0.0
        : value!.clamp(0.0, 100.0) / 100.0;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: Container(
        height: height,
        color: tokens.track,
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: fraction,
          child: Container(
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
          ),
        ),
      ),
    );
  }
}

class RingGauge extends StatelessWidget {
  const RingGauge({
    super.key,
    required this.value,
    required this.color,
    this.size = 132,
    this.strokeWidth = 12,
    this.center,
  });

  final double? value;
  final Color color;
  final double size;
  final double strokeWidth;
  final Widget? center;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final label = formatPercent(value);
    return Semantics(
      label: '占用 $label',
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _RingPainter(
            value: value,
            color: color,
            trackColor: tokens.track,
            strokeWidth: strokeWidth,
          ),
          child: Center(
            child: center ??
                Text(
                  label,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontFeatures: kTabularFigures,
                    color: tokens.textPrimary,
                  ),
                ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.value,
    required this.color,
    required this.trackColor,
    required this.strokeWidth,
  });

  final double? value;
  final Color color;
  final Color trackColor;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset(strokeWidth / 2, strokeWidth / 2) &
        Size(size.width - strokeWidth, size.height - strokeWidth);
    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, math.pi * 2, false, trackPaint);

    final fraction = (value == null || !value!.isFinite)
        ? 0.0
        : value!.clamp(0.0, 100.0) / 100.0;
    if (fraction <= 0) return;
    final valuePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * fraction, false, valuePaint);
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) {
    return oldDelegate.value != value ||
        oldDelegate.color != color ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}

class Sparkline extends StatelessWidget {
  const Sparkline({
    super.key,
    required this.values,
    required this.color,
    this.height = 36,
  });

  final List<double?> values;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(painter: _SparklinePainter(values: values, color: color)),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  const _SparklinePainter({required this.values, required this.color});

  final List<double?> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final finite = values.where((v) => v != null && v.isFinite).cast<double>().toList();
    if (finite.length < 2) return;
    var minValue = finite.reduce(math.min);
    var maxValue = finite.reduce(math.max);
    if ((maxValue - minValue).abs() < 1e-9) {
      minValue -= 1;
      maxValue += 1;
    }
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path();
    var started = false;
    final count = values.length;
    final dx = count <= 1 ? 0.0 : size.width / (count - 1);
    for (var i = 0; i < count; i++) {
      final value = values[i];
      if (value == null || !value.isFinite) {
        started = false;
        continue;
      }
      final x = dx * i;
      final y = size.height - ((value - minValue) / (maxValue - minValue)) * size.height;
      if (!started) {
        path.moveTo(x, y);
        started = true;
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter oldDelegate) =>
      oldDelegate.values != values || oldDelegate.color != color;
}

class ChartSeries {
  const ChartSeries({
    required this.label,
    required this.color,
    required this.values,
  });

  final String label;
  final Color color;
  final List<double?> values;
}

class HistoryChart extends StatelessWidget {
  const HistoryChart({
    super.key,
    required this.xValues,
    required this.series,
    this.fixedMaxY,
    this.height = 190,
  });

  final List<int> xValues;
  final List<ChartSeries> series;
  final double? fixedMaxY;
  final double height;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final totalFinite = series.fold<int>(
      0,
      (sum, s) => sum + s.values.where((v) => v != null && v.isFinite).length,
    );
    if (xValues.length < 2 || totalFinite < 2) {
      return SizedBox(
        height: height,
        child: Center(
          child: Text(
            kAccumulatingHistory,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: tokens.textTertiary,
            ),
          ),
        ),
      );
    }

    final minX = xValues.first.toDouble();
    final maxX = xValues.last > xValues.first
        ? xValues.last.toDouble()
        : xValues.first + 1.0;
    double maxData = 0;
    final bars = <LineChartBarData>[];
    for (final entry in series) {
      final spots = <FlSpot>[];
      for (var i = 0; i < xValues.length && i < entry.values.length; i++) {
        final value = entry.values[i];
        if (value == null || !value.isFinite) continue;
        final y = value < 0 ? 0.0 : value;
        if (y > maxData) maxData = y;
        spots.add(FlSpot(xValues[i].toDouble(), y));
      }
      if (spots.isEmpty) continue;
      bars.add(
        LineChartBarData(
          spots: spots,
          color: entry.color,
          barWidth: 2,
          isCurved: false,
          isStrokeCapRound: true,
          dotData: FlDotData(show: spots.length == 1),
          belowBarData: BarAreaData(
            show: true,
            color: entry.color.withValues(alpha: 0.10),
          ),
        ),
      );
    }
    if (bars.isEmpty) {
      return SizedBox(
        height: height,
        child: Center(
          child: Text(
            kAccumulatingHistory,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: tokens.textTertiary,
            ),
          ),
        ),
      );
    }

    final maxY = fixedMaxY ?? math.max(1.0, maxData * 1.15);
    final interval = maxY / 4 <= 0 ? 1.0 : maxY / 4;

    return SizedBox(
      height: height,
      child: LineChart(
        LineChartData(
          minX: minX,
          maxX: maxX,
          minY: 0,
          maxY: maxY,
          lineBarsData: bars,
          titlesData: const FlTitlesData(show: false),
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            horizontalInterval: interval,
            getDrawingHorizontalLine: (_) =>
                FlLine(color: tokens.cardBorder, strokeWidth: 1),
          ),
          borderData: FlBorderData(show: false),
          lineTouchData: const LineTouchData(enabled: false),
        ),
        duration: Duration.zero,
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String message;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return Center(
      child: Padding(
        padding: EdgeInsets.all(compact ? AppSpacing.lg : AppSpacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: compact ? 28 : 40, color: tokens.textTertiary),
            const SizedBox(height: AppSpacing.md),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: tokens.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: tokens.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class StatusIndicator extends StatelessWidget {
  const StatusIndicator({super.key, required this.state});

  final MonitorState state;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final (label, color, icon) = switch (state.status) {
      MonitorStatus.loading => (kStatusLoading, tokens.warning, Icons.sync),
      MonitorStatus.live => (kStatusLive, tokens.success, null),
      MonitorStatus.stale => (kStatusStale, tokens.warning, Icons.warning_amber_rounded),
      MonitorStatus.error => (kStatusError, tokens.danger, Icons.error_outline),
    };
    return Tooltip(
      message: state.lastError ?? label,
      child: Semantics(
        label: '刷新状态：$label',
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon == null)
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                )
              else
                Icon(icon, size: 15, color: color),
              const SizedBox(width: 6),
              Text(
                label,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class StatusBanner extends StatelessWidget {
  const StatusBanner({
    super.key,
    required this.title,
    required this.message,
    this.detail,
    this.isError = false,
    this.onRetry,
  });

  final String title;
  final String message;
  final String? detail;
  final bool isError;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final color = isError ? tokens.danger : tokens.warning;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.control),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(
            isError ? Icons.error_outline : Icons.warning_amber_rounded,
            color: color,
            size: 20,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: tokens.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  detail == null ? message : '$message · $detail',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: tokens.textSecondary,
                  ),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          if (onRetry != null) ...[
            const SizedBox(width: AppSpacing.md),
            OutlinedButton(
              onPressed: onRetry,
              child: const Text(kRetry),
            ),
          ],
        ],
      ),
    );
  }
}

/// 首份加载 / 错误状态门控；有快照时始终展示内容（过期由横幅提示）。
class StateGate extends StatelessWidget {
  const StateGate({
    super.key,
    required this.state,
    required this.onRetry,
    required this.builder,
  });

  final MonitorState state;
  final VoidCallback onRetry;
  final Widget Function(BuildContext context, MonitorState state) builder;

  @override
  Widget build(BuildContext context) {
    if (state.snapshot != null) {
      return builder(context, state);
    }
    final tokens = AppTokens.of(context);
    if (state.status == MonitorStatus.error) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xxl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline, size: 44, color: tokens.danger),
              const SizedBox(height: AppSpacing.md),
              Text(
                kErrorBannerTitle,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                state.lastError ?? kReasonUnknown,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: tokens.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              FilledButton(onPressed: onRetry, child: const Text(kRetry)),
            ],
          ),
        ),
      );
    }
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(strokeWidth: 3, color: tokens.accent),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            kLoadingFirstSample,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: tokens.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

/// 卡片内的并排标签/数值行。
class DetailRow extends StatelessWidget {
  const DetailRow({
    super.key,
    required this.label,
    required this.value,
    this.reason,
  });

  final String label;
  final String value;
  final String? reason;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: tokens.textSecondary,
            ),
          ),
          const Spacer(),
          UnknownValue(
            text: value,
            reason: reason,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: tokens.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

typedef MonitorPageContent =
    Widget Function(
      BuildContext context,
      MonitorState state,
      MonitorSettings settings,
      MonitorController controller,
    );

/// 页面公共外壳：监听控制器与设置、门控 loading/error 状态。
class MonitorPageBuilder extends ConsumerWidget {
  const MonitorPageBuilder({super.key, required this.builder});

  final MonitorPageContent builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(monitorControllerProvider);
    final settings = ref.watch(settingsControllerProvider).settings;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final state = controller.state;
        return StateGate(
          state: state,
          onRetry: controller.retry,
          builder: (context, state) =>
              builder(context, state, settings, controller),
        );
      },
    );
  }
}
