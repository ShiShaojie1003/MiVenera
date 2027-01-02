import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:venera/theme/miuix/miuix_motion.dart';
import 'package:venera/theme/miuix/miuix_native_shared_view.dart';
import 'package:venera/theme/miuix/miuix_page_transitions.dart';

/// Shared route transition for opening the immersive reader from details.
///
/// The route animation (and the route-owned predictive-back controller) is the
/// only progress source. At progress 0 the overlay matches the captured
/// trigger rect (pressed slightly smaller); it then expands to the full screen
/// while the reader content fades in above the expanding surface. When the
/// source is the cover image, the same (precached) image expands first and
/// cross-fades to the reader; when the source is a button/chapter item, a
/// solid reader surface expands from that button instead of clipping the whole
/// complex reader UI down to a tiny rectangle.
///
/// Returning reverses the same progress from whatever frame is currently
/// painted, including Android predictive back gestures and interrupted
/// pushes/cancels.
class MiuixReaderCoverPageTransitionsBuilder extends PageTransitionsBuilder {
  const MiuixReaderCoverPageTransitionsBuilder({
    required this.sourceRect,
    this.sourceRadius = 14,
    this.coverImage,
    this.sourceColor,
  });

  final Rect sourceRect;
  final double sourceRadius;
  final ImageProvider<Object>? coverImage;

  /// Background colour of the tapped app tile/button. When present, the
  /// expanding portal starts with that colour and blends into the reader
  /// surface like an iOS home-screen app icon growing into its app window.
  final Color? sourceColor;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return _MiuixReaderCoverTransition(
      route: route,
      animation: animation,
      sourceRect: sourceRect,
      sourceRadius: sourceRadius,
      coverImage: coverImage,
      sourceColor: sourceColor,
      child: RepaintBoundary(child: child),
    );
  }
}

class _MiuixReaderCoverTransition extends StatefulWidget {
  const _MiuixReaderCoverTransition({
    required this.route,
    required this.animation,
    required this.sourceRect,
    required this.sourceRadius,
    required this.coverImage,
    required this.sourceColor,
    required this.child,
  });

  final PageRoute<dynamic> route;
  final Animation<double> animation;
  final Rect sourceRect;
  final double sourceRadius;
  final ImageProvider<Object>? coverImage;
  final Color? sourceColor;
  final Widget child;

  @override
  State<_MiuixReaderCoverTransition> createState() =>
      _MiuixReaderCoverTransitionState();
}

