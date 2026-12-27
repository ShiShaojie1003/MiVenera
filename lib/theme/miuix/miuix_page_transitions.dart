import 'package:flutter/material.dart';

/// Miuix navigation animation ("side push").
///
/// The new page enters from the trailing edge while the page underneath slides
/// a quarter of a page towards the leading edge and dims. Pushing back plays
/// the same motion in reverse. The entering page gets softly rounded leading
/// corners and a light edge shadow while it is moving.
class MiuixPageTransitionsBuilder extends PageTransitionsBuilder {
  const MiuixPageTransitionsBuilder();

  static const Curve _motionCurve = Cubic(0.22, 1, 0.36, 1);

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
    final primary = animation.drive(CurveTween(curve: _motionCurve));
    final secondary = secondaryAnimation.drive(CurveTween(curve: _motionCurve));
    final dark = Theme.of(context).brightness == Brightness.dark;

    return AnimatedBuilder(
      animation: Listenable.merge([primary, secondary]),
      child: child,
      builder: (context, child) {
        final t = primary.value.clamp(0.0, 1.0).toDouble();
        final covered = secondary.value.clamp(0.0, 1.0).toDouble();
        final travel = (1 - t) * direction - 0.25 * covered * direction;
        final radius = 20.0 * (1 - t) * (1 - t);

        Widget page = child!;
        if (radius > 0.05) {
          final corners = BorderRadius.only(
            topLeft: Radius.circular(direction > 0 ? radius : 0),
            bottomLeft: Radius.circular(direction > 0 ? radius : 0),
            topRight: Radius.circular(direction > 0 ? 0 : radius),
            bottomRight: Radius.circular(direction > 0 ? 0 : radius),
          );
          page = DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: corners,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(
                    alpha: (dark ? 0.36 : 0.16) * (1 - t),
                  ),
                  blurRadius: 28,
                  spreadRadius: -8,
                  offset: Offset(-10 * direction, 0),
                ),
              ],
            ),
            child: ClipRRect(borderRadius: corners, child: page),
          );
        }

        page = FractionalTranslation(
          translation: Offset(travel, 0),
          child: page,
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
  }
}
