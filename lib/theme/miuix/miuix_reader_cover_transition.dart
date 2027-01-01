import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:venera/theme/miuix/miuix_motion.dart';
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
  });

  final Rect sourceRect;
  final double sourceRadius;
  final ImageProvider<Object>? coverImage;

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
    required this.child,
  });

  final PageRoute<dynamic> route;
  final Animation<double> animation;
  final Rect sourceRect;
  final double sourceRadius;
  final ImageProvider<Object>? coverImage;
  final Widget child;

  @override
  State<_MiuixReaderCoverTransition> createState() =>
      _MiuixReaderCoverTransitionState();
}

class _MiuixReaderCoverTransitionState
    extends State<_MiuixReaderCoverTransition> {
  static const _pressEnd = 0.10;
  static const _contentStart = 0.06;
  static const _contentEnd = 0.78;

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
    if (_ownsBack) _back.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MiuixMotion.reduceMotionOf(context)) return widget.child;
    final reduceMotion = false;
    final scheme = Theme.of(context).colorScheme;
    final surfaceColor = scheme.surface;
    final screen = Offset.zero & MediaQuery.sizeOf(context);
    final source = widget.sourceRect;
    final cover = widget.coverImage;

    return AnimatedBuilder(
      animation: Listenable.merge([widget.animation, _back]),
      child: widget.child,
      builder: (context, child) {
        final progress = _back
            .visualProgress(widget.animation, reduceMotion: reduceMotion)
            .clamp(0.0, 1.0)
            .toDouble();
        // Keep the transition surface mounted at the exact source frame.
        // Returning SizedBox.shrink() here unmounted the reader during an
        // interrupted predictive-back cancel, so the next frame rebuilt its
        // images and could flash. The same stable stack now handles progress
        // zero and the route can be reversed at any time.

        // Small press phase at the start: the source button surface dips
        // down by about four percent, then releases into the expansion. The
        // phase is part of the single route progress, so reversing restores it
        // continuously instead of playing a separate shrink animation.
        final pressT = (progress / _pressEnd).clamp(0.0, 1.0);
        final pressScale = 1.0 - 0.045 * math.sin(math.pi * pressT);
        final expansion = ((progress - _pressEnd) / (1.0 - _pressEnd)).clamp(
          0.0,
          1.0,
        );
        final rawRect = Rect.lerp(source, screen, expansion)!;
        final rect = Rect.fromCenter(
          center: rawRect.center,
          width: math.max(1.0, rawRect.width * pressScale),
          height: math.max(1.0, rawRect.height * pressScale),
        );
        final radius = widget.sourceRadius * (1.0 - expansion);
        final contentT =
            ((progress - _contentStart) / (_contentEnd - _contentStart)).clamp(
              0.0,
              1.0,
            );
        final contentOpacity = _easeOutCubic(contentT);
        final coverOpacity = cover == null
            ? 0.0
            : (1.0 - contentOpacity).clamp(0.0, 1.0).toDouble();
        final pageOpacity = contentOpacity;

        final clip = _RoundedRectClipper(rect: rect, radius: radius);
        return Stack(
          fit: StackFit.expand,
          children: [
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
                  ColoredBox(color: surfaceColor),
                  // Keep the destination subtree mounted for the whole
                  // flight. Offstage/Opacity-style conditional mounting made
                  // a quick cancel dispose image readers and caused a blank
                  // frame on re-entry. IgnorePointer keeps the source surface
                  // interactive only after it is fully visible.
                  IgnorePointer(ignoring: pageOpacity < 1.0, child: child),
                  // Blend the solid surface over the already-laid-out page
                  // instead of wrapping the whole reader in Opacity. A
                  // non-opaque full-screen Opacity would allocate and rasterize
                  // a saveLayer every frame; a translucent-colored overlay
                  // produces the same crossfade without that extra layer.
                  if (pageOpacity > 0.001 && pageOpacity < 0.999)
                    IgnorePointer(
                      child: ColoredBox(
                        color: surfaceColor.withValues(
                          alpha: (1.0 - pageOpacity).clamp(0.0, 1.0),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (cover != null && progress < 0.999)
              Positioned.fromRect(
                rect: rect,
                child: IgnorePointer(
                  child: RepaintBoundary(
                    key: const ValueKey('miuix-reader-cover-flight'),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(radius),
                      child: Opacity(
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
