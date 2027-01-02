import 'dart:async';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:venera/foundation/android_native_bridge.dart';
import 'package:venera/foundation/appdata.dart';

/// Which layer owns Android shared-element transitions.
///
/// [nativeFallback] uses the dependency-free Android overlay when its
/// preconditions are met and falls back to the Flutter implementation per
/// flight. [vendorSharedView] additionally asks the native router to use a
/// vendor SDK provider, but only when [AndroidMotionConfig.enableVendorSdk]
/// is on (debug builds only) and the provider reports availability. No vendor
/// SDK or developer account is required for any mode.
enum AndroidMotionBackend { flutterOnly, nativeFallback, vendorSharedView }

/// Runtime switches for the Android native motion layer.
///
/// Values can be changed through appdata settings (for debug builds):
/// - `androidMotionBackend`: `flutter_only`, `native_fallback`,
///   `vendor_shared_view`
/// - `androidNativeDiagnostics`: `true` enables frame timing aggregation
/// - `androidVendorSharedView`: debug-only vendor provider opt-in
abstract final class AndroidMotionConfig {
  /// Flutter owns the transitions by default (3.5.3): the native fallback
  /// overlay's main-thread bitmap decode and per-frame channel handoff caused
  /// visible jank on high-refresh devices. Opt in through
  /// `androidMotionBackend = native_fallback` to use it.
  static AndroidMotionBackend backend = AndroidMotionBackend.flutterOnly;
  static bool enableDiagnostics = false;

  /// Release builds always ignore this flag, even if it was persisted by a
  /// debug install.
  static bool enableVendorSdk = false;

  static String _appliedKey = '';

  static String get backendWireName => switch (backend) {
    AndroidMotionBackend.flutterOnly => 'flutter_only',
    AndroidMotionBackend.nativeFallback => 'native_fallback',
    AndroidMotionBackend.vendorSharedView => 'vendor_shared_view',
  };

  static bool get allowsNativeOverlay =>
      backend != AndroidMotionBackend.flutterOnly;

  static bool get allowsVendorProvider =>
      kDebugMode &&
      enableVendorSdk &&
      backend == AndroidMotionBackend.vendorSharedView;

  static void configureFromSettings(Settings settings) {
    final requestedBackend = settings['androidMotionBackend'];
    final requestedDiagnostics = settings['androidNativeDiagnostics'] == true;
    final requestedVendor = kDebugMode && settings['androidVendorSharedView'] == true;
    final key = '$requestedBackend|$requestedDiagnostics|$requestedVendor';
    if (key == _appliedKey) return;
    _appliedKey = key;
    backend = switch (requestedBackend) {
      'flutter_only' => AndroidMotionBackend.flutterOnly,
      'native_fallback' => AndroidMotionBackend.nativeFallback,
      'vendor_shared_view' => AndroidMotionBackend.vendorSharedView,
      _ => AndroidMotionBackend.flutterOnly,
    };
    enableDiagnostics = requestedDiagnostics;
    enableVendorSdk = requestedVendor;
    unawaited(apply());
  }

  /// Applies the current switches to the native router. Safe to call from
  /// tests or debug tooling without touching appdata.
  static Future<void> apply() {
    return AndroidNativeBridge.applyMotionConfig(
      backend: backendWireName,
      enableVendorSdk: allowsVendorProvider,
    );
  }

  /// Restores the release defaults. Intended for tests.
  static void resetForTests() {
    backend = AndroidMotionBackend.flutterOnly;
    enableDiagnostics = false;
    enableVendorSdk = false;
    _appliedKey = '';
  }
}
