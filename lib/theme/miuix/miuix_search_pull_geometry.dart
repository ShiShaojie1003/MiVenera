import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

/// Pure geometry for the top-edge pull search morph.
///
/// The pull gesture, the in-header preview, the shared Hero shuttle and the
/// pushed search page all derive every visual property from this one value
/// object. It contains no widget/controller state, so the same frame can be
/// reproduced in tests and no two surfaces can independently invent a slightly
/// different width, radius, blur strength or content fade.
@immutable
class MiuixSearchPullGeometry {
  const MiuixSearchPullGeometry({
    required this.rawDistance,
    required this.visualDistance,
    required this.progress,
    required this.sourceRect,
    required this.destinationRect,
    required this.currentButtonRect,
    required this.currentFieldRect,
    required this.cornerRadius,
    required this.searchLeft,
    required this.searchTop,
    required this.searchWidth,
    required this.searchHeight,
    required this.verticalDrop,
    required this.backgroundBlurProgress,
    required this.backgroundTintProgress,
    required this.contentOpacity,
    required this.contentOffset,
  });

  /// Minimum finger travel used by the release policy before search may open.
  ///
  /// This is a commit floor, not the visual drag scale: the preview itself is
  /// mapped through viewport-relative exponential damping so the field keeps
  /// travelling towards the upper-middle of the screen instead of stopping at
  /// a fixed pixel offset.
  static const double triggerDistance = 96.0;

  /// Downward travel at [defaultViewportHeight] for the reference geometry.
  static const double maxDrop = 150.0;

  /// Viewport height used when a caller does not provide one (for example in
  /// pure geometry tests or a field whose position is already fixed).
  static const double defaultViewportHeight = 600.0;

  /// Fraction of the viewport where the pulled search field comes to rest.
  static const double targetTopRatio = 0.25;

  /// Smallest / largest downward travel of the field below the toolbar.
  static const double minDrop = 64.0;
  static const double maxViewportDrop = 240.0;

  /// Exponential resistance is proportional to the viewport so a pull on a
  /// short and a tall screen feels equally weighted instead of using one
  /// hard-coded finger distance.
  static const double resistanceRatio = 0.215;
  static const double minResistanceDistance = 84.0;
  static const double maxResistanceDistance = 190.0;

  /// Vertical travel of the below-search content while it fades in or out.
  ///
  /// The content sits slightly above its resting position while hidden, so a
  /// cancelled pull fades it upward as the field rebounds.
  static const double contentRevealShift = 24.0;

  /// Pull progress at which the below-search content begins to appear.
  ///
  /// Starting a little earlier lets the content rise and fade in while the
  /// field is still growing instead of appearing only after the pull has
  /// already reached its fully expanded state.
  static const double contentRevealStart = 0.28;

  /// Raw downward distance in logical pixels.
  final double rawDistance;

  /// Damped downward travel, bounded by the viewport-relative target.
  final double visualDistance;

  /// Normalized pull progress in `[0, 1]` derived from the finger distance.
  final double progress;

  /// Source rectangle of the collapsed search action.
  final Rect sourceRect;

  /// Resting full-width target of the expanded search field.
  final Rect destinationRect;

  /// Current motion rectangle of the collapsed button.
  final Rect currentButtonRect;

  /// Current motion rectangle of the expanding field (including [visualDistance]).
  final Rect currentFieldRect;

  final double cornerRadius;
  final double searchLeft;
  final double searchTop;
  final double searchWidth;
  final double searchHeight;
  final double verticalDrop;

  final double backgroundBlurProgress;
  final double backgroundTintProgress;
  final double contentOpacity;
  final double contentOffset;

  /// Viewport-relative target downward travel of the search field.
  ///
  /// The target puts the field's top around [targetTopRatio] of the viewport.
  /// [topInset] and [sourceTop] are the field's resting screen coordinates.
  static double targetDropForViewport(
    double viewportHeight, {
    double topInset = 0.0,
    double sourceTop = 0.0,
  }) {
    final height = viewportHeight.isFinite && viewportHeight > 0
        ? viewportHeight
        : defaultViewportHeight;
    final targetTop = height * targetTopRatio;
    final drop = targetTop - topInset - sourceTop;
    return drop.clamp(minDrop, maxViewportDrop).toDouble();
  }

