import 'dart:async';
import 'dart:ui' show PlatformDispatcher, Rect;

import 'package:flutter/foundation.dart'
    show
        TargetPlatform,
        defaultTargetPlatform,
        immutable,
        kIsWeb,
        visibleForTesting;
import 'package:flutter/services.dart';

/// Cached native capability snapshot for the current Android device.
///
/// Flutter reads this object instead of calling the capability channel on
/// every frame. The snapshot is refreshed only at startup, on foreground
/// resume, or when the motion settings change.
@immutable
class AndroidCapabilitySnapshot {
  const AndroidCapabilitySnapshot({
    required this.sdkInt,
    required this.refreshRate,
    required this.predictiveBack,
    required this.nativeSharedViewFallback,
    required this.vendorSharedViewKitPresent,
    required this.miPushSdkPresent,
    this.supportsEdgeToEdge = false,
    this.supportsWindowFrameRate = false,
    this.supportsFrameMetrics = false,
    this.manufacturer = '',
    this.brand = '',
    this.model = '',
  });

  static const empty = AndroidCapabilitySnapshot(
    sdkInt: 0,
    refreshRate: 0,
    predictiveBack: false,
    nativeSharedViewFallback: false,
    vendorSharedViewKitPresent: false,
    miPushSdkPresent: false,
  );

  factory AndroidCapabilitySnapshot.fromMap(Map<String, dynamic> map) {
    if (map.isEmpty) return empty;
    return AndroidCapabilitySnapshot(
      sdkInt: _intOf(map['sdkInt']),
      refreshRate: _doubleOf(map['refreshRate'], 60),
      predictiveBack: map['supportsPredictiveBack'] == true,
      nativeSharedViewFallback: map['supportsNativeSharedViewFallback'] == true,
      vendorSharedViewKitPresent: map['sharedViewKitPresent'] == true,
      miPushSdkPresent: map['miPushSdkPresent'] == true,
      supportsEdgeToEdge: map['supportsEdgeToEdge'] == true,
      supportsWindowFrameRate: map['supportsWindowFrameRate'] == true,
      supportsFrameMetrics: map['supportsFrameMetrics'] == true,
      manufacturer: map['manufacturer']?.toString() ?? '',
      brand: map['brand']?.toString() ?? '',
      model: map['model']?.toString() ?? '',
    );
  }

  final int sdkInt;
  final double refreshRate;
  final bool predictiveBack;
  final bool nativeSharedViewFallback;
  final bool vendorSharedViewKitPresent;
  final bool miPushSdkPresent;
  final bool supportsEdgeToEdge;
  final bool supportsWindowFrameRate;
  final bool supportsFrameMetrics;
  final String manufacturer;
  final String brand;
  final String model;

  bool get isLoaded => sdkInt > 0 || refreshRate > 0;

  static int _intOf(Object? value) => value is num ? value.toInt() : 0;

  static double _doubleOf(Object? value, double fallback) =>
      value is num && value.isFinite ? value.toDouble() : fallback;

  @override
  String toString() =>
      'AndroidCapabilitySnapshot(sdk=$sdkInt, rate=$refreshRate, '
      'fallback=$nativeSharedViewFallback, vendor=$vendorSharedViewKitPresent)';
}

/// Process-lifetime counters for the optional native shared-view overlay.
///
/// Exported in the diagnostics report so a bug report can show whether the
/// native path was attempted, accepted or declined on the device.
@immutable
class AndroidSharedViewStats {
  const AndroidSharedViewStats({
    this.openAttempts = 0,
    this.openSuccesses = 0,
    this.openFailures = 0,
    this.progressCalls = 0,
    this.finishCalls = 0,
    this.cancelCalls = 0,
    this.closeCalls = 0,
  });

  final int openAttempts;
  final int openSuccesses;
  final int openFailures;
  final int progressCalls;
  final int finishCalls;
  final int cancelCalls;
  final int closeCalls;

  Map<String, Object> toMap() => <String, Object>{
    'openAttempts': openAttempts,
    'openSuccesses': openSuccesses,
    'openFailures': openFailures,
    'progressCalls': progressCalls,
    'finishCalls': finishCalls,
    'cancelCalls': cancelCalls,
    'closeCalls': closeCalls,
  };
}

