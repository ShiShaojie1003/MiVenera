import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/theme/miuix/miuix_motion.dart';

/// Phase of an Android predictive-back gesture attached to one route.
///
/// Both page transitions and side sheets read this from a route-owned
/// [MiuixPredictiveBackController], so the visual transform, barrier and
/// gesture settle all derive from a single source of truth.
enum MiuixBackPhase { idle, start, update, cancel, commit }

/// Implemented by routes that own a shared [MiuixPredictiveBackController].
///
/// Page transitions used by a plain `PageRoute` fall back to a lifecycle
/// owned by the transition widget; [AppPageRoute], settings pages and
/// [MiuixSideSheetRoute] implement this to let their barrier and page share
/// the exact same gesture phase.
abstract interface class MiuixPredictiveBackRoute {
  MiuixPredictiveBackController get miuixBackController;
}

/// Route-side predictive back support shared by [AppPageRoute] and the side
/// sheet route.
///
/// A route has exactly one controller/observer. It is attached when the route
/// is pushed and detached when the route is disposed, so rapid push/pop
/// sequences never leave a stale [WidgetsBindingObserver] behind.
mixin MiuixPredictiveBackRouteMixin<T> on PageRoute<T>
    implements MiuixPredictiveBackRoute {
  MiuixPredictiveBackController? _miuixBackController;
  double _lastGestureProgress = 0.0;
  double _gestureVelocity = 0.0;
  Duration? _lastGestureAt;

  @override
  MiuixPredictiveBackController get miuixBackController =>
      _miuixBackController ??= MiuixPredictiveBackController(route: this);

  @override
  void handleStartBackGesture({double progress = 0.0}) {
    _lastGestureProgress = progress;
    _gestureVelocity = 0.0;
    _lastGestureAt = null;
    super.handleStartBackGesture(progress: progress);
  }

  @override
  void handleUpdateBackGestureProgress({required double progress}) {
    // Predictive-back callbacks can arrive several times inside one raster
    // frame. currentSystemFrameTimeStamp is identical for those callbacks,
    // which made the old velocity estimator report zero and removed release
    // inertia. Wall-clock sampling is used only for the release velocity.
    final now = Duration(microseconds: DateTime.now().microsecondsSinceEpoch);
    final lastAt = _lastGestureAt;
    if (lastAt != null) {
      final dt = (now - lastAt).inMicroseconds / 1000000.0;
      if (dt > 0.0001 && dt < 0.25) {
        final instant = (progress - _lastGestureProgress) / dt;
        _gestureVelocity = instant.clamp(-3.0, 3.0).toDouble();
      }
    }
    _lastGestureProgress = progress;
    _lastGestureAt = now;
    super.handleUpdateBackGestureProgress(progress: progress);
  }

  @override
  void handleCancelBackGesture() {
    final c = controller;
    if (!isCurrent || c == null) {
      super.handleCancelBackGesture();
      return;
    }
    c.stop();
    final future = c.animateWith(
      SpringSimulation(
        MiuixMotion.settleSpring,
        c.value,
        1.0,
        _gestureVelocity,
        tolerance: MiuixMotion.springTolerance,
      ),
    );
    future.whenCompleteOrCancel(() {
      navigator?.didStopUserGesture();
    });
  }

  @override
  void handleCommitBackGesture() {
    final c = controller;
    if (!isCurrent || c == null) {
      super.handleCommitBackGesture();
      return;
    }
    final start = c.value;
    final velocity = _gestureVelocity;
    navigator?.pop();
    if (c.isAnimating) c.stop();
    final future = c.animateBackWith(
      SpringSimulation(
        MiuixMotion.settleSpring,
        start,
        0.0,
        velocity,
        tolerance: MiuixMotion.springTolerance,
      ),
    );
    future.whenCompleteOrCancel(() {
      navigator?.didStopUserGesture();
    });
  }

  @override
  TickerFuture didPush() {
    miuixBackController.attach();
    return super.didPush();
  }

  @override
  void dispose() {
    final controller = _miuixBackController;
    if (controller != null) {
      controller.dispose();
      _miuixBackController = null;
    }
    super.dispose();
  }
}