  /// Progressive resistance scale for [viewportHeight].
  static double resistanceForViewport(double viewportHeight) {
    final height = viewportHeight.isFinite && viewportHeight > 0
        ? viewportHeight
        : defaultViewportHeight;
    return (height * resistanceRatio)
        .clamp(minResistanceDistance, maxResistanceDistance)
        .toDouble();
  }

  /// Inverse of [progressForDistance]: raw finger travel implied by [progress].
  ///
  /// Used when a new drag interrupts a still-settling preview so the pull
  /// continues from the painted frame instead of snapping back to zero.
  static double distanceForProgress(
    double progress, {
    double viewportHeight = defaultViewportHeight,
  }) {
    if (!progress.isFinite || progress <= 0.0) return 0.0;
    final p = progress.clamp(0.0, 0.999999).toDouble();
    return -resistanceForViewport(viewportHeight) * math.log(1.0 - p);
  }

  /// Normalized, exponentially damped pull progress for raw finger travel.
  ///
  /// The first pixels respond directly, then each additional pixel adds a
  /// smaller amount until progress approaches 1 asymptotically. No fixed
  /// travel distance maps to a hard stop, so the field can keep easing
  /// towards the upper-middle area with natural resistance.
  static double progressForDistance(
    double distance, {
    double viewportHeight = defaultViewportHeight,
  }) {
    if (!distance.isFinite || distance <= 0) return 0.0;
    final resistance = resistanceForViewport(viewportHeight);
    return (1.0 - math.exp(-distance / resistance)).clamp(0.0, 1.0).toDouble();
  }

  /// Converts a finger velocity (px/s) at [distance] into normalized progress
  /// velocity using the derivative of [progressForDistance].
  static double progressVelocityForDistance(
    double distance,
    double velocity, {
    double viewportHeight = defaultViewportHeight,
  }) {
    if (!velocity.isFinite || velocity == 0.0) return 0.0;
    final p = progressForDistance(distance, viewportHeight: viewportHeight);
    final resistance = resistanceForViewport(viewportHeight);
    return velocity * (1.0 - p) / resistance;
  }

  /// Exponential damped downward travel at [viewportHeight].
  ///
  /// Kept as a convenience for tests and previews; the screen coordinates of a
  /// live pull are derived from [resolve] with the same viewport inputs.
  static double dampedDistance(
    double rawDistance, {
    double viewportHeight = defaultViewportHeight,
    double topInset = 0.0,
    double sourceTop = 0.0,
  }) {
    if (!rawDistance.isFinite || rawDistance <= 0) return 0.0;
    final target = targetDropForViewport(
      viewportHeight,
      topInset: topInset,
      sourceTop: sourceTop,
    );
    return target *
        progressForDistance(rawDistance, viewportHeight: viewportHeight);
  }