/// Android-specific bridge used by the motion and system capability layers.
///
/// Every method is safe on non-Android targets. The shared-view bridge is an
/// optional native overlay, so callers must keep the existing Flutter Hero or
/// route animation as the visual fallback. This is important for open-source
/// builds where a vendor SDK is intentionally absent.
///
/// Platform calls also tolerate a missing handler (`MissingPluginException`)
/// and arbitrary channel failures: the bridge never throws to the caller so a
/// broken ROM or a stripped build can never block navigation.
abstract final class AndroidNativeBridge {
  static const _sharedView = MethodChannel('venera/android_shared_view');
  static const _capabilities = MethodChannel('venera/android_capabilities');
  static const _xiaomi = MethodChannel('venera/xiaomi_capabilities');

  static int _sessionSequence = 0;
  static AndroidSharedViewSession? _activeSession;
  static int _sharedOpenAttempts = 0;
  static int _sharedOpenSuccesses = 0;
  static int _sharedOpenFailures = 0;
  static int _sharedProgressCalls = 0;
  static int _sharedFinishCalls = 0;
  static int _sharedCancelCalls = 0;
  static int _sharedCloseCalls = 0;
  static AndroidCapabilitySnapshot _capabilitySnapshot =
      AndroidCapabilitySnapshot.empty;
  static bool _capabilitySnapshotLoaded = false;
  static Future<AndroidCapabilitySnapshot>? _capabilityRequest;

  static bool get isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static AndroidSharedViewStats get sharedViewStats => AndroidSharedViewStats(
    openAttempts: _sharedOpenAttempts,
    openSuccesses: _sharedOpenSuccesses,
    openFailures: _sharedOpenFailures,
    progressCalls: _sharedProgressCalls,
    finishCalls: _sharedFinishCalls,
    cancelCalls: _sharedCancelCalls,
    closeCalls: _sharedCloseCalls,
  );

  static void resetSharedViewStats() {
    _sharedOpenAttempts = 0;
    _sharedOpenSuccesses = 0;
    _sharedOpenFailures = 0;
    _sharedProgressCalls = 0;
    _sharedFinishCalls = 0;
    _sharedCancelCalls = 0;
    _sharedCloseCalls = 0;
  }

  /// Cached capabilities. Empty until [refreshCapabilities] (or the startup
  /// call in `init`) completes, so native motion stays off on first frames.
  static AndroidCapabilitySnapshot get capabilitySnapshot =>
      _capabilitySnapshot;

  @visibleForTesting
  static void debugSetCapabilitySnapshot(AndroidCapabilitySnapshot snapshot) {
    _capabilitySnapshot = snapshot;
    _capabilitySnapshotLoaded = true;
  }

  static Future<AndroidCapabilitySnapshot> refreshCapabilities() {
    _capabilitySnapshotLoaded = false;
    return ensureCapabilities();
  }

  static Future<AndroidCapabilitySnapshot> ensureCapabilities() {
    if (_capabilitySnapshotLoaded) {
      return Future<AndroidCapabilitySnapshot>.value(_capabilitySnapshot);
    }
    final pending = _capabilityRequest;
    if (pending != null) return pending;
    final request = _loadCapabilities().whenComplete(() {
      _capabilityRequest = null;
    });
    _capabilityRequest = request;
    return request;
  }

  static Future<AndroidCapabilitySnapshot> _loadCapabilities() async {
    if (!isAndroid) {
      _capabilitySnapshot = AndroidCapabilitySnapshot.empty;
      _capabilitySnapshotLoaded = true;
      return _capabilitySnapshot;
    }
    final map = await capabilities();
    if (map.isNotEmpty) {
      _capabilitySnapshot = AndroidCapabilitySnapshot.fromMap(map);
    }
    _capabilitySnapshotLoaded = true;
    return _capabilitySnapshot;
  }

  static Future<Map<String, dynamic>> capabilities() async {
    if (!isAndroid) return const <String, dynamic>{};
    try {
      final value = await _capabilities.invokeMethod<Object?>('get');
      return _asStringMap(value);
    } catch (_) {
      return const <String, dynamic>{};
    }
  }

  static Future<void> applyMotionConfig({
    required String backend,
    required bool enableVendorSdk,
  }) async {
    if (!isAndroid) return;
    try {
      await _sharedView.invokeMethod<bool>('configure', <String, Object?>{
        'backend': backend,
        'enableVendorSdk': enableVendorSdk,
      });
    } catch (_) {
      // Older or stripped builds keep the native fallback default.
    }
  }

