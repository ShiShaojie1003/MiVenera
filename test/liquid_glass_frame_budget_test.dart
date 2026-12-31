import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/liquid_glass/liquid_glass_frame_budget.dart';

LiquidGlassFrameSummary _summary(
  List<int> rasterMicros, {
  int capacity = 120,
  int? budgetMicros,
}) {
  return LiquidGlassFrameSummary.fromRasterMicros(
    rasterMicros,
    capacity: capacity,
    budgetMicros: budgetMicros,
  );
}

void main() {
  group('LiquidGlassFrameBudget', () {
    test('derives the target frame interval from the refresh rate', () {
      final hz60 = LiquidGlassFrameBudget.forRefreshRate(60);
      expect(hz60.refreshRateHz, 60);
      expect(hz60.targetFrameMicros, 16667);
      expect(hz60.targetFrameMs, closeTo(16.667, 0.001));
      expect(hz60.targetFrameDuration, const Duration(microseconds: 16667));

      final hz120 = LiquidGlassFrameBudget.forRefreshRate(120);
      expect(hz120.refreshRateHz, 120);
      expect(hz120.targetFrameMicros, 8333);

      final hz144 = LiquidGlassFrameBudget.forRefreshRate(144);
      expect(hz144.refreshRateHz, 144);
      expect(hz144.targetFrameMicros, 6944);
    });

    test('falls back to 60 Hz for invalid values and clamps the range', () {
      for (final invalid in [
        double.nan,
        double.infinity,
        double.negativeInfinity,
        0.0,
        -120.0,
      ]) {
        final budget = LiquidGlassFrameBudget.forRefreshRate(invalid);
        expect(budget.refreshRateHz, 60.0, reason: '$invalid');
        expect(budget.targetFrameMicros, 16667, reason: '$invalid');
      }

      final low = LiquidGlassFrameBudget.forRefreshRate(10);
      expect(low.refreshRateHz, 30.0);
      expect(low.targetFrameMicros, 33333);

      final high = LiquidGlassFrameBudget.forRefreshRate(500);
      expect(high.refreshRateHz, 240.0);
      expect(high.targetFrameMicros, 4167);
    });

    test('exceedsBudget is strict and scales with the factor', () {
      final budget = LiquidGlassFrameBudget.forRefreshRate(120);
      expect(budget.exceedsBudget(8333), isFalse);
      expect(budget.exceedsBudget(8334), isTrue);
      expect(budget.exceedsBudget(12499, factor: 1.5), isFalse);
      expect(budget.exceedsBudget(12500, factor: 1.5), isTrue);
      expect(budget.exceedsBudget(0), isFalse);
    });
  });

  group('LiquidGlassFrameSummary', () {
    test('uses deterministic nearest-rank percentiles over sorted samples', () {
      // Intentionally unsorted; sorted: 8, 12, 12, 16, 20, 24, 32, 40, 80, 120 ms.
      final summary = _summary([
        120000,
        8000,
        24000,
        12000,
        80000,
        16000,
        40000,
        12000,
        20000,
        32000,
      ], capacity: 60);

      expect(summary.sampleCount, 10);
      expect(summary.capacity, 60);
      expect(summary.isEmpty, isFalse);
      expect(summary.meanRasterMicros, 36400);
      expect(summary.p50RasterMicros, 20000);
      expect(summary.p90RasterMicros, 80000);
      expect(summary.p95RasterMicros, 120000);
      expect(summary.p99RasterMicros, 120000);
      expect(summary.maxRasterMicros, 120000);
      expect(summary.meanRasterMs, 36.4);
      expect(summary.p50RasterMs, 20.0);
      expect(summary.p90RasterMs, 80.0);
      expect(summary.p95RasterMs, 120.0);
      expect(summary.p99RasterMs, 120.0);
      expect(summary.maxRasterMs, 120.0);
      expect(summary.budgetMicros, isNull);
      expect(summary.overBudgetCount, isNull);
      expect(summary.overBudgetFraction, isNull);
    });

    test('a single sample fills every percentile', () {
      final summary = _summary([12345]);
      expect(summary.sampleCount, 1);
      expect(summary.meanRasterMicros, 12345);
      expect(summary.p50RasterMicros, 12345);
      expect(summary.p90RasterMicros, 12345);
      expect(summary.p95RasterMicros, 12345);
      expect(summary.p99RasterMicros, 12345);
      expect(summary.maxRasterMicros, 12345);
    });

    test('clamps negative synthetic durations to zero', () {
      final summary = _summary([-5000, 1000]);
      expect(summary.sampleCount, 2);
      expect(summary.meanRasterMicros, 500);
      expect(summary.p50RasterMicros, 0);
      expect(summary.p90RasterMicros, 1000);
      expect(summary.maxRasterMicros, 1000);
    });

    test('counts samples strictly above a supplied budget', () {
      final summary = _summary(
        [8000, 16667, 16668, 20000],
        capacity: 10,
        budgetMicros: 16667,
      );
      expect(summary.budgetMicros, 16667);
      expect(summary.overBudgetCount, 2);
      expect(summary.overBudgetFraction, 0.5);

      final onBudgetOnly = _summary(
        [16667, 16667],
        capacity: 10,
        budgetMicros: 16667,
      );
      expect(onBudgetOnly.overBudgetCount, 0);
      expect(onBudgetOnly.overBudgetFraction, 0.0);
    });

    test('empty summary is zeroed and sanitizes capacity', () {
      final summary = _summary(const [], capacity: 0, budgetMicros: 16667);
      expect(summary.sampleCount, 0);
      expect(summary.capacity, 1);
      expect(summary.isEmpty, isTrue);
      expect(summary.meanRasterMicros, 0);
      expect(summary.p50RasterMicros, 0);
      expect(summary.p90RasterMicros, 0);
      expect(summary.p95RasterMicros, 0);
      expect(summary.p99RasterMicros, 0);
      expect(summary.maxRasterMicros, 0);
      expect(summary.budgetMicros, 16667);
      expect(summary.overBudgetCount, 0);
      expect(summary.overBudgetFraction, 0.0);
    });
  });
}