/// Shared Android predictive-back observer and progress calculator.
///
/// A single route-owned [MiuixMotionTrack] keeps the visual progress continuous
/// across interrupted programmatic pushes and pops. During a predictive gesture
/// the raw route controller value is used directly so the page tracks the
/// finger linearly, and cancel/commit settle animations continue from that
/// value. Every route has only one observer at a time.
class MiuixPredictiveBackController extends ChangeNotifier
    with WidgetsBindingObserver {
  MiuixPredictiveBackController({required this.route});

  final PageRoute<dynamic> route;
  final MiuixMotionTrack _track = MiuixMotionTrack();

  bool _observing = false;
  bool _active = false;
  MiuixBackPhase _phase = MiuixBackPhase.idle;

  bool get isAttached => _observing;
  bool get isTracking => _active;
  MiuixBackPhase get phase => _phase;

  bool get _enabled =>
      App.isAndroid &&
      appdata.settings['enablePredictiveBack'] != false &&
      route.isCurrent &&
      route.popGestureEnabled;

  /// Registers this controller with the binding. Safe to call repeatedly.
  void attach() {
    if (_observing) return;
    WidgetsBinding.instance.addObserver(this);
    _observing = true;
  }

  /// Unregisters the observer and clears any in-flight gesture state.
  void detach() {
    if (_observing) {
      WidgetsBinding.instance.removeObserver(this);
      _observing = false;
    }
    _active = false;
    _phase = MiuixBackPhase.idle;
  }

  @override
  bool handleStartBackGesture(PredictiveBackEvent backEvent) {
    if (backEvent.isButtonEvent || !_enabled) return false;
    final progress = (1 - backEvent.progress).clamp(0.0, 1.0).toDouble();
    _active = true;
    _phase = MiuixBackPhase.start;
    route.handleStartBackGesture(progress: progress);
    notifyListeners();
    return true;
  }

  @override
  void handleUpdateBackGestureProgress(PredictiveBackEvent backEvent) {
    if (!_active) return;
    final progress = (1 - backEvent.progress).clamp(0.0, 1.0).toDouble();
    _phase = MiuixBackPhase.update;
    route.handleUpdateBackGestureProgress(progress: progress);
    notifyListeners();
  }

  @override
  void handleCancelBackGesture() {
    if (!_active) return;
    _active = false;
    _phase = MiuixBackPhase.cancel;
    route.handleCancelBackGesture();
    notifyListeners();
  }

  @override
  void handleCommitBackGesture() {
    if (!_active) return;
    _active = false;
    _phase = MiuixBackPhase.commit;
    route.handleCommitBackGesture();
    notifyListeners();
  }

  /// Visual progress 0..1 where 0 is fully dismissed/off-screen and 1 is fully
  /// presented.
  ///
  /// One route-owned [MiuixMotionTrack] keeps the value continuous across
  /// interrupted pushes and pops. While a user gesture is in progress the raw
  /// route controller value is followed directly, so finger manipulation (both
  /// Android predictive back and iOS edge swipes) stays linear and any
  /// cancel/commit spring continues from the dragged value.
  double visualProgress(
    Animation<double> animation, {
    bool reduceMotion = false,
  }) {
    // On the first frame of a push, HeroController briefly puts the entering
    // route offstage and ModalRoute swaps its animation proxy to
    // kAlwaysCompleteAnimation (value 1, completed) so heroes can measure the
    // final layout. That is not a real transition frame; feeding it to the
    // track would pin the new route at 1.0 when the real animation resumes.
    if (route.offstage) return 1.0;
    return _track.update(
      animation,
      reduceMotion: reduceMotion,
      direct: route.popGestureInProgress,
    );
  }

  @override
  void dispose() {
    detach();
    super.dispose();
  }
}

/// Miuix navigation animation ("side push").
///
/// Only the entering/leaving page moves across the screen; the page beneath
/// stays still except for a tiny 6% parallax and a light dim layer. A
/// continuous motion track drives the page so an interrupted push or pop
/// keeps its visual position instead of jumping when the direction flips, and
/// an active predictive-back gesture uses the raw route controller value so
/// the page tracks the finger linearly. Only fractional translation and a flat
/// color overlay are animated: the moving page is a cached repaint boundary
/// with no per-frame clip or shadow save-layer.
class MiuixPageTransitionsBuilder extends PageTransitionsBuilder {
  const MiuixPageTransitionsBuilder();

  /// Maximum shift of the covered page as a fraction of the screen width.
  static const double _coveredShift = 0.06;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return _MiuixPageTransition(
      route: route,
      animation: animation,
      secondaryAnimation: secondaryAnimation,
      child: RepaintBoundary(child: child),
    );
  }
}

/// One stateful transition that reads its route's shared predictive-back
/// controller. Routes without route-owned support (for example a plain
/// `MaterialPageRoute` using this builder through the theme) get a fallback
/// controller owned by this widget's lifecycle.
class _MiuixPageTransition extends StatefulWidget {
  const _MiuixPageTransition({
    required this.route,
    required this.animation,
    required this.secondaryAnimation,
    required this.child,
  });

  final PageRoute<dynamic> route;
  final Animation<double> animation;
  final Animation<double> secondaryAnimation;
  final Widget child;

  @override
  State<_MiuixPageTransition> createState() => _MiuixPageTransitionState();
}

class _MiuixPageTransitionState extends State<_MiuixPageTransition> {
  late final MiuixPredictiveBackController _back;
  late final bool _ownsBack;
  final MiuixMotionTrack _secondaryTrack = MiuixMotionTrack();

  @override
  void initState() {
    super.initState();
    final route = widget.route;
    final host = route is MiuixPredictiveBackRoute
        ? route as MiuixPredictiveBackRoute
        : null;
    if (host != null) {
      _back = host.miuixBackController;
      _ownsBack = false;
    } else {
      _back = MiuixPredictiveBackController(route: route);
      _ownsBack = true;
    }
    _back.attach();
  }

  @override
  void dispose() {
    if (_ownsBack) {
      _back.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final direction = Directionality.of(context) == TextDirection.rtl
        ? -1.0
        : 1.0;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return AnimatedBuilder(
      key: const ValueKey('miuix-page-transition'),
      animation: Listenable.merge([
        widget.animation,
        widget.secondaryAnimation,
        _back,
      ]),
      child: widget.child,
      builder: (context, child) {
        final reduce = miuixReduceMotion(context);
        final progress = _back.visualProgress(
          widget.animation,
          reduceMotion: reduce,
        );
        final covered = reduce || widget.route.offstage
            ? 0.0
            : _secondaryTrack
                  .update(
                    widget.secondaryAnimation,
                    direct: widget.route.popGestureInProgress,
                  )
                  .clamp(0.0, 1.0)
                  .toDouble();
        final travel =
            (1 - progress) * direction -
            MiuixPageTransitionsBuilder._coveredShift * covered * direction;

        final page = FractionalTranslation(
          translation: Offset(travel, 0),
          child: child,
        );

        if (covered <= 0.001) return page;

        return Stack(
          fit: StackFit.passthrough,
          children: [
            page,
            Positioned.fill(
              child: IgnorePointer(
                child: ColoredBox(
                  color: Colors.black.withValues(
                    alpha: (dark ? 0.18 : 0.08) * covered,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
