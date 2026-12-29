import 'package:flutter/material.dart';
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

  @override
  MiuixPredictiveBackController get miuixBackController =>
      _miuixBackController ??= MiuixPredictiveBackController(route: this);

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
/// Ordinary forward pushes use the enter curve, ordinary reverse pops use the
/// exit curve, and during a predictive gesture the raw route controller value
/// is used directly. Cancel/commit settle animations continue from the exact
/// dragged progress instead of restarting the full transition, and every
/// route has only one observer at a time.
class MiuixPredictiveBackController extends ChangeNotifier
    with WidgetsBindingObserver {
  MiuixPredictiveBackController({required this.route});

  final PageRoute<dynamic> route;

  bool _observing = false;
  bool _active = false;
  MiuixBackPhase _phase = MiuixBackPhase.idle;
  double _settleStart = 0.0;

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

  double get _raw =>
      route.animation?.value.clamp(0.0, 1.0).toDouble() ?? _settleStart;

  @override
  bool handleStartBackGesture(PredictiveBackEvent backEvent) {
    if (backEvent.isButtonEvent || !_enabled) return false;
    final progress = (1 - backEvent.progress).clamp(0.0, 1.0).toDouble();
    _active = true;
    _settleStart = progress;
    _phase = MiuixBackPhase.start;
    route.handleStartBackGesture(progress: progress);
    notifyListeners();
    return true;
  }

  @override
  void handleUpdateBackGestureProgress(PredictiveBackEvent backEvent) {
    if (!_active) return;
    final progress = (1 - backEvent.progress).clamp(0.0, 1.0).toDouble();
    _settleStart = progress;
    _phase = MiuixBackPhase.update;
    route.handleUpdateBackGestureProgress(progress: progress);
    notifyListeners();
  }

  @override
  void handleCancelBackGesture() {
    if (!_active) return;
    _active = false;
    _settleStart = _raw;
    _phase = MiuixBackPhase.cancel;
    route.handleCancelBackGesture();
    notifyListeners();
  }

  @override
  void handleCommitBackGesture() {
    if (!_active) return;
    _active = false;
    _settleStart = _raw;
    _phase = MiuixBackPhase.commit;
    route.handleCommitBackGesture();
    notifyListeners();
  }

  /// Visual progress 0..1 where 0 is fully dismissed/off-screen and 1 is fully
  /// presented. Interactive gestures use the raw route controller value;
  /// programmatic transitions use separate enter/exit curves.
  double visualProgress(
    Animation<double> animation, {
    bool reduceMotion = false,
  }) {
    final raw = animation.value.clamp(0.0, 1.0).toDouble();
    if (reduceMotion) {
      return animation.status == AnimationStatus.reverse ? 0.0 : 1.0;
    }
    final gestureInProgress = route.popGestureInProgress;
    final phase = gestureInProgress ? _phase : MiuixBackPhase.idle;
    switch (phase) {
      case MiuixBackPhase.idle:
        // Android predictive back sets a phase through this controller, while
        // iOS edge swipes only mark the route's user gesture in progress. Both
        // are direct manipulations: keep them linear to the finger.
        if (gestureInProgress) return raw;
        if (animation.status == AnimationStatus.reverse) {
          return MiuixMotion.exit.transform(raw).clamp(0.0, 1.0).toDouble();
        }
        return MiuixMotion.emphasised.transform(raw).clamp(0.0, 1.0).toDouble();
      case MiuixBackPhase.start:
      case MiuixBackPhase.update:
        return raw;
      case MiuixBackPhase.cancel:
        final span = 1.0 - _settleStart;
        if (span <= 0.0005) return 1.0;
        final x = ((raw - _settleStart) / span).clamp(0.0, 1.0).toDouble();
        final eased = MiuixMotion.emphasised.transform(x);
        return (_settleStart + span * eased).clamp(0.0, 1.0).toDouble();
      case MiuixBackPhase.commit:
        // The route reverses from 1.0 to 0.0 after committing; scale the exit
        // curve by the progress reached by the finger so the page continues
        // from its dragged offset without jumping back to the centre.
        return (_settleStart * MiuixMotion.exit.transform(raw))
            .clamp(0.0, 1.0)
            .toDouble();
    }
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
/// stays still except for a tiny 6% parallax and a light dim layer. Forward
/// and reverse routes use separate curves, and an active predictive-back
/// gesture uses the raw route controller value so the page tracks the finger
/// linearly. Only fractional translation and a flat color overlay are
/// animated: the moving page is a cached repaint boundary with no per-frame
/// clip or shadow save-layer.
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
        final covered = reduce
            ? 0.0
            : widget.secondaryAnimation.value.clamp(0.0, 1.0).toDouble();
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
