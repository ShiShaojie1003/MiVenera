import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/liquid_glass/liquid_glass_performance_monitor.dart';

FrameTiming _timing(int rasterMicros, {int buildMicros = 2000}) {
  const vsyncStart = 1000000;
  final buildStart = vsyncStart;
  final buildFinish = buildStart + buildMicros;
  final rasterStart = buildFinish;
  final rasterFinish = rasterStart + rasterMicros;
  return FrameTiming(
    vsyncStart: vsyncStart,
    buildStart: buildStart,
    buildFinish: buildFinish,
    rasterStart: rasterStart,
    rasterFinish: rasterFinish,
    rasterFinishWallTime: rasterFinish,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('does not collect until started and stops collecting after stop', () {
    final monitor = LiquidGlassPerformanceMonitor.forRefreshRate(
      120,
      capacity: 4,
    );
    addTearDown(monitor.dispose);

    expect(monitor.isRunning, isFalse);
    expect(monitor.isDisposed, isFalse);
    expect(monitor.budget.refreshRateHz, 120);
    expect(monitor.budget.targetFrameMicros, 8333);

    monitor.addFrameTimings([_timing(10000)]);
    expect(monitor.totalSamplesSeen, 0);
    expect(monitor.bufferedSampleCount, 0);
    expect(monitor.summary.isEmpty, isTrue);

    monitor.start();
    monitor.start(); // Idempotent: no duplicate registration.
    expect(monitor.isRunning, isTrue);

    monitor.addFrameTimings([_timing(8000), _timing(12000)]);
    expect(monitor.totalSamplesSeen, 2);
    expect(monitor.bufferedSampleCount, 2);
    final summary = monitor.summary;
    expect(summary.sampleCount, 2);
    expect(summary.p50RasterMicros, 8000);
    expect(summary.p95RasterMicros, 12000);
    expect(summary.budgetMicros, 8333);
    expect(summary.overBudgetCount, 1);
    expect(summary.overBudgetFraction, 0.5);

    monitor.stop();
    expect(monitor.isRunning, isFalse);

    monitor.addFrameTimings([_timing(40000)]);
    expect(monitor.totalSamplesSeen, 2);
    expect(monitor.bufferedSampleCount, 2);
    expect(monitor.summary.p95RasterMicros, 12000);
  });

  test('summarizes rasterDuration rather than buildDuration', () {
    final monitor = LiquidGlassPerformanceMonitor.forRefreshRate(60);
    addTearDown(monitor.dispose);
    monitor.start();

    monitor.addFrameTimings([
      _timing(8000, buildMicros: 50000),
      _timing(8000, buildMicros: 50000),
    ]);

    expect(monitor.summary.p50RasterMicros, 8000);
    expect(monitor.summary.p95RasterMicros, 8000);
    expect(monitor.summary.maxRasterMicros, 8000);
  });

  test('bounds retained samples to capacity as the ring buffer wraps', () {
    final monitor = LiquidGlassPerformanceMonitor.forRefreshRate(
      60,
      capacity: 3,
    );
    addTearDown(monitor.dispose);
    monitor.start();

    monitor.addFrameTimings([
      _timing(5000),
      _timing(10000),
      _timing(15000),
      _timing(20000),
      _timing(25000),
    ]);

    expect(monitor.totalSamplesSeen, 5);
    expect(monitor.bufferedSampleCount, 3);
    final summary = monitor.summary;
    expect(summary.sampleCount, 3);
    expect(summary.capacity, 3);
    expect(summary.p50RasterMicros, 20000);
    expect(summary.p95RasterMicros, 25000);
    expect(summary.p99RasterMicros, 25000);
    expect(summary.maxRasterMicros, 25000);
    expect(summary.meanRasterMicros, 20000);
    // Retained window is 15/20/25 ms; 60 Hz target is 16.667 ms.
    expect(summary.overBudgetCount, 2);
    expect(summary.overBudgetFraction, closeTo(2 / 3, 1e-9));
  });

  test('clear resets the window without changing the running state', () {
    final monitor = LiquidGlassPerformanceMonitor.forRefreshRate(60);
    addTearDown(monitor.dispose);
    monitor.start();
    monitor.addFrameTimings([_timing(9000), _timing(18000)]);

    monitor.clear();
    expect(monitor.isRunning, isTrue);
    expect(monitor.totalSamplesSeen, 0);
    expect(monitor.bufferedSampleCount, 0);
    final emptySummary = monitor.summary;
    expect(emptySummary.isEmpty, isTrue);
    expect(emptySummary.budgetMicros, 16667);
    expect(emptySummary.overBudgetFraction, 0.0);

    monitor.addFrameTimings([_timing(7000)]);
    expect(monitor.totalSamplesSeen, 1);
    expect(monitor.bufferedSampleCount, 1);
    expect(monitor.summary.p95RasterMicros, 7000);
    expect(monitor.summary.overBudgetCount, 0);

    monitor.stop();
    monitor.clear();
    expect(monitor.isRunning, isFalse);
    expect(monitor.totalSamplesSeen, 0);
    expect(monitor.summary.isEmpty, isTrue);
  });

  test('dispose detaches once and makes every later call a no-op', () {
    final monitor = LiquidGlassPerformanceMonitor.forRefreshRate(60);
    monitor.start();
    monitor.addFrameTimings([_timing(9000)]);
    expect(monitor.bufferedSampleCount, 1);

    monitor.dispose();
    expect(monitor.isDisposed, isTrue);
    expect(monitor.isRunning, isFalse);
    expect(monitor.totalSamplesSeen, 0);
    expect(monitor.bufferedSampleCount, 0);
    expect(monitor.summary.isEmpty, isTrue);

    // Calling dispose again, or mutators after dispose, must stay safe.
    monitor.dispose();
    monitor.stop();
    monitor.clear();
    monitor.start();
    expect(monitor.isRunning, isFalse);
    monitor.addFrameTimings([_timing(9000)]);

    expect(monitor.isDisposed, isTrue);
    expect(monitor.isRunning, isFalse);
    expect(monitor.totalSamplesSeen, 0);
    expect(monitor.bufferedSampleCount, 0);
    expect(monitor.summary.isEmpty, isTrue);
  });

  test('dispose is safe before start and non-positive capacity is bounded', () {
    final neverStarted = LiquidGlassPerformanceMonitor();
    expect(neverStarted.isRunning, isFalse);
    neverStarted.dispose();
    expect(neverStarted.isDisposed, isTrue);
    expect(neverStarted.isRunning, isFalse);

    final clamped = LiquidGlassPerformanceMonitor(capacity: 0);
    addTearDown(clamped.dispose);
    expect(clamped.capacity, LiquidGlassPerformanceMonitor.defaultCapacity);
    clamped.start();
    clamped.addFrameTimings([_timing(6000)]);
    expect(clamped.bufferedSampleCount, 1);
    expect(clamped.summary.p95RasterMicros, 6000);
  });
}
