import 'package:flutter/widgets.dart';

/// Central motion tokens for the Miuix / HyperOS visual style.
///
/// Every Miuix animation (side sheets, page transitions, rolling headers,
/// bottom navigation and capsule reveal) reads its timing from here instead of
/// scattering hard-coded durations and curves through pages.
abstract final class MiuixMotion {
  /// Shared decelerating curve used by page and sheet entrances.
  static const Curve standard = Cubic(0.22, 1.0, 0.36, 1.0);

  /// Emphasised quick-response / long-settle curve for side sheets.
  static const Curve emphasised = Cubic(0.16, 1.0, 0.30, 1.0);

  /// Symmetric ease-in used while dismissing side sheets and overlays.
  static const Curve exit = Cubic(0.40, 0.0, 1.0, 1.0);

  /// Curve for the floating bottom capsule hide/show motion.
  static const Curve capsule = Curves.easeOutCubic;

  /// Curve for whole-page tab switching when not following a finger.
  static const Curve pageTab = Curves.easeOutCubic;

  /// Curve used to collapse/restore the rolling page title.
  static const Curve header = Cubic(0.22, 1.0, 0.36, 1.0);

  static const Duration pagePush = Duration(milliseconds: 320);
  static const Duration pagePop = Duration(milliseconds: 260);

  /// Settings destinations keep a slower, more deliberate cover motion.
  static const Duration settingsPush = Duration(milliseconds: 680);
  static const Duration settingsPop = Duration(milliseconds: 420);

  static const Duration sideSheetOpen = Duration(milliseconds: 300);
  static const Duration sideSheetClose = Duration(milliseconds: 240);

  static const Duration tabSwitch = Duration(milliseconds: 300);
  static const Duration bottomBarHide = Duration(milliseconds: 220);
  static const Duration bottomBarShow = Duration(milliseconds: 180);
  static const Duration popup = Duration(milliseconds: 160);

  /// Scroll distance that must accumulate before the bottom capsule toggles.
  static const double bottomBarHideThreshold = 12.0;
  static const double bottomBarShowThreshold = 8.0;
  static const double bottomBarBoundsTolerance = 0.5;

  static bool reduceMotionOf(BuildContext? context) {
    if (context == null) return false;
    return MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  }

  static Duration resolve(BuildContext? context, Duration duration) =>
      reduceMotionOf(context) ? Duration.zero : duration;

}

/// Direction of a [MiuixCancelableMotionController].
enum MiuixMotionDirection { forward, reverse, idle }

/// Whether a motion value is settled or moving.
enum MiuixMotionPhase { idle, animating }

/// A small cancellable motion state shared by side sheets, headers and the
/// bottom navigation.
///
/// Retargeting while an animation is running always stops the previous ticker
/// and starts from the current visual value, so rapid taps, reversals and
/// route transitions cannot leave the visual state between two targets.
/// The controller is intentionally owned by the state that created it and
/// must be disposed with [dispose].
class MiuixCancelableMotionController {
  MiuixCancelableMotionController({
    required TickerProvider vsync,
    double initialValue = 0.0,
    Duration duration = MiuixMotion.tabSwitch,
  }) : _controller = AnimationController(
         vsync: vsync,
         value: initialValue.clamp(0.0, 1.0).toDouble(),
         duration: duration,
       );

  final AnimationController _controller;

  double _target = 0.0;
  MiuixMotionDirection _direction = MiuixMotionDirection.idle;
  MiuixMotionPhase _phase = MiuixMotionPhase.idle;
  TickerFuture? _tickerFuture;

  Animation<double> get animation => _controller;
  double get value => _controller.value;
  double get target => _target;
  bool get isAnimating => _controller.isAnimating;
  MiuixMotionDirection get direction => _direction;
  MiuixMotionPhase get phase => _phase;
  bool get isDisposed => _disposed;
  bool _disposed = false;

  void addListener(VoidCallback listener) => _controller.addListener(listener);
  void removeListener(VoidCallback listener) =>
      _controller.removeListener(listener);
  void addStatusListener(AnimationStatusListener listener) =>
      _controller.addStatusListener(listener);
  void removeStatusListener(AnimationStatusListener listener) =>
      _controller.removeStatusListener(listener);

  /// Moves to [target]. A new target cancels the previous animation and
  /// continues from the current visual value.
  TickerFuture? animateTo(
    double target, {
    Duration? duration,
    Curve? curve,
    bool reduceMotion = false,
  }) {
    if (_disposed) return null;
    final normalized = target.clamp(0.0, 1.0).toDouble();
    _target = normalized;
    final delta = normalized - _controller.value;
    if (reduceMotion || delta.abs() <= 0.0005) {
      stop();
      _controller.value = normalized;
      _direction = MiuixMotionDirection.idle;
      _phase = MiuixMotionPhase.idle;
      return null;
    }
    _direction = delta > 0
        ? MiuixMotionDirection.forward
        : MiuixMotionDirection.reverse;
    _phase = MiuixMotionPhase.animating;
    final future = _controller.animateTo(
      normalized,
      duration: duration ?? _controller.duration,
      curve: curve ?? Curves.linear,
    );
    _tickerFuture = future;
    future.whenCompleteOrCancel(() {
      if (identical(_tickerFuture, future)) {
        _tickerFuture = null;
        _phase = MiuixMotionPhase.idle;
        _direction = MiuixMotionDirection.idle;
      }
    });
    return future;
  }

  /// Alias that makes direction explicit for callers.
  TickerFuture? reverseTo(
    double target, {
    Duration? duration,
    Curve? curve,
    bool reduceMotion = false,
  }) => animateTo(
    target,
    duration: duration,
    curve: curve,
    reduceMotion: reduceMotion,
  );

  void snapTo(double target) {
    if (_disposed) return;
    stop();
    final normalized = target.clamp(0.0, 1.0).toDouble();
    _target = normalized;
    _controller.value = normalized;
    _direction = MiuixMotionDirection.idle;
    _phase = MiuixMotionPhase.idle;
  }

  void stop() {
    if (_disposed) return;
    _controller.stop();
    _tickerFuture = null;
    _phase = MiuixMotionPhase.idle;
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _controller.dispose();
  }
}

/// Whether [context] requests that animations be skipped.
bool miuixReduceMotion(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;
