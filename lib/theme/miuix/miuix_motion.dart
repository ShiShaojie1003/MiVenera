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

  /// Cover-to-details flight: a smooth decelerating shared-element motion.
  /// The route transition moves the whole page at the same time, so an
  /// overshooting Hero rect reads as judder at the landing instead of bounce.
  static const Curve coverFlight = Cubic(0.22, 1.0, 0.36, 1.0);

  /// Fast non-linear expansion used by the app-launch style reader
  /// transition. Most of the travel happens early with a long decelerating
  /// landing, avoiding the viscous tail of a slow spring simulation.
  static const Curve readerExpand = Cubic(0.16, 0.86, 0.24, 1.0);

  /// Elastic second beat for the reader launch. The value rises quickly to
  /// about 1.40 around 56% of the timeline, rebounds slightly below 1.0, then
  /// settles back to exactly 1.0. Applied to the content preview and portal
  /// scale for a slower, deeper Q弹 pop with a visible inertial settle.
  static const Curve readerBounce = _ReaderBounceCurve();

  /// Non-linear spring-like entrance for the reader's top and bottom chrome.
  /// It rises quickly, overshoots by a few percent, then settles to exactly
  /// 1.0 with a continuous velocity (no second-stage kink).
  static const Curve readerChrome = _ReaderChromeCurve();

  static const Duration readerChromeOpen = Duration(milliseconds: 300);
  static const Duration readerChromeClose = Duration(milliseconds: 240);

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

  /// Full-screen expand/collapse used by the global SearchPage route.
  static const Duration searchPageOpen = Duration(milliseconds: 320);
  static const Duration searchPageClose = Duration(milliseconds: 320);

  /// iOS-like app-open zoom for the immersive reader: a short press-in phase
  /// followed by a non-linear expansion and a deeper bouncy settle. Close uses
  /// the same geometry timeline at a slightly faster pace.
  static const Duration readerOpen = Duration(milliseconds: 560);
  static const Duration readerClose = Duration(milliseconds: 460);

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

/// Smooth overshoot curve used when the reader's top/bottom bars fly in.
///
/// The polynomial `1 - (1-t)^3 + a*t*(1-t)^2` starts at 0, ends at 1 and has
/// zero slope at the end, while the small positive lobe peaks around 4–5 %
/// above 1. Applied to a full-height translation this becomes the 4–6 px
/// elastic settle of the reader chrome.
class _ReaderChromeCurve extends Curve {
  const _ReaderChromeCurve();

  static const double _overshoot = 1.2;

  @override
  double transformInternal(double t) {
    if (t <= 0) return 0;
    if (t >= 1) return 1;
    final u = 1 - t;
    return 1 - u * u * u + _overshoot * t * u * u;
  }
}

/// Three-stage damped elastic curve used by the reader launch/close
/// transition.
///
/// The first stage lifts quickly to [peak] with zero slope at the crest, the
/// second rebounds just below 1.0 so the settle reads as an inertial bounce
/// instead of a sticky tail, and the final stage eases back to exactly 1.0.
/// Both internal joints have zero slope, so the extra rebound never adds a
/// velocity kink.
class _ReaderBounceCurve extends Curve {
  const _ReaderBounceCurve();

  static const double _peakAt = 0.56;
  static const double _peak = 1.40;
  static const double _reboundAt = 0.82;
  static const double _rebound = 0.985;

  @override
  double transformInternal(double t) {
    if (t <= 0) return 0;
    if (t >= 1) return 1;
    if (t < _peakAt) {
      final rise = Curves.easeOutCubic.transform(t / _peakAt);
      return _peak * rise;
    }
    if (t < _reboundAt) {
      final fall = Curves.easeInOutCubic.transform(
        (t - _peakAt) / (_reboundAt - _peakAt),
      );
      return _peak + (_rebound - _peak) * fall;
    }
    final settle = Curves.easeInOutCubic.transform(
      (t - _reboundAt) / (1 - _reboundAt),
    );
    return _rebound + (1 - _rebound) * settle;
  }
}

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
