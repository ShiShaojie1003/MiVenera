import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:venera/components/liquid_glass/liquid_glass_helpers.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';

/// Single entry point for the optional `liquid_glass_widgets` integration.
///
/// The package works without any setup: every glass widget lazily compiles its
/// shader on first mount and paints a calibrated fallback frame until ready.
/// This bootstrap only centralises the decisions the MiVenera integration
/// prompt requires:
///
/// * call after `WidgetsFlutterBinding.ensureInitialized()`;
/// * warm up shaders opportunistically on iOS/macOS (the package's
///   [GlassWarmUpMode.auto] does exactly that) while never forcing eager shader
///   pre-loading on Android;
/// * never let a warm-up failure break the app — MiVenera's own glass is used
///   as the fallback;
/// * never block the first frame (warm-up is time-boxed and failures are
///   swallowed).
abstract final class LiquidGlassBootstrap {
  const LiquidGlassBootstrap._();

  /// Upper bound for the warm-up. Past this, widgets keep lazily loading their
  /// shaders on first mount instead of delaying app start.
  static const Duration warmUpTimeout = Duration(milliseconds: 1200);

  static bool _started = false;
  static bool _settled = false;
  static Object? _lastError;
  static Future<void>? _warmUp;

  /// Whether [start] has been called.
  static bool get started => _started;

  /// Whether warm-up finished (successfully or not).
  static bool get settled => _settled;

  /// Error captured from a failed warm-up, if any.
  static Object? get lastError => _lastError;

  /// Whether warm-up failed and the integration falls back to MiVenera's glass.
  static bool get failed => _lastError != null;

  /// Future of the warm-up attempt, or null before [start].
  static Future<void>? get warmUp => _warmUp;

  /// Starts the optional warm-up exactly once.
  ///
  /// Never throws and never returns a future that completes with an error, so
  /// callers can fire it unawaited from `main()` without risk.
  static Future<void> start({
    bool enablePerformanceMonitor = true,
    GlassWarmUpMode warmUpMode = GlassWarmUpMode.auto,
    Duration timeout = warmUpTimeout,
  }) {
    if (_warmUp != null) return _warmUp!;
    _started = true;
    _warmUp = _run(
      enablePerformanceMonitor: enablePerformanceMonitor,
      warmUpMode: warmUpMode,
      timeout: timeout,
    );
    return _warmUp!;
  }

  static Future<void> _run({
    required bool enablePerformanceMonitor,
    required GlassWarmUpMode warmUpMode,
    required Duration timeout,
  }) async {
    try {
      final effective = _effectiveWarmUpMode(warmUpMode);
      await LiquidGlassWidgets.initialize(
        enablePerformanceMonitor: enablePerformanceMonitor,
        warmUpMode: effective,
      ).timeout(timeout);
      _settled = true;
    } catch (error, stack) {
      // Warm-up is an optimisation only: a slow or broken shader pipeline must
      // never prevent the app from painting. Keep the error for diagnostics
      // and let every surface fall back to MiVenera's own glass.
      _lastError = error;
      _settled = true;
      debugPrint(
        '[liquid-glass] warm-up skipped, using MiVenera glass fallback: '
        '${error.runtimeType}',
      );
      assert(() {
        debugPrint(stack.toString());
        return true;
      }());
    }
  }

  /// Android must not force eager shader pre-loading; the package's `auto`
  /// mode skips preloading there and lazily loads each shader on mount.
  static GlassWarmUpMode _effectiveWarmUpMode(GlassWarmUpMode requested) {
    if (requested == GlassWarmUpMode.always &&
        !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android) {
      return GlassWarmUpMode.auto;
    }
    return requested;
  }

  /// Wraps [child] with the package's configuration scopes.
  ///
  /// `respectSystemAccessibility` makes glass surfaces honour Reduce Motion /
  /// High Contrast automatically. When the package throws for any reason the
  /// original child is returned unchanged.
  static Widget wrap(
    Widget child, {
    Brightness? Function(BuildContext)? brightnessResolver,
  }) {
    try {
      if (!isLiquidGlassStyle) return child;
      return Builder(
        builder: (context) => LiquidGlassWidgets.wrap(
          child: GlassAccessibilityScope(child: child),
          theme: buildLiquidGlassThemeData(),
          respectSystemAccessibility: true,
          // Upstream adaptive quality is experimental, so keep its full
          // premium→minimal range and make the budget match the active display
          // refresh rate. The explicit per-surface policy still controls
          // content roles; this scope supplies a runtime raster-pressure cap.
          adaptiveQuality: true,
          adaptiveConfig: GlassAdaptiveScopeConfig(
            adaptToDisplayRefreshRate: true,
            frostStep: true,
            debugLogDiagnostics: kDebugMode,
          ),
          brightnessResolver: brightnessResolver,
        ),
      );
    } catch (error) {
      _lastError ??= error;
      return child;
    }
  }

  @visibleForTesting
  static void debugReset() {
    _started = false;
    _settled = false;
    _lastError = null;
    _warmUp = null;
  }
}
