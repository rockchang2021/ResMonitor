import 'package:flutter_test/flutter_test.dart';
import 'package:pulse_monitor/core/format/formatters.dart';

void main() {
  group('formatBytes', () {
    test('未知与非法输入显示破折号', () {
      expect(formatBytes(null), '—');
      expect(formatBytes(-1), '—');
      expect(formatBytes(double.nan), '—');
      expect(formatBytes(double.infinity), '—');
    });

    test('1024 进制边界', () {
      expect(formatBytes(0), '0 B');
      expect(formatBytes(1023), '1023 B');
      expect(formatBytes(1024), '1.0 KiB');
      expect(formatBytes(1024 * 1024 - 1), '1024.0 KiB');
      expect(formatBytes(1024 * 1024), '1.0 MiB');
      expect(formatBytes(5 * 1024 * 1024 * 1024), '5.0 GiB');
      expect(formatBytes(3 * 1024 * 1024 * 1024 * 1024), '3.0 TiB');
      expect(formatBytes(1536), '1.5 KiB');
    });
  });

  group('formatRate', () {
    test('未知或负值不显示单位', () {
      expect(formatRate(null), '—');
      expect(formatRate(-5), '—');
      expect(formatRate(double.nan), '—');
    });

    test('已知速率带每秒单位', () {
      expect(formatRate(0), '0 B/s');
      expect(formatRate(512), '512 B/s');
      expect(formatRate(1024), '1.0 KiB/s');
      expect(formatRate(1.25 * 1024 * 1024), '1.3 MiB/s');
    });
  });

  group('格式化单项', () {
    test('百分比保留一位并夹取', () {
      expect(formatPercent(null), '—');
      expect(formatPercent(23.44), '23.4%');
      expect(formatPercent(23.46), '23.5%');
      expect(formatPercent(120), '100.0%');
      expect(formatPercent(-3), '0.0%');
      expect(formatPercent(double.nan), '—');
    });

    test('温度、功率、频率', () {
      expect(formatTemperature(45), '45.0 °C');
      expect(formatTemperature(null), '—');
      expect(formatWatts(12.54), '12.5 W');
      expect(formatWatts(null), '—');
      expect(formatMhz(3599.6), '3600 MHz');
      expect(formatMhz(0), '—');
      expect(formatMhz(null), '—');
      expect(formatLoadAvg(0.5), '0.50');
      expect(formatLoadAvg(null), '—');
      expect(formatLoadAvg(-1), '—');
      expect(formatLoadAvg(double.nan), '—');
    });

    test('风扇优先占空比再转速', () {
      expect(formatFan(35, 1200), '35.0%');
      expect(formatFan(null, 1200), '1200 RPM');
      expect(formatFan(null, null), '—');
      expect(formatFan(double.nan, 0), '0 RPM');
    });
  });

  group('formatUptime', () {
    test('秒、分、小时、天，最多两级非零单位', () {
      expect(formatUptime(0), '0 秒');
      expect(formatUptime(45), '45 秒');
      expect(formatUptime(60), '1 分钟');
      expect(formatUptime(3599), '59 分钟 59 秒');
      expect(formatUptime(3600), '1 小时');
      expect(formatUptime(3601), '1 小时 1 秒');
      expect(formatUptime(3660), '1 小时 1 分钟');
      expect(formatUptime(90061), '1 天 1 小时');
      expect(formatUptime(null), '—');
      expect(formatUptime(-1), '—');
    });
  });

  test('formatClock 为 24 小时制补零', () {
    expect(formatClock(DateTime(2026, 1, 1, 9, 5, 3)), '09:05:03');
    expect(formatClock(DateTime(2026, 1, 1, 23, 59, 59)), '23:59:59');
  });

  group('派生计算', () {
    test('percentOf 处理未知与非正分母', () {
      expect(percentOf(1, 4), 25);
      expect(percentOf(null, 4), isNull);
      expect(percentOf(1, null), isNull);
      expect(percentOf(1, 0), isNull);
      expect(percentOf(5, 4), 100);
    });

    test('normalizeProcessCpu 归一化为整机占比', () {
      expect(normalizeProcessCpu(150, 8), 18.75);
      expect(normalizeProcessCpu(800, 8), 100);
      expect(normalizeProcessCpu(10, 0), 10);
      expect(normalizeProcessCpu(double.nan, 8), isNull);
      expect(normalizeProcessCpu(null, 8), isNull);
    });
  });
}
