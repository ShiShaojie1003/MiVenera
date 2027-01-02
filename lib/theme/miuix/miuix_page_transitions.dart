import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/theme/miuix/miuix_motion.dart';

/// Route-scoped motion values consumed by the search page and its header.
///
/// The transition owns one [MiuixMotionTrack], so opening, predictive back,
/// cancel and programmatic close all expose the exact same visual progress to
/// the page. Updates are only published while the closing morph is active;
/// opening still uses the route's own clip reveal and does not rebuild the
/// page subtree on every tick.
class MiuixSearchTransitionScope extends InheritedWidget {
  const MiuixSearchTransitionScope({
    super.key,
    required this.progress,
    required this.closeMorph,
    required this.closeTargetRect,
    required this.reduceMotion,
    required super.child,
  });

  /// Visual route progress: `1` fully presented, `0` fully dismissed.
  final double progress;

  /// Whether the page renders the capsule-to-button reverse itself.
  final bool closeMorph;

  /// Toolbar search button bounds in root-screen coordinates.
  final Rect? closeTargetRect;

  /// Whether system reduced-motion is active.
  final bool reduceMotion;

  static MiuixSearchTransitionScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MiuixSearchTransitionScope>();

  @override
  bool updateShouldNotify(MiuixSearchTransitionScope oldWidget) {
    if (closeMorph != oldWidget.closeMorph ||
        closeTargetRect != oldWidget.closeTargetRect ||
        reduceMotion != oldWidget.reduceMotion) {
      return true;
    }
    // Opening frames are consumed by the route transition's clip transform;
    // only the reverse morph drives dependent page widgets per frame.
    return closeMorph && (progress - oldWidget.progress).abs() > 0.0005;
  }
}

/// Full-screen expand/collapse transition for the global search route.
///
/// Unlike the side-push transition used by ordinary pages, SearchPage grows
/// directly out of the source search field: [originRect] is the pull preview
/// field on a committed pull (or the toolbar search button on a tap). Once
/// the route has fully presented, popping switches to the reverse morph:
/// [closeTargetRect] is the toolbar search button the capsule shrinks into
/// while the back arrow and page content fade out. Predictive-back gestures
/// drive the same progress through the shared [MiuixMotionTrack].
class MiuixSearchPageTransitionsBuilder extends PageTransitionsBuilder {
  const MiuixSearchPageTransitionsBuilder({
    this.originRect,
    this.closeTargetRect,
    this.onClosed,
  });

  /// Field/button rect the opening page expands from, in root-screen
  /// coordinates.
  final Rect? originRect;

  /// Toolbar search button rect the closing capsule shrinks into.
  final Rect? closeTargetRect;

  /// Called after the route's reverse animation finishes (dismissed).
  final VoidCallback? onClosed;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return _MiuixSearchPageTransition(
      route: route,
      animation: animation,
      originRect: originRect,
      closeTargetRect: closeTargetRect,
      onClosed: onClosed,
      child: RepaintBoundary(child: child),
    );
  }
}

class _MiuixSearchPageTransition extends StatefulWidget {
  const _MiuixSearchPageTransition({
    required this.route,
    required this.animation,
    required this.originRect,
    required this.closeTargetRect,
    required this.onClosed,
    required this.child,
  });

  final PageRoute<dynamic> route;
  final Animation<double> animation;
  final Rect? originRect;
  final Rect? closeTargetRect;
  final VoidCallback? onClosed;
  final Widget child;

  @override
  State<_MiuixSearchPageTransition> createState() =>
      _MiuixSearchPageTransitionState();
}

