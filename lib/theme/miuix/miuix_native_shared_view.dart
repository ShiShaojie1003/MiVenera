import 'dart:async';
import 'dart:ui' show Color, Rect;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show ImageProvider, MemoryImage;

import 'package:venera/foundation/android_motion_config.dart';
import 'package:venera/foundation/android_native_bridge.dart';
import 'package:venera/foundation/image_provider/image_bytes_cache.dart';

/// Synchronous lookup of encoded image bytes that were already loaded for the
/// displayed cover. Never touches the network or disk.
Uint8List? miuixCachedImageBytes(ImageProvider? provider) {
  if (provider == null) return null;
  // MemoryImage already carries its encoded bytes; do not count it as a byte
  // cache miss. BaseImageProvider images still go through the bounded cache.
  if (provider is MemoryImage) return provider.bytes;
  return ImageBytesCache.lookup(provider);
}

/// Unique transaction id factory for native shared-view flights.
abstract final class MiuixNativeSharedViewId {
  static int _sequence = 0;

  static String next(String prefix) => '$prefix:${++_sequence}';
}

/// Drives one optional Android shared-view overlay from a Flutter motion
/// progress source.
///
/// The controller never replaces Flutter's own animation: it is created only
/// when the platform capability snapshot, runtime config, image bytes and both
/// endpoint rectangles are available. If the native channel declines or
/// fails, [overlayActive] never becomes true and the Flutter Hero/route
/// transition keeps drawing. Once the overlay is confirmed mounted, the
/// Flutter flight surface goes transparent and this controller streams the
/// same progress value (coalesced to at most one in-flight call) so both
/// layers cannot drift apart.
class MiuixNativeSharedViewController extends ChangeNotifier {
  MiuixNativeSharedViewController({
    required this.id,
    required this.startRect,
    required this.endRect,
    required this.startRadius,
    required this.endRadius,
    required this.backgroundColor,
    this.imageBytes,
    this.fadeOutStart,
    this.fadeOutEnd,
  });

  final String id;
  final Rect startRect;
  final Rect endRect;
  final double startRadius;
  final double endRadius;
  final Color backgroundColor;
  final Uint8List? imageBytes;
  final double? fadeOutStart;
  final double? fadeOutEnd;

  AndroidSharedViewSession? _session;
  bool _attached = false;
  bool _active = false;
  bool _terminal = false;
  bool _disposed = false;
  bool _flushing = false;
  double _latestProgress = 0;
  double _sentProgress = -1;

  /// True once Android confirmed the overlay is on screen. Flutter should stop
  /// painting its own copy of the shared element while this is true.
  bool get overlayActive => _active;

  bool get isTerminal => _terminal;

  bool get isDisposed => _disposed;

  double get lastProgress => _latestProgress;

  /// True when the capability snapshot and runtime switches allow the optional
  /// native overlay.
  static bool get platformAllowsNativeOverlay {
    if (!AndroidNativeBridge.isAndroid) return false;
    if (!AndroidMotionConfig.allowsNativeOverlay) return false;
    final snapshot = AndroidNativeBridge.capabilitySnapshot;
    if (snapshot.nativeSharedViewFallback) return true;
    return AndroidMotionConfig.allowsVendorProvider &&
        snapshot.vendorSharedViewKitPresent;
  }

  void attach(double initialProgress) {
    if (_disposed || _terminal || _attached) return;
    _attached = true;
    _latestProgress = initialProgress.clamp(0.0, 1.0).toDouble();
    unawaited(_open());
  }

  Future<void> _open() async {
    final session = await AndroidNativeBridge.openSharedView(
      id: id,
      startRect: startRect,
      endRect: endRect,
      startRadius: startRadius,
      endRadius: endRadius,
      progress: _latestProgress,
      backgroundColor: backgroundColor.toARGB32(),
      imageBytes: imageBytes,
      animate: false,
      fadeOutStart: fadeOutStart,
      fadeOutEnd: fadeOutEnd,
    );
    if (session == null) return;
    if (_disposed || _terminal) {
      await session.close();
      return;
    }
    _session = session;
    _active = true;
    _sentProgress = -1;
    if (!_disposed) notifyListeners();
    unawaited(_flushProgress());
  }

  /// Feeds the current normalized progress (0 = source, 1 = destination).
  void update(double progress) {
    if (_disposed || _terminal) return;
    final value = progress.clamp(0.0, 1.0).toDouble();
    if (value == _latestProgress) return;
    _latestProgress = value;
    if (_active && _session != null) unawaited(_flushProgress());
  }

  Future<void> _flushProgress() async {
    if (_flushing) return;
    _flushing = true;
    try {
      while (!_disposed &&
          !_terminal &&
          _session != null &&
          _latestProgress != _sentProgress) {
        final session = _session;
        if (session == null) break;
        final value = _latestProgress;
        _sentProgress = value;
        await session.updateProgress(value);
      }
    } finally {
      _flushing = false;
    }
  }

  /// Marks the flight as finished. [forward] chooses the native tail:
  /// `finish` settles to the destination, `cancel` returns to the source from
  /// the currently painted progress (never from 1.0).
  void complete({required bool forward, int durationMs = 220}) {
    if (_disposed || _terminal) return;
    _terminal = true;
    final session = _session;
    if (session == null) return;
    _session = null;
    if (forward) {
      unawaited(session.finish(durationMs: durationMs));
    } else {
      unawaited(session.cancel(durationMs: durationMs));
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    final session = _session;
    _session = null;
    _active = false;
    if (session != null && !_terminal) {
      if (_latestProgress >= 0.5) {
        unawaited(session.finish());
      } else {
        unawaited(session.cancel());
      }
    }
    super.dispose();
  }
}
