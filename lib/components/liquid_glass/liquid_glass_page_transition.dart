import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:venera/components/liquid_glass/liquid_glass_helpers.dart'
    show GlassPageTransitionClip;
import 'package:venera/components/liquid_glass/liquid_glass_quality_policy.dart';
import 'package:venera/theme/miuix/miuix_page_transitions.dart';

/// Opt-in page transition that decorates MiVenera's Miuix side-push with a
/// liquid-glass rim glow while the page moves.
///
/// The motion itself is still produced by [MiuixPageTransitionsBuilder] — the
/// single source of truth for the slide, covered-page parallax and Android
/// predictive-back gesture. This builder optionally applies the upstream
/// [GlassPageTransitionClip] with the same route animation (no second route or
/// gesture detector), then paints a non-clipping rim along the moving page
/// edges (no extra BackdropFilter) whose opacity follows `sin(π · t)` so it
/// peaks mid-flight and vanishes at rest. It remains scoped to settings
/// secondary/tertiary pages, leaving all other routes unchanged.
///
/// The rim is skipped when Reduce Motion is on or the quality policy resolves
/// to [LiquidGlassTier.solid].
class MiuixLiquidGlassPageTransitionsBuilder extends PageTransitionsBuilder {
  const MiuixLiquidGlassPageTransitionsBuilder({
    this.cornerRadius = 28.0,
    this.maxRimOpacity = 0.5,
    this.transitionCornerRadius,
  });

  /// Corner radius of the glass rim while the page is moving.
  final double cornerRadius;

  /// Peak opacity of the rim highlight.
  final double maxRimOpacity;

  /// Optional upstream glass card clip applied during this route transition.
  /// Null preserves the Miuix route's existing unclipped edge behavior.
  /// The route's own [animation] remains the sole progress source, including
  /// Android predictive back progress; this does not add a second route or
  /// gesture detector.
  final double? transitionCornerRadius;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final env = LiquidGlassEnvironment.fromContext(context, animating: true);
    final tier = LiquidGlassQualityPolicy.resolve(
      role: LiquidGlassRole.popup,
      env: env,
    );
    final useRim = !env.reduceMotion && tier != LiquidGlassTier.solid;
    Widget decorated = child;
    if (useRim && maxRimOpacity > 0) {
      final dark = Theme.of(context).brightness == Brightness.dark;
      decorated = Stack(
        fit: StackFit.expand,
        children: [
          child,
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: MiuixGlassPageRimPainter(
                  animation: animation,
                  radius: cornerRadius,
                  maxOpacity: maxRimOpacity,
                  dark: dark,
                ),
              ),
            ),
          ),
        ],
      );
    }
    final clipped = transitionCornerRadius == null
        ? decorated
        : GlassPageTransitionClip(
            cornerRadius: transitionCornerRadius,
            primaryAnimation: animation,
            secondaryAnimation: secondaryAnimation,
            child: decorated,
          );
    return const MiuixPageTransitionsBuilder().buildTransitions(
      route,
      context,
      animation,
      secondaryAnimation,
      clipped,
    );
  }
}

class MiuixGlassPageRimPainter extends CustomPainter {
  MiuixGlassPageRimPainter({
    required this.animation,
    required this.radius,
    required this.maxOpacity,
    required this.dark,
  }) : super(repaint: animation);

  final Animation<double> animation;
  final double radius;
  final double maxOpacity;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final t = animation.value.clamp(0.0, 1.0).toDouble();
    if (t <= 0.001 || t >= 0.999) return;
    // Peaks mid-flight and vanishes at both ends so the rest state is
    // pixel-identical to the plain Miuix transition.
    final strength = math.sin(math.pi * t) * maxOpacity;
    if (strength <= 0.001) return;

    final r = radius * (1.0 - t);
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(0.5),
      Radius.circular(r),
    );
    final highlight = (dark ? Colors.white : Colors.white).withValues(
      alpha: dark ? strength : strength * 0.9,
    );
    final faint = Colors.white.withValues(alpha: strength * 0.25);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [highlight, faint, Colors.transparent, highlight],
        stops: const [0.0, 0.35, 0.7, 1.0],
      ).createShader(rect);
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(covariant MiuixGlassPageRimPainter oldDelegate) {
    return oldDelegate.animation != animation ||
        oldDelegate.radius != radius ||
        oldDelegate.maxOpacity != maxOpacity ||
        oldDelegate.dark != dark;
  }
}
