import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:venera/theme/miuix/miuix_motion.dart';
import 'package:venera/theme/miuix/miuix_page_transitions.dart';

/// One-shot expansion from the tapped details signal into the reader.
///
/// Comic details live in NaviPane's nested Navigator while the immersive
/// Reader is pushed on the root Navigator, so Flutter Hero cannot pair their
/// widgets. This route transition replaces the usual side-push completely:
/// there is no horizontal page slide layered on top of the cover animation.
///
/// When the cover is visible below the details top bar, [coverImage] expands
/// from [sourceRect] to the full screen and cross-fades to the reader near the
/// end. When no cover is available/visible the reader itself expands from the
/// tapped button rect. Both paths use the same route-owned progress, including
/// Android predictive back and interruptible push/pop.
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
    return AnimatedBuilder(
      animation: Listenable.merge([widget.animation, _back]),
      child: widget.child,
      builder: (context, child) {
        final progress = _back
            .visualProgress(widget.animation)
            .clamp(0.0, 1.0)
            .toDouble();
        final screen = Offset.zero & MediaQuery.sizeOf(context);
        final rect = Rect.lerp(widget.sourceRect, screen, progress)!;
        final radius = widget.sourceRadius * (1.0 - progress);
        final cover = widget.coverImage;
        // Without a cover the page itself grows from the tapped button: fade
        // it in over the first frames so the tiny clipped crop at the button
        // does not flash a slice of the reader UI.
        final pageOpacity = cover == null
            ? (progress / 0.16).clamp(0.0, 1.0).toDouble()
            : 1.0;
        return Stack(
          fit: StackFit.expand,
          children: [
            ClipPath(
              clipper: _RoundedRectClipper(rect: rect, radius: radius),
              clipBehavior: Clip.antiAlias,
              child: Opacity(opacity: pageOpacity, child: child),
            ),
            if (cover != null &&
                progress < 0.999 &&
                rect.width > 0 &&
                rect.height > 0)
              Positioned.fromRect(
                rect: rect,
                child: IgnorePointer(
                  child: Opacity(
                    opacity: ((0.98 - progress) / 0.24).clamp(0.0, 1.0),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(radius),
                      child: RepaintBoundary(
                        key: const ValueKey('miuix-reader-cover-flight'),
                        child: Image(
                          image: cover,
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                          errorBuilder: (context, error, stackTrace) =>
                              ColoredBox(
                                color: Theme.of(context).colorScheme.surface,
                              ),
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