class _MiuixReaderCoverTransitionState
    extends State<_MiuixReaderCoverTransition> {
  /// Fraction of the route timeline devoted to the press-in phase. It is kept
  /// very short so the 400 ms launch still expands almost immediately.
  static const double _pressEnd = 0.08;

  /// How far the source surface dips while pressed (0.90 = 10% smaller for
  /// the cover image; app tiles use a lighter 94% press so the button/chapter
  /// still reads as itself while the portal grows out of it).
  static const double _coverPressScale = 0.90;
  static const double _appTilePressScale = 0.94;

  /// Reader content starts zoomed inside the expanding portal so it settles
  /// into fullscreen with an elastic pop instead of merely being clipped.
  static const double _coverContentMinScale = 0.85;
  static const double _appTileContentMinScale = 0.83;

  late final MiuixPredictiveBackController _back;
  late final bool _ownsBack;

  MiuixNativeSharedViewController? _native;
  bool _nativeChecked = false;
  bool _nativeCompleted = false;
  double _routeProgress = 0;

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
    widget.animation.addStatusListener(_onAnimationStatus);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ensureNativeController();
  }

  void _ensureNativeController() {
    if (_nativeChecked) return;
    _nativeChecked = true;
    final cover = widget.coverImage;
    if (cover == null) return;
    if (MiuixMotion.reduceMotionOf(context)) return;
    if (!MiuixNativeSharedViewController.platformAllowsNativeOverlay) return;
    final bytes = miuixCachedImageBytes(cover);
    if (bytes == null) return;
    final controller = MiuixNativeSharedViewController(
      id: MiuixNativeSharedViewId.next('reader-expand'),
      startRect: widget.sourceRect,
      endRect: Offset.zero & MediaQuery.sizeOf(context),
      startRadius: widget.sourceRadius,
      endRadius: 0,
      backgroundColor: Theme.of(context).colorScheme.surface,
      imageBytes: bytes,
      fadeOutStart: 0,
      fadeOutEnd: 0.76,
    );
    controller.addListener(_onNativeChanged);
    _native = controller;
    // The expansion starts after the press phase; native interpolation follows
    // the expansion value, not the full route progress.
    controller.attach(0);
  }

  void _onNativeChanged() {
    if (mounted) setState(() {});
  }

  void _onAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _completeNative(forward: true);
    } else if (status == AnimationStatus.dismissed) {
      _completeNative(forward: false);
    }
  }

  void _completeNative({required bool forward}) {
    if (_nativeCompleted) return;
    _nativeCompleted = true;
    final controller = _native;
    _native = null;
    if (controller == null) return;
    controller.removeListener(_onNativeChanged);
    controller.complete(forward: forward);
    // Release the controller after the tail call. A later pop of the reader
    // route is handled by the Flutter transition, which needs its own cover
    // layer back; `overlayActive` must no longer hide it.
    controller.dispose();
  }

  @override
  void dispose() {
    widget.animation.removeStatusListener(_onAnimationStatus);
    final controller = _native;
    _native = null;
    if (controller != null) {
      controller.removeListener(_onNativeChanged);
      if (!_nativeCompleted) {
        _nativeCompleted = true;
        controller.complete(forward: _routeProgress >= 0.5);
      }
      controller.dispose();
    }
    if (_ownsBack) _back.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MiuixMotion.reduceMotionOf(context)) return widget.child;
    final scheme = Theme.of(context).colorScheme;
    final surfaceColor = scheme.surface;
    final dark = scheme.brightness == Brightness.dark;
    final screen = Offset.zero & MediaQuery.sizeOf(context);
    final source = widget.sourceRect;
    final cover = widget.coverImage;
    final isAppTile = cover == null;
    final sourceColor = widget.sourceColor;

    return AnimatedBuilder(
      animation: Listenable.merge([widget.animation, _back]),
      child: widget.child,
      builder: (context, child) {
        // Use the route controller's linear value directly for both push and
        // pop. Sharing one non-linear mapping keeps the close visually
        // consistent with the launch instead of switching to another curve
        // half-way through the gesture.
        final progress = widget.route.offstage
            ? 1.0
            : widget.animation.value.clamp(0.0, 1.0).toDouble();
        _routeProgress = progress;

        // Phase 1 — touch pressure: the source tile/page dips around its
        // centre and darkens slightly, like an iOS home-screen icon being
        // pressed. The dip is only 8% of the timeline (~32 ms) so release
        // feels immediate rather than held down.
        final pressScale = isAppTile ? _appTilePressScale : _coverPressScale;
        final contentMinScale = isAppTile
            ? _appTileContentMinScale
            : _coverContentMinScale;
        final pressT = (progress / _pressEnd).clamp(0.0, 1.0);
        final pressed = Curves.easeOutCubic.transform(pressT);
        final pressScaleNow = 1.0 - (1.0 - pressScale) * pressed;

        // Phase 2 — non-linear elastic release: the surface expands with a
        // fast decelerating curve while the two-stage bounce curve adds one
        // crisp overshoot and settles without a spring tail.
        final releaseT = ((progress - _pressEnd) / (1.0 - _pressEnd)).clamp(
          0.0,
          1.0,
        );
        final expansion = releaseT <= 0
            ? 0.0
            : MiuixMotion.readerExpand.transform(releaseT);
        final bounce = releaseT <= 0
            ? 0.0
            : MiuixMotion.readerBounce.transform(releaseT);
        final bounceScale = pressScaleNow + (1.0 - pressScaleNow) * bounce;

        _native?.update(releaseT);
        final nativeActive = _native?.overlayActive ?? false;

        final rawRect = Rect.lerp(source, screen, expansion)!;
        final rect = Rect.fromCenter(
          center: rawRect.center,
          width: math.max(1.0, rawRect.width * bounceScale),
          height: math.max(1.0, rawRect.height * bounceScale),
        );
        final radius = isAppTile
            ? _appWindowRadius(widget.sourceRadius, expansion)
            : (widget.sourceRadius * (1.0 - expansion)).clamp(
                0.0,
                widget.sourceRadius,
              );
        final contentScale = contentMinScale + (1.0 - contentMinScale) * bounce;
        // App tiles keep their own pressed colour briefly, then morph into
        // the reader surface as the window grows (iOS icon -> app window).
        final portalColor = sourceColor == null
            ? surfaceColor
            : Color.lerp(
                    sourceColor,
                    surfaceColor,
                    Curves.easeOutCubic.transform(
                      ((releaseT - 0.04) / 0.44).clamp(0.0, 1.0),
                    ),
                  ) ??
                  surfaceColor;

        // Reader content shows up like a miniature app preview inside the
        // expanding portal instead of waiting for the surface to finish.
        final contentStart = isAppTile ? 0.0 : 0.02;
        final contentSpan = isAppTile ? 0.42 : 0.46;
        final contentT = ((releaseT - contentStart) / contentSpan).clamp(
          0.0,
          1.0,
        );
        final pageOpacity = _easeOutCubic(contentT);
        final coverT = ((releaseT - 0.08) / 0.50).clamp(0.0, 1.0);
        final coverOpacity = cover == null
            ? 0.0
            : (1.0 - _easeOutCubic(coverT)).clamp(0.0, 1.0).toDouble();

        final pressFade = ((releaseT / 0.16).clamp(0.0, 1.0)).toDouble();
        final pressDim =
            ((isAppTile ? 0.10 : 0.14) *
                    pressed *
                    (1.0 - Curves.easeOut.transform(pressFade)))
                .clamp(0.0, 1.0)
                .toDouble();
        final showRim =
            expansion < 0.995 &&
            rect.width < screen.width - 0.5 &&
            rect.height < screen.height - 0.5;
        final rimAlpha = (1.0 - expansion) * (dark ? 0.20 : 0.32);
        final scrimAlpha = isAppTile ? 0.24 * pressed * (1.0 - expansion) : 0.0;

        final clip = _RoundedRectClipper(rect: rect, radius: radius);
        return Stack(
          fit: StackFit.expand,
          children: [
            // iOS home-screen dimming: while an app tile launches, the page
            // behind it recedes under a soft scrim and clears as the app
            // window reaches the screen edges.
            if (scrimAlpha > 0.001)
              Positioned.fill(
                child: IgnorePointer(
                  child: ColoredBox(
                    key: const ValueKey('miuix-reader-launch-scrim'),
                    color: Colors.black.withValues(alpha: scrimAlpha),
                  ),
                ),
              ),
            Positioned.fromRect(
              rect: rect,
              child: IgnorePointer(
                key: const ValueKey('miuix-reader-expand-bounds'),
                child: const SizedBox.expand(),
              ),
            ),
            // One clip owns both the expanding surface and the page content.
            // Keeping the Reader at its full-screen layout size while the
            // outer rounded rect grows avoids re-laying out the image reader
            // every animation frame, and one ClipPath instead of two keeps the
            // predictive-back reverse cheap to repaint.
            ClipPath(
              key: const ValueKey('miuix-reader-expand-surface'),
              clipper: clip,
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(color: portalColor),
                  // Keep the destination subtree mounted for the whole
                  // flight. Offstage/Opacity-style conditional mounting made
                  // a quick cancel dispose image readers and caused a blank
                  // frame on re-entry. IgnorePointer keeps the source surface
                  // interactive only after it is fully visible.
                  Transform.scale(
                    key: const ValueKey('miuix-reader-content-scale'),
                    scale: contentScale,
                    alignment: Alignment.center,
                    child: IgnorePointer(
                      ignoring: pageOpacity < 1.0,
                      child: child,
                    ),
                  ),
                  // Blend the solid surface over the already-laid-out page
                  // instead of wrapping the whole reader in Opacity. A
                  // non-opaque full-screen Opacity would allocate and rasterize
                  // a saveLayer every frame; a translucent-colored overlay
                  // produces the same crossfade without that extra layer.
                  if (pageOpacity < 0.999)
                    IgnorePointer(
                      key: const ValueKey('miuix-reader-content-scrim'),
                      child: ColoredBox(
                        color: portalColor.withValues(
                          alpha: (1.0 - pageOpacity).clamp(0.0, 1.0),
                        ),
                      ),
                    ),
                  if (pressDim > 0.001)
                    IgnorePointer(
                      child: ColoredBox(
                        color: Colors.black.withValues(alpha: pressDim),
                      ),
                    ),
                ],
              ),
            ),
            // Thin rim makes the expanding surface read as a floating app
            // window while it has not reached the screen edges yet.
            if (showRim)
              Positioned.fromRect(
                rect: rect,
                child: IgnorePointer(
                  child: DecoratedBox(
                    key: const ValueKey('miuix-reader-window-rim'),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(radius),
                      border: Border.all(
                        color: scheme.onSurface.withValues(alpha: rimAlpha),
                        width: 0.8,
                      ),
                    ),
                  ),
                ),
              ),
            if (cover != null && progress < 0.999 && !nativeActive)
              Positioned.fromRect(
                rect: rect,
                child: IgnorePointer(
                  child: RepaintBoundary(
                    key: const ValueKey('miuix-reader-cover-flight'),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(radius),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Opacity(
                            opacity: coverOpacity,
                            child: Image(
                              image: cover,
                              fit: BoxFit.cover,
                              alignment: Alignment.center,
                              gaplessPlayback: true,
                              filterQuality: FilterQuality.low,
                              errorBuilder: (context, error, stackTrace) =>
                                  ColoredBox(color: surfaceColor),
                            ),
                          ),
                          if (pressDim > 0.001)
                            ColoredBox(
                              color: Colors.black.withValues(alpha: pressDim),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  static double _easeOutCubic(double t) {
    final inv = 1.0 - t;
    return 1.0 - inv * inv * inv;
  }

  /// App-launch window corner radius: grows from the tapped tile's radius to a
  /// generous app-window radius, then melts into zero as the window fills the
  /// screen. Cover launches keep their simple linear radius interpolation.
  static double _appWindowRadius(double sourceRadius, double expansion) {
    final grow = Curves.easeOutCubic.transform(
      (expansion / 0.62).clamp(0.0, 1.0),
    );
    final settle = Curves.easeInCubic.transform(
      ((expansion - 0.76) / 0.24).clamp(0.0, 1.0),
    );
    final radius = sourceRadius + (30.0 - sourceRadius) * grow;
    return (radius * (1.0 - settle)).clamp(0.0, 30.0);
  }
}

/// Tactile press wrapper for buttons and chapter tiles that launch the reader.
///
/// The pointer-down press shrinks the real trigger to 95.5% (cancelled when
/// the gesture turns into a scroll), and release settles with a small
/// overshoot. It only observes pointer events, so the child keeps owning taps,
/// ripples and accessibility semantics.
class MiuixAppLaunchPress extends StatefulWidget {
  const MiuixAppLaunchPress({
    super.key,
    required this.child,
    this.enabled = true,
  });

  final Widget child;
  final bool enabled;

  @override
  State<MiuixAppLaunchPress> createState() => _MiuixAppLaunchPressState();
}

class _MiuixAppLaunchPressState extends State<MiuixAppLaunchPress> {
  static const double _pressedScale = 0.955;
  static const double _slop = 14.0;

  bool _pressed = false;
  int? _pointer;
  Offset? _down;

  void _setPressed(bool pressed) {
    if (_pressed == pressed) return;
    setState(() => _pressed = pressed);
  }

  void _release([PointerEvent? event]) {
    if (event != null && event.pointer != _pointer) return;
    _pointer = null;
    _down = null;
    _setPressed(false);
  }

  @override
  void didUpdateWidget(covariant MiuixAppLaunchPress oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled) _release();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MiuixMotion.reduceMotionOf(context);
    return Listener(
      behavior: HitTestBehavior.deferToChild,
      onPointerDown: (event) {
        if (!widget.enabled || _pointer != null) return;
        _pointer = event.pointer;
        _down = event.position;
        _setPressed(true);
      },
      onPointerMove: (event) {
        if (event.pointer != _pointer) return;
        final down = _down;
        if (down != null && (event.position - down).distance > _slop) {
          _release(event);
        }
      },
      onPointerUp: _release,
      onPointerCancel: _release,
      child: AnimatedScale(
        key: const ValueKey('miuix-app-launch-press'),
        scale: _pressed ? _pressedScale : 1.0,
        duration: reduceMotion
            ? Duration.zero
            : Duration(milliseconds: _pressed ? 90 : 320),
        curve: _pressed
            ? Curves.easeOutCubic
            : const Cubic(0.20, 1.55, 0.38, 1.0),
        child: widget.child,
      ),
    );
  }
}

class _RoundedRectClipper extends CustomClipper<Path> {
  const _RoundedRectClipper({required this.rect, required this.radius});

  final Rect rect;
  final double radius;

  @override
  Path getClip(Size size) {
    final r = radius.clamp(0.0, math.min(rect.width, rect.height) / 2);
    return Path()
      ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(r.toDouble())));
  }

  @override
  bool shouldReclip(_RoundedRectClipper oldClipper) =>
      oldClipper.rect != rect || oldClipper.radius != radius;
}
