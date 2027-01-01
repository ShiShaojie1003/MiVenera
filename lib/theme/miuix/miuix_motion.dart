import 'package:flutter/physics.dart';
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
  // The old curve had an almost vertical first segment. At 60/90 Hz that
  // turns a one-frame route sample into a visible jump, especially when a
  // Hero and its page transition are both painting. This curve keeps the
  // same quick HyperOS feel with a finite initial slope.
  static const Curve emphasised = Cubic(0.18, 0.82, 0.28, 1.0);

  /// Curve used for interactive handoffs and interrupted Hero flights.
  /// It has no steep first frame, so a reverse can start at the exact painted
  /// value without a perceptible velocity discontinuity.
  static const Curve interactive = Cubic(0.20, 0.76, 0.30, 1.0);

  /// Symmetric ease-in used while dismissing side sheets and overlays.
  static const Curve exit = Cubic(0.28, 0.0, 0.58, 1.0);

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

  /// Medium-damped spring used after a user gesture is released.
  ///
  /// It starts from the current value and the release velocity rather than
  /// restarting a fixed-duration curve from zero, so predictive-back cancel
  /// and commit keep their continuity.
  static const SpringDescription settleSpring = SpringDescription(
    mass: 1.0,
    stiffness: 420.0,
    damping: 38.0,
  );

  /// Slightly under-damped spring used by docked/side-panel progress.
  /// It starts quickly, settles smoothly and leaves only a small overshoot.
  static const SpringDescription sideSheetSpring = SpringDescription(
    mass: 1.0,
    stiffness: 460.0,
    damping: 34.0,
  );

  static const Tolerance springTolerance = Tolerance(
    distance: 0.001,
    velocity: 0.02,
  );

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

  /// Current progress velocity in units/second. Read before retargeting so a
  /// spring/curve handoff can continue from the painted frame.
  double get velocity => _controller.velocity;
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

  /// Springs toward [target] from the current value, preserving release
  /// velocity (in progress units per second).
  TickerFuture? springTo(
    double target, {
    double velocity = 0.0,
    SpringDescription? spring,
    bool reduceMotion = false,
  }) {
    if (_disposed) return null;
    final normalized = target.clamp(0.0, 1.0).toDouble();
    if (reduceMotion) {
      stop();
      _controller.value = normalized;
      _target = normalized;
      _direction = MiuixMotionDirection.idle;
      _phase = MiuixMotionPhase.idle;
      return null;
    }
    final start = _controller.value;
    if ((normalized - start).abs() <= 0.0005 && velocity.abs() <= 0.01) {
      stop();
      _controller.value = normalized;
      _target = normalized;
      _direction = MiuixMotionDirection.idle;
      _phase = MiuixMotionPhase.idle;
      return null;
    }
    stop();
    _target = normalized;
    _direction = normalized >= start
        ? MiuixMotionDirection.forward
        : MiuixMotionDirection.reverse;
    _phase = MiuixMotionPhase.animating;
    final simulation = SpringSimulation(
      spring ?? MiuixMotion.settleSpring,
      start,
      normalized,
      velocity.clamp(-3.0, 3.0).toDouble(),
      tolerance: MiuixMotion.springTolerance,
    );
    final future = _controller.animateWith(simulation);
    _tickerFuture = future;
    future.whenCompleteOrCancel(() {
      if (identical(_tickerFuture, future)) {
        _tickerFuture = null;
        _phase = MiuixMotionPhase.idle;
        _direction = MiuixMotionDirection.idle;
        if (!_disposed) {
          // A spring simulation completes a hair inside its tolerance. Pin
          // the final frame to the exact endpoint so surfaces never rest at
          // 0.9997 instead of 1.0.
          _controller.value = normalized;
        }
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

/// Whether [context] requests that animations are skipped.
bool miuixReduceMotion(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// A continuous visual-progress track driven by a route animation.
///
/// Flutter route controllers report a *raw* value and an [AnimationStatus].
/// Deriving the visual value from the status (for example `enterCurve(raw)`
/// while forward and `exitCurve(raw)` while reverse) makes an interrupted
/// animation jump: the raw value stays the same at the instant the status
/// flips, but the two curves usually map it to very different positions.
///
/// A [MiuixMotionTrack] instead remembers the last visual value. Whenever the
/// route changes direction it starts a new normalized segment from the exact
/// current raw and visual values. The curve is applied to that segment, never
/// re-applied to the whole raw range, so a push interrupted by a pop (or a pop
/// interrupted by a cancel) continues from the frame the user touched.
///
/// The track is deliberately small and stateful. It is owned by one route or
/// one transition widget and disposed with that owner; it does not try to
/// coordinate unrelated animations.
class MiuixMotionTrack {
  MiuixMotionTrack({
    this.enterCurve = MiuixMotion.interactive,
    // Exits keep an ease-in (zero initial slope) curve. Reusing the fast-out
    // enter curve here made the first reverse frame jump by a large fraction
    // of the remaining distance instead of continuing from the painted frame.
    this.exitCurve = MiuixMotion.exit,
  });

  final Curve enterCurve;
  final Curve exitCurve;

  double _value = 0.0;
  double _segmentRaw = 0.0;
  double _segmentValue = 0.0;
  double _target = 1.0;
  Curve _segmentCurve = MiuixMotion.emphasised;
  AnimationStatus _status = AnimationStatus.dismissed;
  bool _initialized = false;

  /// Current visual progress. Unlike a raw animation value this remains
  /// continuous across direction changes.
  double get value => _value;

  /// Current segment target: `1` while presenting, `0` while dismissing.
  double get target => _target;

  /// Reads [animation] and returns the continuous visual progress.
  ///
  /// [direct] marks a user-gesture frame where the route controller has been
  /// set directly from the finger. The visual value then follows that raw
  /// value and the next programmatic segment rebases from it.
  double update(
    Animation<double> animation, {
    bool reduceMotion = false,
    bool direct = false,
  }) {
    final raw = animation.value.clamp(0.0, 1.0).toDouble();
    final status = animation.status;

    if (reduceMotion) {
      _target =
          status == AnimationStatus.reverse ||
              status == AnimationStatus.dismissed
          ? 0.0
          : 1.0;
      _value = _target;
      _segmentRaw = raw;
      _segmentValue = _target;
      _segmentCurve = _target == 0.0 ? exitCurve : enterCurve;
      _status = status;
      _initialized = true;
      return _value;
    }

    if (direct) {
      _value = raw;
      _segmentRaw = raw;
      _segmentValue = raw;
      _target =
          status == AnimationStatus.reverse ||
              status == AnimationStatus.dismissed
          ? 0.0
          : 1.0;
      _segmentCurve = _target == 0.0 ? exitCurve : enterCurve;
      _status = status;
      _initialized = true;
      return _value;
    }

    if (!_initialized) {
      _status = status;
      _target =
          status == AnimationStatus.reverse ||
              status == AnimationStatus.dismissed
          ? 0.0
          : 1.0;
      _segmentRaw = _target == 1.0 ? 0.0 : 1.0;
      _segmentValue = _target == 1.0 ? 0.0 : 1.0;
      _segmentCurve = _target == 0.0 ? exitCurve : enterCurve;
      _value = _segmentValue;
      _initialized = true;
    } else if (status != _status) {
      // Rebase at the first frame of the new direction. `_value` is still the
      // value painted on the previous frame, so this is the exact handoff
      // point required for an interruptible animation.
      _segmentValue = _value;
      _segmentRaw = raw;
      _target =
          status == AnimationStatus.reverse ||
              status == AnimationStatus.dismissed
          ? 0.0
          : 1.0;
      _segmentCurve = _target == 0.0 ? exitCurve : enterCurve;
      _status = status;
    }

    if (status == AnimationStatus.completed) {
      if (_target != 1.0) {
        _target = 1.0;
        _segmentCurve = enterCurve;
        _segmentRaw = raw;
        _segmentValue = _value;
      }
      _value = 1.0;
      return _value;
    }
    if (status == AnimationStatus.dismissed) {
      if (_target != 0.0) {
        _target = 0.0;
        _segmentCurve = exitCurve;
        _segmentRaw = raw;
        _segmentValue = _value;
      }
      _value = 0.0;
      return _value;
    }

    final double x;
    if (_target == 1.0) {
      final span = 1.0 - _segmentRaw;
      x = span <= 0.0005 ? 1.0 : ((raw - _segmentRaw) / span).clamp(0.0, 1.0);
    } else {
      final span = _segmentRaw;
      x = span <= 0.0005 ? 1.0 : ((_segmentRaw - raw) / span).clamp(0.0, 1.0);
    }
    final eased = _segmentCurve.transform(x);
    _value = _segmentValue + (_target - _segmentValue) * eased;
    return _value.clamp(0.0, 1.0).toDouble();
  }

  /// Forgets the previous segment and restarts from [value].
  ///
  /// Useful when a transition widget is attached to an already-running route
  /// and the caller knows the correct visual state.
  void rebase(double value, {double? raw, AnimationStatus? status}) {
    _value = value.clamp(0.0, 1.0).toDouble();
    _segmentValue = _value;
    _segmentRaw = raw?.clamp(0.0, 1.0).toDouble() ?? _value;
    _target = _value >= 0.5 ? 1.0 : 0.0;
    _segmentCurve = _target == 0.0 ? exitCurve : enterCurve;
    if (status != null) _status = status;
    _initialized = true;
  }
}
