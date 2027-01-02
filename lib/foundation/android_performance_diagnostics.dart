import 'dart:async';

import 'package:flutter/painting.dart' show PaintingBinding;
import 'package:flutter/scheduler.dart';

import 'android_motion_config.dart';
import 'android_native_bridge.dart';
import 'image_provider/image_bytes_cache.dart';

/// Aggregated Flutter frame timings, the native Android FrameMetrics snapshot
/// and shared-view usage counters. Collection starts when
/// `androidNativeDiagnostics` is enabled (on by default on Android) and can be
/// stopped through the same setting.
class AndroidPerformanceDiagnostics {
  AndroidPerformanceDiagnostics._();

  static final AndroidPerformanceDiagnostics instance =
      AndroidPerformanceDiagnostics._();

  bool _running = false;
  DateTime? _startedAt;

  int frameCount = 0;
  int droppedFrames = 0;

  /// Frames missing a 2-vsync budget (16.7 ms at 120 Hz / 33.3 ms at 60 Hz),
  /// the threshold users actually perceive as a visible hitch instead of
  /// merely a 60 fps-paced frame on a 120 Hz panel.
  int over2xFrames = 0;
  double totalBuildMs = 0;
  double totalRasterMs = 0;
  double totalMs = 0;
  double maxBuildMs = 0;
  double maxRasterMs = 0;
  double maxTotalMs = 0;

  bool get isRunning => _running;

  void syncWithConfig() {
    if (AndroidMotionConfig.enableDiagnostics && !_running) {
      start();
    } else if (!AndroidMotionConfig.enableDiagnostics && _running) {
      stop();
    }
  }

  void start() {
    if (_running) return;
    _running = true;
    _startedAt ??= DateTime.now();
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
    if (AndroidNativeBridge.isAndroid) {
      unawaited(AndroidNativeBridge.setFrameMetricsEnabled(true));
    }
  }

  void stop() {
    if (!_running) return;
    _running = false;
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
    if (AndroidNativeBridge.isAndroid) {
      unawaited(AndroidNativeBridge.setFrameMetricsEnabled(false));
    }
  }

  void reset() {
    frameCount = 0;
    droppedFrames = 0;
    over2xFrames = 0;
    totalBuildMs = 0;
    totalRasterMs = 0;
    totalMs = 0;
    maxBuildMs = 0;
    maxRasterMs = 0;
    maxTotalMs = 0;
  }

  void _onTimings(List<FrameTiming> timings) {
    if (!_running || timings.isEmpty) return;
    final refreshRate = AndroidNativeBridge.capabilitySnapshot.refreshRate;
    final effectiveRate = refreshRate > 0 ? refreshRate : 60.0;
    final budgetUs = 1000000.0 / effectiveRate;
    for (final timing in timings) {
      final buildMs = timing.buildDuration.inMicroseconds / 1000.0;
      final rasterMs = timing.rasterDuration.inMicroseconds / 1000.0;
      final total = timing.totalSpan.inMicroseconds / 1000.0;
      frameCount++;
      totalBuildMs += buildMs;
      totalRasterMs += rasterMs;
      totalMs += total;
      if (buildMs > maxBuildMs) maxBuildMs = buildMs;
      if (rasterMs > maxRasterMs) maxRasterMs = rasterMs;
      if (total > maxTotalMs) maxTotalMs = total;
      if (timing.totalSpan.inMicroseconds > budgetUs) droppedFrames++;
      if (timing.totalSpan.inMicroseconds > budgetUs * 2) over2xFrames++;
    }
  }

  Map<String, Object?> flutterSummary() {
    final count = frameCount == 0 ? 1 : frameCount;
    return <String, Object?>{
      'frames': frameCount,
      'dropped': droppedFrames,
      'over2x': over2xFrames,
      'avgBuildMs': totalBuildMs / count,
      'avgRasterMs': totalRasterMs / count,
      'avgTotalMs': totalMs / count,
      'maxBuildMs': maxBuildMs,
      'maxRasterMs': maxRasterMs,
      'maxTotalMs': maxTotalMs,
    };
  }

  /// Snapshot built without any platform call: motion backend, capabilities,
  /// shared-view counters, Flutter timings and image cache statistics.
  Map<String, Object?> snapshotLocal() {
    final cache = PaintingBinding.instance.imageCache;
    final startedAt = _startedAt;
    final capabilities = AndroidNativeBridge.capabilitySnapshot;
    return <String, Object?>{
      'backend': AndroidMotionConfig.backendWireName,
      'diagnosticsEnabled': AndroidMotionConfig.enableDiagnostics,
      'running': _running,
      'elapsedSeconds': startedAt == null
          ? 0
          : DateTime.now().difference(startedAt).inMilliseconds / 1000.0,
      'capabilities': <String, Object?>{
        'sdkInt': capabilities.sdkInt,
        'refreshRate': capabilities.refreshRate,
        'predictiveBack': capabilities.predictiveBack,
        'nativeSharedViewFallback': capabilities.nativeSharedViewFallback,
        'vendorSharedViewKit': capabilities.vendorSharedViewKitPresent,
        'supportsFrameMetrics': capabilities.supportsFrameMetrics,
        'miPushSdkPresent': capabilities.miPushSdkPresent,
      },
      'sharedView': AndroidNativeBridge.sharedViewStats.toMap(),
      'flutter': flutterSummary(),
      'imageCache': <String, Object?>{
        'liveCount': cache.liveImageCount,
        'pendingCount': cache.pendingImageCount,
        'currentSize': cache.currentSize,
        'currentSizeBytes': cache.currentSizeBytes,
        'nativeBytesHits': ImageBytesCache.hits,
        'nativeBytesMisses': ImageBytesCache.misses,
        'nativeBytesHitRate': ImageBytesCache.hitRate,
        'nativeBytesEntries': ImageBytesCache.length,
        'nativeBytesTotalBytes': ImageBytesCache.totalBytes,
      },
    };
  }

  /// Snapshot combining the local state with the native FrameMetrics query.
  Future<Map<String, Object?>> snapshot({bool reset = false}) async {
    final result = snapshotLocal();
    if (AndroidNativeBridge.isAndroid && _running) {
      result['android'] = await AndroidNativeBridge.frameMetrics(
        reset: reset,
      );
    }
    if (reset) {
      this.reset();
      AndroidNativeBridge.resetSharedViewStats();
      ImageBytesCache.resetStats();
    }
    return result;
  }
}
