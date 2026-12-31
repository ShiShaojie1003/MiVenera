import 'package:flutter/foundation.dart';

/// A target frame-time budget derived from a caller-supplied refresh rate.
///
/// This is a UI/raster reference target (for example 16.67 ms at 60 Hz or
/// 8.33 ms at 120 Hz), not a measurement of device capability. The refresh
/// rate comes from the caller; nothing here queries hardware or proves what
/// the GPU can sustain. Invalid, non-finite or non-positive rates fall back to
/// 60 Hz, and rates are clamped to the same 30–240 Hz range the package uses
/// for its own frame-budget helper.
@immutable
class LiquidGlassFrameBudget {
  const LiquidGlassFrameBudget({
    required this.refreshRateHz,
    required this.targetFrameMicros,
  }) : assert(refreshRateHz > 0),
       assert(targetFrameMicros > 0);

  /// Builds a sanitized budget for [refreshRateHz].
  factory LiquidGlassFrameBudget.forRefreshRate(double refreshRateHz) {
    final sanitized = refreshRateHz.isFinite && refreshRateHz > 0
        ? refreshRateHz.clamp(30.0, 240.0).toDouble()
        : 60.0;
    return LiquidGlassFrameBudget(
      refreshRateHz: sanitized,
      targetFrameMicros: (1000000 / sanitized).round(),
    );
  }

  /// Sanitized refresh rate in Hz used to derive [targetFrameMicros].
  final double refreshRateHz;

  /// One refresh interval in microseconds.
  final int targetFrameMicros;

  Duration get targetFrameDuration => Duration(microseconds: targetFrameMicros);

  double get targetFrameMs => targetFrameMicros / 1000.0;

  /// Whether [rasterMicros] exceeds the budget multiplied by [factor].
  ///
  /// The comparison is strict, so a frame exactly on budget is not reported as
  /// over budget.
  bool exceedsBudget(int rasterMicros, {double factor = 1.0}) {
    assert(factor > 0);
    return rasterMicros > targetFrameMicros * factor;
  }

  @override
  String toString() =>
      'LiquidGlassFrameBudget(refreshRate: ${refreshRateHz.toStringAsFixed(2)} Hz, '
      'target: ${targetFrameMs.toStringAsFixed(2)} ms)';
}

/// A deterministic statistical summary of a window of raster frame durations.
///
/// Percentiles use the nearest-rank method over the sorted samples, so the
/// values are exact order statistics of the retained window rather than an
/// estimate. Negative durations from synthetic timings are clamped to zero.
///
/// When [budgetMicros] is supplied, [overBudgetCount] and
/// [overBudgetFraction] count samples strictly above that reference target.
/// These values describe only the samples given to the summary: they are
/// app-wide Flutter frame data, not a liquid-glass-only or device-level
/// benchmark, and they do not prescribe an automatic quality change.
@immutable
class LiquidGlassFrameSummary {
  const LiquidGlassFrameSummary({
    required this.sampleCount,
    required this.capacity,
    required this.meanRasterMicros,
    required this.p50RasterMicros,
    required this.p90RasterMicros,
    required this.p95RasterMicros,
    required this.p99RasterMicros,
    required this.maxRasterMicros,
    this.budgetMicros,
    this.overBudgetCount,
  });

  /// Summarizes [rasterMicros] using nearest-rank percentiles.
  ///
  /// [capacity] records the bounded window size the samples came from; it is
  /// metadata for diagnostics and does not truncate the supplied samples.
  /// [budgetMicros], when non-null, is the reference target used to count
  /// over-budget samples.
  factory LiquidGlassFrameSummary.fromRasterMicros(
    Iterable<int> rasterMicros, {
    required int capacity,
    int? budgetMicros,
  }) {
    final effectiveCapacity = capacity < 1 ? 1 : capacity;
    final samples = <int>[];
    for (final micros in rasterMicros) {
      samples.add(micros < 0 ? 0 : micros);
    }
    if (samples.isEmpty) {
      return LiquidGlassFrameSummary.empty(
        capacity: effectiveCapacity,
        budgetMicros: budgetMicros,
      );
    }

    samples.sort();
    var sum = 0;
    var overBudget = 0;
    for (final sample in samples) {
      sum += sample;
      if (budgetMicros != null && sample > budgetMicros) overBudget++;
    }
    return LiquidGlassFrameSummary(
      sampleCount: samples.length,
      capacity: effectiveCapacity,
      meanRasterMicros: sum / samples.length,
      p50RasterMicros: _nearestRank(samples, 0.50),
      p90RasterMicros: _nearestRank(samples, 0.90),
      p95RasterMicros: _nearestRank(samples, 0.95),
      p99RasterMicros: _nearestRank(samples, 0.99),
      maxRasterMicros: samples.last,
      budgetMicros: budgetMicros,
      overBudgetCount: budgetMicros == null ? null : overBudget,
    );
  }

  /// An empty window: zero samples and zeroed statistics.
  factory LiquidGlassFrameSummary.empty({
    required int capacity,
    int? budgetMicros,
  }) {
    return LiquidGlassFrameSummary(
      sampleCount: 0,
      capacity: capacity < 1 ? 1 : capacity,
      meanRasterMicros: 0,
      p50RasterMicros: 0,
      p90RasterMicros: 0,
      p95RasterMicros: 0,
      p99RasterMicros: 0,
      maxRasterMicros: 0,
      budgetMicros: budgetMicros,
      overBudgetCount: budgetMicros == null ? null : 0,
    );
  }

  /// Number of samples in the summarized window.
  final int sampleCount;

  /// Maximum number of samples the source buffer retains.
  final int capacity;

  final double meanRasterMicros;
  final double p50RasterMicros;
  final double p90RasterMicros;
  final double p95RasterMicros;
  final double p99RasterMicros;
  final int maxRasterMicros;

  /// Reference target used for [overBudgetCount], or null when not supplied.
  final int? budgetMicros;

  /// Samples strictly above [budgetMicros], or null when no target was given.
  final int? overBudgetCount;

  bool get isEmpty => sampleCount == 0;

  double? get overBudgetFraction {
    if (overBudgetCount == null) return null;
    if (sampleCount == 0) return 0.0;
    return overBudgetCount! / sampleCount;
  }

  double get meanRasterMs => meanRasterMicros / 1000.0;
  double get p50RasterMs => p50RasterMicros / 1000.0;
  double get p90RasterMs => p90RasterMicros / 1000.0;
  double get p95RasterMs => p95RasterMicros / 1000.0;
  double get p99RasterMs => p99RasterMicros / 1000.0;
  double get maxRasterMs => maxRasterMicros / 1000.0;

  @override
  String toString() =>
      'LiquidGlassFrameSummary(samples: $sampleCount/$capacity, '
      'p50: ${p50RasterMs.toStringAsFixed(2)} ms, '
      'p95: ${p95RasterMs.toStringAsFixed(2)} ms, '
      'p99: ${p99RasterMs.toStringAsFixed(2)} ms)';

  /// Nearest-rank percentile in microseconds for sorted [samples].
  ///
  /// `rank = ceil(p * n)`, clamped to `[1, n]`; the result is the 1-based
  /// `rank`-th element. This is deterministic for any non-empty list.
  static double _nearestRank(List<int> samples, double p) {
    final rank = (p * samples.length).ceil().clamp(1, samples.length);
    return samples[rank - 1].toDouble();
  }
}