class _MiuixSearchPageTransitionState
    extends State<_MiuixSearchPageTransition> {
  final MiuixMotionTrack _track = MiuixMotionTrack(
    enterCurve: MiuixMotion.emphasised,
    // Mirror the enter curve so every pop frame is the exact geometric
    // reverse of the corresponding push frame instead of a different
    // decelerating shape.
    exitCurve: FlippedCurve(MiuixMotion.emphasised),
  );

  bool _initialized = false;
  bool _opening = true;
  bool _sawPresented = false;
  bool _everCompleted = false;
  bool _closedReported = false;

  @override
  void initState() {
    super.initState();
    widget.animation.addStatusListener(_handleStatus);
  }

  @override
  void didUpdateWidget(covariant _MiuixSearchPageTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != widget.animation) {
      oldWidget.animation.removeStatusListener(_handleStatus);
      widget.animation.addStatusListener(_handleStatus);
    }
  }

  @override
  void dispose() {
    widget.animation.removeStatusListener(_handleStatus);
    super.dispose();
  }

  void _handleStatus(AnimationStatus status) {
    if (status == AnimationStatus.forward ||
        status == AnimationStatus.completed) {
      _sawPresented = true;
    }
    if (status == AnimationStatus.completed) {
      _everCompleted = true;
    }
    if (status == AnimationStatus.dismissed &&
        _sawPresented &&
        !_closedReported) {
      _closedReported = true;
      final onClosed = widget.onClosed;
      if (onClosed != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => onClosed());
      }
    }
  }

  double _segmentStartP = 0.0;
  Rect _segmentStartAnchor = Rect.zero;
  Rect _segmentStartClip = Rect.zero;
  double _lastP = 0.0;
  Rect _lastAnchor = Rect.zero;
  Rect _lastClip = Rect.zero;

  @override
  Widget build(BuildContext context) {
    // Hero measurement briefly pins the entering route offstage with an
    // always-complete animation proxy. Do not advance the motion track from
    // that synthetic value; start cleanly on the first real onstage frame.
    if (widget.route.offstage) {
      return MiuixSearchTransitionScope(
        progress: 1.0,
        closeMorph: false,
        closeTargetRect: widget.closeTargetRect,
        reduceMotion: MiuixMotion.reduceMotionOf(context),
        child: widget.child,
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        if (!size.isFinite || size.isEmpty) {
          return MiuixSearchTransitionScope(
            progress: 1.0,
            closeMorph: false,
            closeTargetRect: widget.closeTargetRect,
            reduceMotion: MiuixMotion.reduceMotionOf(context),
            child: widget.child,
          );
        }
        final full = Offset.zero & size;
        final reduce = MiuixMotion.reduceMotionOf(context);
        final visual = _track.update(
          widget.animation,
          reduceMotion: reduce,
          direct: widget.route.popGestureInProgress,
        );
        final p = visual.clamp(0.0, 1.0).toDouble();
        // Predictive-back updates set the controller value while its status
        // can remain `forward`; status alone therefore misses the gesture.
        // Once the route has presented, any value below 1 is an interactive
        // or programmatic close (including a cancelled close springing back).
        final closeMorph = _everCompleted && widget.animation.value < 0.9995;
        final scopedChild = MiuixSearchTransitionScope(
          progress: p,
          closeMorph: closeMorph,
          closeTargetRect: widget.closeTargetRect,
          reduceMotion: reduce,
          child: widget.child,
        );
        if (closeMorph) {
          // SearchPage animates the reverse morph itself so the capsule can
          // interpolate its actual bounds instead of scaling the whole page.
          return scopedChild;
        }
        final status = widget.animation.status;
        final opening =
            status != AnimationStatus.reverse &&
            status != AnimationStatus.dismissed;
        final destField = _searchFieldRect(context, full);
        final fallbackSource = Rect.fromLTWH(
          full.right - 16.0 - 42.0,
          full.top + MediaQuery.paddingOf(context).top + 7.0,
          42.0,
          42.0,
        );
        final openSource = _validSource(
          widget.originRect,
          fallbackSource,
          full,
        );
        final closeSource = _validSource(
          widget.closeTargetRect,
          fallbackSource,
          full,
        );

        if (!_initialized) {
          _initialized = true;
          _opening = opening;
          _segmentStartP = opening ? 0.0 : 1.0;
          _segmentStartAnchor = opening ? openSource : destField;
          _segmentStartClip = opening ? openSource : full;
          _lastP = p;
          _lastAnchor = _segmentStartAnchor;
          _lastClip = _segmentStartClip;
        } else if (opening != _opening) {
          // A push interrupted by a pop (or vice versa) starts its new leg
          // from the exact rect painted on the previous frame.
          _opening = opening;
          _segmentStartP = _lastP;
          _segmentStartAnchor = _lastAnchor;
          _segmentStartClip = _lastClip;
        }

        final Rect anchorEnd;
        final Rect clipEnd;
        final double u;
        if (_opening) {
          final span = 1.0 - _segmentStartP;
          final rawU = span <= 0.0005
              ? 1.0
              : (_lastP == p && _segmentStartP == p
                    ? 0.0
                    : (p - _segmentStartP) / span);
          u = rawU.clamp(0.0, 1.0).toDouble();
          anchorEnd = destField;
          clipEnd = full;
        } else {
          final span = _segmentStartP;
          final rawU = span <= 0.0005 ? 1.0 : (_segmentStartP - p) / span;
          u = rawU.clamp(0.0, 1.0).toDouble();
          anchorEnd = closeSource;
          clipEnd = closeSource;
        }
        final anchor = Rect.lerp(_segmentStartAnchor, anchorEnd, u)!;
        final clip = Rect.lerp(_segmentStartClip, clipEnd, u)!;
        _lastP = p;
        _lastAnchor = anchor;
        _lastClip = clip;

        if (reduce || _isFull(anchor, destField, clip, full)) {
          return scopedChild;
        }

        final sx = (anchor.width / destField.width).clamp(0.001, 4.0);
        final sy = (anchor.height / destField.height).clamp(0.001, 4.0);
        final tx = anchor.left - destField.left * sx;
        final ty = anchor.top - destField.top * sy;
        final clipProgress = (clip.height / full.height).clamp(0.0, 1.0);
        final radius = 21.0 * (1.0 - clipProgress);
        return ClipRRect(
          key: const ValueKey('miuix-search-page-reveal'),
          clipper: _SearchRevealClipper(rect: clip, radius: radius),
          child: Transform(
            key: const ValueKey('miuix-search-page-reveal-transform'),
            transform: Matrix4.identity()
              ..translateByDouble(tx, ty, 0.0, 1.0)
              ..scaleByDouble(sx, sy, 1.0, 1.0),
            alignment: Alignment.topLeft,
            child: scopedChild,
          ),
        );
      },
    );
  }

  static Rect _searchFieldRect(BuildContext context, Rect full) {
    final topInset = MediaQuery.paddingOf(context).top;
    const side = 8.0;
    const backButton = 48.0;
    const headerHeight = 52.0;
    const fieldHeight = 42.0;
    final width = (full.width - side - backButton - side).clamp(
      0.0,
      full.width,
    );
    return Rect.fromLTWH(
      full.left + side + backButton,
      full.top + topInset + (headerHeight - fieldHeight) / 2,
      width,
      fieldHeight,
    );
  }

  static Rect _validSource(Rect? rect, Rect fallback, Rect full) {
    if (rect == null ||
        !rect.isFinite ||
        rect.width <= 0.0 ||
        rect.height <= 0.0) {
      return fallback;
    }
    if (rect.intersect(full).isEmpty) return fallback;
    return rect;
  }

  static bool _isFull(Rect anchor, Rect destField, Rect clip, Rect full) {
    return (anchor.left - destField.left).abs() < 0.01 &&
        (anchor.top - destField.top).abs() < 0.01 &&
        (anchor.width - destField.width).abs() < 0.01 &&
        (anchor.height - destField.height).abs() < 0.01 &&
        (clip.width - full.width).abs() < 0.01 &&
        (clip.height - full.height).abs() < 0.01;
  }
}

class _SearchRevealClipper extends CustomClipper<RRect> {
  const _SearchRevealClipper({required this.rect, required this.radius});

  final Rect rect;
  final double radius;

  @override
  RRect getClip(Size size) {
    final safeRadius = radius.clamp(0.0, rect.shortestSide / 2).toDouble();
    return RRect.fromRectAndRadius(rect, Radius.circular(safeRadius));
  }

  @override
  bool shouldReclip(covariant _SearchRevealClipper oldClipper) =>
      oldClipper.rect != rect || oldClipper.radius != radius;
}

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
