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

  /// Finger travel that maps to a fully expanded search field.
  static const double triggerDistance = 96.0;

  /// Asymptotic downward travel of the morphing search surface. The damping
  /// below keeps the first few logical pixels responsive while preventing a
  /// long overscroll from dragging the field far down the page.
  static const double maxDrop = 28.0;

  /// Distance scale of the exponential resistance used by [dampedDistance].
  static const double resistanceDistance = 48.0;

  /// Vertical travel of the below-search content while it fades in.
  static const double contentRevealShift = 16.0;

  /// Pull progress at which the below-search content begins to appear.
  ///
  /// Starting a little earlier lets the content rise and fade in while the
  /// field is still growing instead of appearing only after the pull has
  /// already reached its fully expanded state.
  static const double contentRevealStart = 0.28;

  /// Raw downward distance in logical pixels.
  final double rawDistance;

  /// Damped downward travel, bounded by [maxDrop].
  final double visualDistance;

  /// Follow progress in `[0, 1]` derived from the finger distance.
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

  /// Exponential follow damping shared by the preview and tests.
  ///
  /// The first few pixels stay responsive, while long overscrolls saturate
  /// below [maxDrop] so the pill never travels too far from the toolbar.
  static double dampedDistance(double rawDistance) {
    if (!rawDistance.isFinite || rawDistance <= 0) return 0.0;
    final damped =
        maxDrop * (1.0 - math.exp(-rawDistance / resistanceDistance));
    return damped.clamp(0.0, maxDrop).toDouble();
  }

  /// Converts a finger travel distance (whether from a live drag or a spring
  /// handoff) into the normalized progress consumed by the shared surface.
  static double progressForDistance(double distance) {
    if (!distance.isFinite || distance <= 0) return 0.0;
    return (distance / triggerDistance).clamp(0.0, 1.0).toDouble();
  }

  /// Resolves the complete visual state for a pull [progress] value.
  ///
  /// [progress] is the normalized finger progress (`distance / triggerDistance`
  /// clamped to 0..1). Width/left follow the finger linearly; only the
  /// vertical drop uses the bounded resistance curve so the surface never
  /// jumps to its final position or uses an ease-in/out curve while dragging.
  factory MiuixSearchPullGeometry.resolve({
    required double progress,
    required Rect sourceRect,
    required Rect destinationRect,
    double? sourceRadius,
    double? destinationRadius,
  }) {
    final p = progress.isFinite ? progress.clamp(0.0, 1.0).toDouble() : 0.0;
    final rawDistance = p * triggerDistance;
    final visualDistance = dampedDistance(rawDistance);
    final left = lerpDouble(sourceRect.left, destinationRect.left, p)!;
    final right = lerpDouble(sourceRect.right, destinationRect.right, p)!;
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
      contentOpacity: MiuixSearchEasing.easeOut(contentT),
      contentOffset:
          (1.0 - MiuixSearchEasing.easeOut(contentT)) * contentRevealShift,
    );
  }

  /// Resolves the content reveal from an arbitrary route/preview progress.
  factory MiuixSearchPullGeometry.forContent({
    required double progress,
    Rect sourceRect = Rect.zero,
    Rect destinationRect = Rect.zero,
  }) => MiuixSearchPullGeometry.resolve(
    progress: progress,
    sourceRect: sourceRect,
    destinationRect: destinationRect,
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
      (1.0 - contentOpacityFor(progress)) * contentRevealShift;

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
  }) => MiuixSearchPullGeometry.resolve(
    progress: this,
    sourceRect: sourceRect,
    destinationRect: destinationRect,
  );
}