  static Future<bool> requestAnimationRefreshRate([double? rate]) async {
    if (!isAndroid) return false;
    try {
      return await _capabilities.invokeMethod<bool>(
            'requestAnimationRefreshRate',
            rate == null ? null : <String, Object?>{'rate': rate},
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// Registers or clears a priority-overlay Android back callback while the
  /// search page's input is focused.
  ///
  /// On API 34+ the callback forwards predictive-back events to Flutter's
  /// back-gesture channel, so the search route receives `start/update/commit`
  /// even while the IME is visible. On older APIs (33) it forwards a plain
  /// back press. Non-Android targets and stripped builds quietly return false.
  static Future<bool> setSearchBackOverlay(bool enabled) async {
    if (!isAndroid) return false;
    try {
      return await _capabilities.invokeMethod<bool>(
            'setBackGestureOverlay',
            <String, Object?>{'enabled': enabled},
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> setFrameMetricsEnabled(bool enabled) async {
    if (!isAndroid) return false;
    try {
      return await _capabilities.invokeMethod<bool>(
            'setFrameMetricsEnabled',
            <String, Object?>{'enabled': enabled},
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<Map<String, dynamic>> frameMetrics({bool reset = false}) async {
    if (!isAndroid) return const <String, dynamic>{};
    try {
      final value = await _capabilities
          .invokeMethod<Object?>('getFrameMetrics', <String, Object?>{
            'reset': reset,
          })
          .timeout(const Duration(seconds: 2));
      return _asStringMap(value);
    } catch (_) {
      return const <String, dynamic>{};
    }
  }

  static Future<XiaomiCapabilities> xiaomiCapabilities() async {
    if (!isAndroid) return const XiaomiCapabilities.empty();
    try {
      final value = await _xiaomi.invokeMethod<Object?>('get');
      return XiaomiCapabilities(_asStringMap(value));
    } catch (_) {
      return const XiaomiCapabilities.empty();
    }
  }

  static Future<bool> isSharedViewAvailable() async {
    if (!isAndroid) return false;
    try {
      return await _sharedView.invokeMethod<bool>('isAvailable') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Opens the native shared-view overlay. Coordinates are Flutter logical
  /// pixels relative to the Android content view; the bridge multiplies them
  /// by the device pixel ratio before sending them to Android.
  ///
  /// [id] identifies this animation. Callers that coordinate multiple flights
  /// should pass a stable prefix; omitted ids are generated uniquely so stale
  /// sessions can never dismiss a newer overlay. The native host keeps at most
  /// one active overlay and closes any previous one before opening.
  ///
  /// [devicePixelRatio] is only an override for callers (and tests) that
  /// already resolved the view ratio; production code can leave it null.
  static Future<AndroidSharedViewSession?> openSharedView({
    String? id,
    required Rect startRect,
    required Rect endRect,
    double startRadius = 8,
    double endRadius = 14,
    double progress = 0,
    int durationMs = 360,
    int backgroundColor = 0x00000000,
    Uint8List? imageBytes,
    bool animate = false,
    double? fadeOutStart,
    double? fadeOutEnd,
    double? devicePixelRatio,
  }) async {
    if (!isAndroid) return null;
    _sharedOpenAttempts++;
    final previous = _activeSession;
    if (previous != null && !previous.isClosed) {
      // One native shared-view transaction at a time. Closing the previous
      // session before opening the new one prevents two overlays from fighting
      // over the same GC/stack position.
      await previous.close();
    }
    final sessionId =
        id ??
        'shared-view-${++_sessionSequence}-${DateTime.now().microsecondsSinceEpoch}';
    final dpr = devicePixelRatio ?? _devicePixelRatio;
    final arguments = <String, Object?>{
      'id': sessionId,
      'startRect': _rectData(startRect, dpr),
      'endRect': _rectData(endRect, dpr),
      'startRadius': startRadius * dpr,
      'endRadius': endRadius * dpr,
      'progress': progress.clamp(0, 1).toDouble(),
      'durationMs': durationMs,
      'backgroundColor': backgroundColor,
      'animate': animate,
      if (imageBytes != null) 'imageBytes': imageBytes,
      if (fadeOutStart != null) 'fadeOutStart': fadeOutStart,
      if (fadeOutEnd != null) 'fadeOutEnd': fadeOutEnd,
    };
    try {
      final opened =
          await _sharedView.invokeMethod<bool>('open', arguments) ?? false;
      if (!opened) {
        _sharedOpenFailures++;
        return null;
      }
      _sharedOpenSuccesses++;
      final session = AndroidSharedViewSession._(sessionId);
      _activeSession = session;
      return session;
    } catch (_) {
      _sharedOpenFailures++;
      return null;
    }
  }

  static void _forgetActive(AndroidSharedViewSession session) {
    if (identical(_activeSession, session)) _activeSession = null;
  }

  static double get _devicePixelRatio {
    // PlatformDispatcher is read lazily to keep this class safe for background
    // isolates and unit tests that do not bind Flutter widgets.
    return PlatformDispatcher.instance.implicitView?.devicePixelRatio ?? 1;
  }

  static List<double> _rectData(Rect rect, double dpr) => <double>[
    rect.left * dpr,
    rect.top * dpr,
    rect.width * dpr,
    rect.height * dpr,
  ];

  static Map<String, dynamic> _asStringMap(Object? value) {
    if (value is! Map) return const <String, dynamic>{};
    return value.map((key, value) => MapEntry(key.toString(), value));
  }
}

/// Handle for a single interactive native shared-view transaction.
///
/// The native layer owns the animation clock only for `finish`/`cancel` tail
/// animations. Flutter drives `updateProgress` and marks the session closed
/// as soon as it hands the overlay a final direction; later calls become
/// no-ops so a stale route cannot dismiss a newer transaction.
class AndroidSharedViewSession {
  AndroidSharedViewSession._(this.id);

  final String id;

  bool _closed = false;

  bool get isClosed => _closed;

  Future<void> updateProgress(double progress) async {
    if (_closed) return;
    AndroidNativeBridge._sharedProgressCalls++;
    try {
      await AndroidNativeBridge._sharedView.invokeMethod<bool>(
        'updateProgress',
        <String, Object?>{
          'id': id,
          'progress': progress.clamp(0, 1).toDouble(),
        },
      );
    } catch (_) {
      // Flutter Hero remains visible as the fallback when a ROM closes the
      // overlay unexpectedly.
    }
  }

  Future<void> finish({int durationMs = 220}) async {
    if (_closed) return;
    _closed = true;
    AndroidNativeBridge._sharedFinishCalls++;
    AndroidNativeBridge._forgetActive(this);
    try {
      await AndroidNativeBridge._sharedView.invokeMethod<bool>(
        'finish',
        <String, Object?>{'id': id, 'durationMs': durationMs},
      );
    } catch (_) {
      // Safe no-op. The route transition still completes in Flutter.
    }
  }

  Future<void> cancel({int durationMs = 180}) async {
    if (_closed) return;
    _closed = true;
    AndroidNativeBridge._sharedCancelCalls++;
    AndroidNativeBridge._forgetActive(this);
    try {
      await AndroidNativeBridge._sharedView.invokeMethod<bool>(
        'cancel',
        <String, Object?>{'id': id, 'durationMs': durationMs},
      );
    } catch (_) {
      // Safe no-op. The route transition still reverses in Flutter.
    }
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    AndroidNativeBridge._sharedCloseCalls++;
    AndroidNativeBridge._forgetActive(this);
    try {
      await AndroidNativeBridge._sharedView.invokeMethod<void>(
        'close',
        <String, Object?>{'id': id},
      );
    } catch (_) {
      // Safe no-op.
    }
  }
}

/// Optional Xiaomi developer-protocol probe result returned by Android.
///
/// The flags only report whether compatible SDK classes are bundled. They do
/// not imply platform review, server configuration or user consent, so the
/// defaults keep vendor services disabled (`usesFallback == true`).
class XiaomiCapabilities {
  const XiaomiCapabilities(Map<String, dynamic> values) : _values = values;

  const XiaomiCapabilities.empty() : _values = const <String, dynamic>{};

  final Map<String, dynamic> _values;

  bool get miPushSdkPresent => _values['miPushSdkPresent'] == true;
  bool get xiaomiAccountSdkPresent =>
      _values['xiaomiAccountSdkPresent'] == true;
  bool get cloudKitSdkPresent => _values['cloudKitSdkPresent'] == true;
  bool get credentialsConfigured => _values['credentialsConfigured'] == true;
  bool get requiresDeveloperAccount =>
      _values['requiresDeveloperAccount'] != false;
  bool get usesFallback => _values['usesFallback'] != false;
}