  /// Resolves the complete visual state for a pull [progress] value.
  ///
  /// [progress] is already normalized through the viewport-relative
  /// exponential damping in [progressForDistance]. Width/left and the
  /// vertical drop retrace that same progress, so a cancelled spring and a
  /// committed handoff never apply a second conflicting curve.
  factory MiuixSearchPullGeometry.resolve({
    required double progress,
    required Rect sourceRect,
    required Rect destinationRect,
    double? sourceRadius,
    double? destinationRadius,
    double viewportHeight = defaultViewportHeight,
    double topInset = 0.0,
  }) {
    final p = progress.isFinite ? progress.clamp(0.0, 1.0).toDouble() : 0.0;
    final rawDistance =
        -resistanceForViewport(viewportHeight) * math.log(1.0 - p + 1e-12);
    final targetDrop = targetDropForViewport(
      viewportHeight,
      topInset: topInset,
      sourceTop: sourceRect.top,
    );
    // `progress` is already normalized through the viewport-relative
    // exponential damping. Mapping it linearly to the target drop keeps the
    // finger-to-field relationship progressive and makes release springs
    // retrace the same path continuously without a second curve.
    final visualDistance = targetDrop * p;
    // The pill reaches its full width slightly earlier than its downward
    // travel, so the field feels responsive horizontally while the damped
    // vertical motion continues towards the upper-middle of the screen.
    final surfaceT = MiuixSearchEasing.easeOut(p);
    final left = lerpDouble(sourceRect.left, destinationRect.left, surfaceT)!;
    final right = lerpDouble(
      sourceRect.right,
      destinationRect.right,
      surfaceT,
    )!;
    final baseTop = lerpDouble(sourceRect.top, destinationRect.top, p)!;
    final height = lerpDouble(sourceRect.height, destinationRect.height, p)!;
    final top = baseTop + visualDistance;
    final width = math.max(0.0, right - left);
    final radius = lerpDouble(
      sourceRadius ?? sourceRect.shortestSide / 2,
      destinationRadius ?? destinationRect.shortestSide / 2,
      p,
    )!;
    final contentT = ((p - contentRevealStart) / (1.0 - contentRevealStart))
        .clamp(0.0, 1.0)
        .toDouble();
    final contentOpacity = MiuixSearchEasing.easeOut(contentT);
    return MiuixSearchPullGeometry(
      rawDistance: rawDistance,
      visualDistance: visualDistance,
      progress: p,
      sourceRect: sourceRect,
      destinationRect: destinationRect,
      currentButtonRect: sourceRect.translate(0, visualDistance),
      currentFieldRect: Rect.fromLTWH(left, top, width, height),
      cornerRadius: radius,
      searchLeft: left,
      searchTop: top,
      searchWidth: width,
      searchHeight: height,
      verticalDrop: visualDistance,
      // Blur and tint intentionally share the same source progress so the
      // glass strength and the light/dark wash can never desynchronise.
      backgroundBlurProgress: p,
      backgroundTintProgress: p,
      contentOpacity: contentOpacity,
      // Hidden content sits above its resting position so a cancelled pull
      // fades upward while the field rebounds, instead of dropping below.
      contentOffset: -(1.0 - contentOpacity) * contentRevealShift,
    );
  }

  /// Resolves the content reveal from an arbitrary route/preview progress.
  factory MiuixSearchPullGeometry.forContent({
    required double progress,
    Rect sourceRect = Rect.zero,
    Rect destinationRect = Rect.zero,
    double viewportHeight = defaultViewportHeight,
    double topInset = 0.0,
  }) => MiuixSearchPullGeometry.resolve(
    progress: progress,
    sourceRect: sourceRect,
    destinationRect: destinationRect,
    viewportHeight: viewportHeight,
    topInset: topInset,
  );

  /// Fraction of the pull progress where content begins to appear.
  static double contentOpacityFor(double progress) {
    if (!progress.isFinite) return 0.0;
    final p = progress.clamp(0.0, 1.0).toDouble();
    final t = ((p - contentRevealStart) / (1.0 - contentRevealStart)).clamp(
      0.0,
      1.0,
    );
    return MiuixSearchEasing.easeOut(t);
  }

  static double contentOffsetFor(double progress) =>
      -(1.0 - contentOpacityFor(progress)) * contentRevealShift;

  /// Soft saturation used for the background wash so it never accelerates
  /// past the finger at the end of the pull.
  static double surfaceProgressFor(double progress) {
    if (!progress.isFinite) return 0.0;
    final p = progress.clamp(0.0, 1.0).toDouble();
    return MiuixSearchEasing.easeOut(p);
  }
}

/// Small pure-Dart interpolation helpers used by [MiuixSearchPullGeometry].
abstract final class MiuixSearchEasing {
  static double easeOut(double t) {
    final p = t.clamp(0.0, 1.0).toDouble();
    final inv = 1.0 - p;
    return 1.0 - inv * inv * inv;
  }
}

/// Convenience wrapper used by the shell to resolve geometry from a raw
/// [MiuixMotionState] progress without duplicating constants.
extension MiuixSearchPullGeometryFromProgress on double {
  MiuixSearchPullGeometry toSearchPullGeometry({
    required Rect sourceRect,
    required Rect destinationRect,
    double viewportHeight = MiuixSearchPullGeometry.defaultViewportHeight,
    double topInset = 0.0,
  }) => MiuixSearchPullGeometry.resolve(
    progress: this,
    sourceRect: sourceRect,
    destinationRect: destinationRect,
    viewportHeight: viewportHeight,
    topInset: topInset,
  );
}
