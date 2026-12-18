import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/monitor_repository.dart';
import '../src/rust/api/models.dart';
import 'history.dart';
import 'settings.dart';

enum MonitorStatus { loading, live, stale, error }

class MonitorState {
  const MonitorState({
    required this.status,
    required this.consecutiveFailures,
    required this.successCount,
    this.systemInfo,
    this.snapshot,
    this.lastError,
    this.lastSuccessMonotonicMs,
    this.lastSuccessSampledAtUnixMs,
    this.history = const [],
  });

  static const MonitorState initial = MonitorState(
    status: MonitorStatus.loading,
    consecutiveFailures: 0,
    successCount: 0,
  );

  final MonitorStatus status;
  final int consecutiveFailures;
  final int successCount;
  final SystemInfo? systemInfo;
  final Snapshot? snapshot;
  final String? lastError;
  final int? lastSuccessMonotonicMs;
  final int? lastSuccessSampledAtUnixMs;
  final List<HistorySample> history;

  MonitorState copyWith({
    MonitorStatus? status,
    int? consecutiveFailures,
    int? successCount,
    SystemInfo? systemInfo,
    Snapshot? snapshot,
    String? lastError,
    bool clearLastError = false,
    int? lastSuccessMonotonicMs,
    int? lastSuccessSampledAtUnixMs,
    List<HistorySample>? history,
  }) {
    return MonitorState(
      status: status ?? this.status,
      consecutiveFailures: consecutiveFailures ?? this.consecutiveFailures,
      successCount: successCount ?? this.successCount,
      systemInfo: systemInfo ?? this.systemInfo,
      snapshot: snapshot ?? this.snapshot,
      lastError: clearLastError ? null : (lastError ?? this.lastError),
      lastSuccessMonotonicMs:
          lastSuccessMonotonicMs ?? this.lastSuccessMonotonicMs,
      lastSuccessSampledAtUnixMs:
          lastSuccessSampledAtUnixMs ?? this.lastSuccessSampledAtUnixMs,
      history: history ?? this.history,
    );
  }
}

/// 可注入的轮询定时器，测试中用假实现避免真实等待。
abstract class PollScheduler {
  void schedule(Duration delay, VoidCallback callback);

  void cancel();

  void dispose();
}

class TimerPollScheduler implements PollScheduler {
  Timer? _timer;

  @override
  void schedule(Duration delay, VoidCallback callback) {
    cancel();
    _timer = Timer(delay, callback);
  }

  @override
  void cancel() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void dispose() {
    cancel();
  }
}

class MonitorController extends ChangeNotifier {
  MonitorController({
    required this.repository,
    required this.scheduler,
    required int initialIntervalMs,
    required int historyWindowSeconds,
  }) : _intervalMs = initialIntervalMs,
       _windowSeconds = historyWindowSeconds;

  final MonitorRepository repository;
  final PollScheduler scheduler;
  final HistoryBuffer historyBuffer = HistoryBuffer();

  int _intervalMs;
  int _windowSeconds;
  bool _started = false;
  bool _disposed = false;
  bool _inFlight = false;
  bool _pendingRetry = false;
  int _successCount = 0;

  MonitorState _state = MonitorState.initial;

  MonitorState get state => _state;

  int get sampleIntervalMs => _intervalMs;

  void start() {
    if (_started || _disposed) return;
    _started = true;
    unawaited(_poll());
  }

  /// 立即重试；若有在途请求则等其结束后再补一次。
  void retry() {
    if (_disposed) return;
    if (_inFlight) {
      _pendingRetry = true;
      return;
    }
    unawaited(_poll());
  }

  void updateSettings({
    required int sampleIntervalMs,
    required int historyWindowSeconds,
  }) {
    if (_disposed) return;
    final intervalChanged = sampleIntervalMs != _intervalMs;
    final windowChanged = historyWindowSeconds != _windowSeconds;
    _intervalMs = sampleIntervalMs;
    _windowSeconds = historyWindowSeconds;

    if (windowChanged) {
      historyBuffer.trim(_windowSeconds);
      _state = _state.copyWith(history: historyBuffer.samples);
      notifyListeners();
    }
    if (intervalChanged && _started && !_inFlight) {
      _scheduleNext();
    }
  }

  void _scheduleNext() {
    if (_disposed || !_started) return;
    scheduler.schedule(Duration(milliseconds: _intervalMs), () {
      if (!_disposed) unawaited(_poll());
    });
  }

  Future<void> _poll() async {
    if (_disposed) return;
    if (_inFlight) {
      _pendingRetry = true;
      return;
    }
    _inFlight = true;
    scheduler.cancel();
    try {
      final info = _state.systemInfo ?? await repository.systemInfo();
      final snapshot = await repository.sampleSnapshot(_intervalMs);
      if (_disposed) return;

      _successCount++;
      historyBuffer.add(
        HistorySample.fromSnapshot(snapshot),
        windowSeconds: _windowSeconds,
      );
      _state = MonitorState(
        status: MonitorStatus.live,
        consecutiveFailures: 0,
        successCount: _successCount,
        systemInfo: info,
        snapshot: snapshot,
        lastError: null,
        lastSuccessMonotonicMs: snapshot.monotonicMs,
        lastSuccessSampledAtUnixMs: snapshot.sampledAtUnixMs,
        history: historyBuffer.samples,
      );
      notifyListeners();
      _scheduleNext();
    } catch (error) {
      if (_disposed) return;
      final failures = _state.consecutiveFailures + 1;
      final hasSnapshot = _state.snapshot != null;
      final status = hasSnapshot
          ? (failures >= 2 ? MonitorStatus.stale : MonitorStatus.live)
          : (failures >= 2 ? MonitorStatus.error : MonitorStatus.loading);
      _state = _state.copyWith(
        status: status,
        consecutiveFailures: failures,
        lastError: _errorMessage(error),
        history: historyBuffer.samples,
      );
      notifyListeners();
      _scheduleNext();
    } finally {
      _inFlight = false;
      if (!_disposed && _pendingRetry) {
        _pendingRetry = false;
        unawaited(_poll());
      }
    }
  }

  String _errorMessage(Object error) {
    if (error is MonitorRepositoryException) return error.message;
    return error.toString();
  }

  @override
  void dispose() {
    _disposed = true;
    scheduler.cancel();
    super.dispose();
  }
}

final monitorRepositoryProvider = Provider<MonitorRepository>(
  (ref) => const FrbMonitorRepository(),
);

final pollSchedulerProvider = Provider<PollScheduler>((ref) {
  final scheduler = TimerPollScheduler();
  ref.onDispose(scheduler.dispose);
  return scheduler;
});

final monitorControllerProvider = Provider<MonitorController>((ref) {
  final settingsState = ref.read(settingsControllerProvider);
  final controller = MonitorController(
    repository: ref.watch(monitorRepositoryProvider),
    scheduler: ref.watch(pollSchedulerProvider),
    initialIntervalMs: settingsState.settings.sampleIntervalMs,
    historyWindowSeconds: settingsState.settings.historyWindowSeconds,
  );
  ref.listen<SettingsState>(settingsControllerProvider, (previous, next) {
    controller.updateSettings(
      sampleIntervalMs: next.settings.sampleIntervalMs,
      historyWindowSeconds: next.settings.historyWindowSeconds,
    );
  });
  ref.onDispose(controller.dispose);
  controller.start();
  return controller;
});
