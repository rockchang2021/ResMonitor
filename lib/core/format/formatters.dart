/// 统一的指标格式化工具。所有页面必须复用这里的规则，不在页面内换算。
///
/// 规则见 `specs/001-resource-monitor/contracts/ui-states.md` 第 3 节。
library;

const String kUnknownValue = '—';

const List<String> _byteUnits = ['B', 'KiB', 'MiB', 'GiB', 'TiB', 'PiB'];

/// 1024 进制字节格式化。未知或非法（负数、NaN、无穷）返回 [kUnknownValue]。
String formatBytes(num? bytes) {
  if (bytes == null || !bytes.isFinite || bytes < 0) return kUnknownValue;
  final value = bytes.toDouble();
  if (value < 1024) return '${value.round()} B';
  var scaled = value;
  var unit = 0;
  while (scaled >= 1024 && unit < _byteUnits.length - 1) {
    scaled /= 1024;
    unit++;
  }
  return '${scaled.toStringAsFixed(1)} ${_byteUnits[unit]}';
}

/// 速率格式化：字节格式 + `/s`。未知或非法返回 [kUnknownValue]，不显示单位。
String formatRate(num? bytesPerSec) {
  if (bytesPerSec == null || !bytesPerSec.isFinite || bytesPerSec < 0) {
    return kUnknownValue;
  }
  return '${formatBytes(bytesPerSec)}/s';
}

/// 百分比保留一位小数。输入超出 0–100 时夹取到合法范围。
String formatPercent(num? percent) {
  if (percent == null || !percent.isFinite) return kUnknownValue;
  final clamped = percent.toDouble().clamp(0.0, 100.0);
  return '${clamped.toStringAsFixed(1)}%';
}

String formatTemperature(num? celsius) {
  if (celsius == null || !celsius.isFinite) return kUnknownValue;
  return '${celsius.toStringAsFixed(1)} °C';
}

String formatWatts(num? watts) {
  if (watts == null || !watts.isFinite) return kUnknownValue;
  return '${watts.toStringAsFixed(1)} W';
}

String formatMhz(num? mhz) {
  if (mhz == null || !mhz.isFinite || mhz <= 0) return kUnknownValue;
  return '${mhz.round()} MHz';
}

/// 优先风扇占空比，其次转速；都无则未知。
String formatFan(num? percent, int? rpm) {
  if (percent != null && percent.isFinite) return formatPercent(percent);
  if (rpm != null && rpm >= 0) return '$rpm RPM';
  return kUnknownValue;
}

/// 负载均值保留两位小数；未知/非法返回 `—`。
String formatLoadAvg(num? value) {
  if (value == null || !value.isFinite || value < 0) return kUnknownValue;
  return value.toStringAsFixed(2);
}

/// 运行时长：最多展示两个非零单位；不足一分钟显示秒；0 显示 `0 秒`。
String formatUptime(int? seconds) {
  if (seconds == null || seconds < 0) return kUnknownValue;
  if (seconds < 60) return '$seconds 秒';
  final days = seconds ~/ 86400;
  final hours = (seconds % 86400) ~/ 3600;
  final minutes = (seconds % 3600) ~/ 60;
  final secs = seconds % 60;
  final parts = <String>[];
  if (days > 0) parts.add('$days 天');
  if (hours > 0) parts.add('$hours 小时');
  if (minutes > 0) parts.add('$minutes 分钟');
  if (secs > 0) parts.add('$secs 秒');
  return parts.take(2).join(' ');
}

/// 本地 24 小时制时间 `HH:mm:ss`。
String formatClock(DateTime time) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(time.hour)}:${two(time.minute)}:${two(time.second)}';
}

/// 计算 `numerator / denominator × 100`，任一无值、非正分母或非有限结果时返回 null。
double? percentOf(num? numerator, num? denominator) {
  if (numerator == null || denominator == null) return null;
  if (!numerator.isFinite || !denominator.isFinite || denominator <= 0) {
    return null;
  }
  final ratio = numerator / denominator * 100;
  if (!ratio.isFinite) return null;
  return ratio.clamp(0.0, 100.0).toDouble();
}

/// 整机 CPU 占比归一化：单核口径的原始值除以逻辑核心数并夹取到 0–100。
double? normalizeProcessCpu(num? rawPercent, int logicalCores) {
  if (rawPercent == null || !rawPercent.isFinite) return null;
  final cores = logicalCores < 1 ? 1 : logicalCores;
  return (rawPercent / cores).clamp(0.0, 100.0).toDouble();
}
