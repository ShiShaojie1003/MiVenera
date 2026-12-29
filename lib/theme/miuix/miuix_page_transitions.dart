import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';

/// Miuix navigation animation ("side push").
///
/// The new page enters from the trailing edge while the page underneath slides
/// a quarter of a page towards the leading edge and dims. Pushing back plays
/// the same motion in reverse. Only a fractional translation and a flat dim
/// layer are animated: the moving page is a cached repaint boundary with no
/// per-frame clip or shadow save-layer, which keeps the side push smooth even
/// when the page contains live glass/backdrop layers.
class MiuixPageTransitionsBuilder extends PageTransitionsBuilder {
  const MiuixPageTransitionsBuilder();

  /// Nonlinear ease-out: quick departure, smooth settle. The pure-linear
  /// variant is kept only for a system predictive-back drag so the page stays
  /// glued to the finger.
  static const Curve _motionCurve = Cubic(0.22, 1.0, 0.36, 1.0);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final direction = Directionality.of(context) == TextDirection.rtl
        ? -1.0
        : 1.0;
    final dark = Theme.of(context).brightness == Brightness.dark;

    final transition = AnimatedBuilder(
      animation: Listenable.merge([animation, secondaryAnimation]),
      child: RepaintBoundary(child: child),
      builder: (context, child) {
        // During a system predictive-back drag the page tracks the finger
        // linearly; normal pushes/pops use the eased side-push curve.
        final gesture = route.popGestureInProgress;
        final t =
            (gesture
                    ? animation.value
                    : _motionCurve.transform(animation.value))
                .clamp(0.0, 1.0)
                .toDouble();
        final covered =
            (gesture
                    ? secondaryAnimation.value
                    : _motionCurve.transform(secondaryAnimation.value))
                .clamp(0.0, 1.0)
                .toDouble();
        final travel = (1 - t) * direction - 0.25 * covered * direction;

        Widget page = FractionalTranslation(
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
                    alpha: (dark ? 0.32 : 0.14) * covered,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
    return _MiuixPredictiveBackDetector(route: route, child: transition);
  }
}

/// Claims Android's predictive back gesture for a Miuix route so the current
/// page follows the drag using the same side-push transition instead of
/// falling back to Flutter's Material fade. Outside an active back gesture
/// (and when the setting is off) it is a transparent wrapper.
class _MiuixPredictiveBackDetector extends StatefulWidget {
  const _MiuixPredictiveBackDetector({
    required this.route,
    required this.child,
  });

  final PageRoute<dynamic> route;
  final Widget child;

  @override
  State<_MiuixPredictiveBackDetector> createState() =>
      _MiuixPredictiveBackDetectorState();
}

class _MiuixPredictiveBackDetectorState
    extends State<_MiuixPredictiveBackDetector>
    with WidgetsBindingObserver {
  bool _active = false;

  bool get _enabled =>
      App.isAndroid &&
      appdata.settings['enablePredictiveBack'] != false &&
      widget.route.isCurrent &&
      widget.route.popGestureEnabled;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  bool handleStartBackGesture(PredictiveBackEvent backEvent) {
    if (backEvent.isButtonEvent || !_enabled) return false;
    _active = true;
    widget.route.handleStartBackGesture(progress: 1 - backEvent.progress);
    return true;
  }

  @override
  void handleUpdateBackGestureProgress(PredictiveBackEvent backEvent) {
    if (!_active) return;
    widget.route.handleUpdateBackGestureProgress(
      progress: 1 - backEvent.progress,
    );
  }

  @override
  void handleCancelBackGesture() {
    if (!_active) return;
    _active = false;
    widget.route.handleCancelBackGesture();
  }

  @override
  void handleCommitBackGesture() {
    if (!_active) return;
    _active = false;
    widget.route.handleCommitBackGesture();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
