import 'package:flutter/scheduler.dart';
import 'package:venera/components/liquid_glass/liquid_glass_frame_budget.dart';

/// Opt-in runtime observer for Flutter-engine-reported frame timings.
///
/// The monitor never starts itself and registers no callbacks until [start] is
/// called explicitly. It keeps a bounded ring buffer of raster durations and
/// exposes a deterministic [summary] of the retained window. [stop] and
/// [dispose] detach the `SchedulerBinding` timings callback; every method is
/// safe to call after [dispose] and subsequent frame callbacks are ignored.
///
/// ## Diagnostics only — not device performance
///
/// * The source is [FrameTiming.rasterDuration] reported by the Flutter
///   engine for the whole app's raster thread. It includes unrelated UI,
///   images, animations, test/instrumentation overhead and emulator scheduling.
/// * It does not isolate liquid-glass GPU cost, capture GPU/CPU instances, or
///   validate thermal/device performance. Do not present these numbers as
///   actual device performance or as proof that glass is the bottleneck.
/// * It never changes quality or applies a downgrade policy. Any automatic
///   adaptation belongs to the package's `GlassAdaptiveScope` when the app
///   explicitly opts into it; this monitor only reports what was observed.
/// * Samples are retained in a fixed-capacity buffer ([capacity]); statistics
///   describe only that most-recent window. [summary] sorts a copy on demand
///   and is intended for diagnostics, not per-frame hot paths.
/// * Explicit opt-in is required in every build mode. The monitor does not
///   silently disable itself in release builds, so the caller decides whether
///   the observability overhead is appropriate (debug/profile diagnostics are
///   the typical use).
///
/// ## Typical use
///
/// ```dart
/// final monitor = LiquidGlassPerformanceMonitor.forRefreshRate(120);
/// monitor.start();
/// // ... later, for diagnostics only:
/// final summary = monitor.summary;
/// // summary.p95RasterMs, summary.overBudgetFraction ...
/// monitor.dispose();
/// ```
class LiquidGlassPerformanceMonitor {
  LiquidGlassPerformanceMonitor({
    LiquidGlassFrameBudget? budget,
    int capacity = defaultCapacity,
  }) : budget = budget ?? LiquidGlassFrameBudget.forRefreshRate(60),
       capacity = capacity < 1 ? defaultCapacity : capacity,
       _rasterMicros = List<int>.filled(
         capacity < 1 ? defaultCapacity : capacity,
         0,
       );

  /// Creates a monitor whose reference budget matches [refreshRateHz].
  factory LiquidGlassPerformanceMonitor.forRefreshRate(
    double refreshRateHz, {
    int capacity = defaultCapacity,
  }) {
    return LiquidGlassPerformanceMonitor(
      budget: LiquidGlassFrameBudget.forRefreshRate(refreshRateHz),
      capacity: capacity,
    );
  }

  /// Default bounded window size (frames).
  static const int defaultCapacity = 120;

  /// Reference budget exposed for diagnostic comparisons.
  final LiquidGlassFrameBudget budget;

  /// Maximum number of raster durations retained in the ring buffer.
  final int capacity;

  final List<int> _rasterMicros;
  int _writeIndex = 0;
  int _sampleCount = 0;
  int _totalSamplesSeen = 0;
  bool _running = false;
  bool _disposed = false;

  late final TimingsCallback _callback = _onFrameTimings;

  /// Whether the `SchedulerBinding` timings callback is currently attached.
  bool get isRunning => _running;

  /// Whether [dispose] has been called.
  bool get isDisposed => _disposed;

  /// Total frames accepted since construction or the last [clear], including
  /// frames that have since been overwritten in the bounded window.
  int get totalSamplesSeen => _totalSamplesSeen;

  /// Number of frames currently retained in the bounded window.
  int get bufferedSampleCount => _sampleCount;

  /// Deterministic nearest-rank summary of the currently retained window.
  ///
  /// Over-budget counts use [budget].targetFrameMicros. Returns an empty
  /// summary when no samples have been recorded or after [clear]/[dispose].
  LiquidGlassFrameSummary get summary {
    if (_sampleCount == 0) {
      return LiquidGlassFrameSummary.empty(
        capacity: capacity,
        budgetMicros: budget.targetFrameMicros,
      );
    }
    final samples = _sampleCount == capacity
        ? _rasterMicros
        : _rasterMicros.take(_sampleCount);
    return LiquidGlassFrameSummary.fromRasterMicros(
      samples,
      capacity: capacity,
      budgetMicros: budget.targetFrameMicros,
    );
  }

  /// Attaches the timings callback. Idempotent and a no-op after [dispose].
  void start() {
    if (_disposed || _running) return;
    final binding = SchedulerBinding.instance;
    binding.addTimingsCallback(_callback);
    _running = true;
  }

  /// Detaches the timings callback and keeps retained samples. Idempotent and
  /// safe after [dispose].
  void stop() {
    if (!_running) return;
    _running = false;
    SchedulerBinding.instance.removeTimingsCallback(_callback);
  }

  /// Clears the retained window and lifetime counter without changing the
  /// running state. No-op after [dispose].
  void clear() {
    if (_disposed) return;
    _writeIndex = 0;
    _sampleCount = 0;
    _totalSamplesSeen = 0;
  }

  /// Feeds frame timings into the bounded window.
  ///
  /// This is the entry point used by the registered callback and is also safe
  /// for tests or custom schedulers to call deterministically. Samples are
  /// accepted only while the monitor is running and not disposed; otherwise
  /// this is a no-op.
  void addFrameTimings(Iterable<FrameTiming> timings) {
    if (_disposed || !_running) return;
    for (final timing in timings) {
      final micros = timing.rasterDuration.inMicroseconds;
      _rasterMicros[_writeIndex] = micros < 0 ? 0 : micros;
      _writeIndex = (_writeIndex + 1) % capacity;
      if (_sampleCount < capacity) _sampleCount++;
      _totalSamplesSeen++;
    }
  }

  /// Detaches the callback (if running) and releases retained samples.
  ///
  /// Idempotent; later calls to [start], [stop], [clear] and
  /// [addFrameTimings] are no-ops, and no callback can record further data.
  void dispose() {
    if (_disposed) return;
    stop();
    _disposed = true;
    _writeIndex = 0;
    _sampleCount = 0;
    _totalSamplesSeen = 0;
  }

  void _onFrameTimings(List<FrameTiming> timings) {
    addFrameTimings(timings);
  }
}
