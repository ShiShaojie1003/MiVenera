import 'package:flutter/widgets.dart';
import 'package:venera/components/liquid_glass/liquid_glass_quality_policy.dart';
import 'package:venera/components/liquid_glass/miuix_liquid_glass_surface.dart';

/// Geometry of the Miuix side rail as a function of `sideRailProgress`.
///
/// `sideRailProgress` is 0 for the folded icon rail (72dp) and 1 for the
/// expanded rail with labels (224dp). Every rail visual derives from that one
/// value so width, labels and surface shape can never drift apart.
abstract final class MiuixSideRailMetrics {
  /// Collapsed icon-only rail width (matches `_kFoldedSideBarWidth`).
  static const double collapsedWidth = 72.0;

  /// Expanded rail width with labels (matches `_kSideBarWidth`).
  static const double expandedWidth = 224.0;

  /// Height of a rail row.
  static const double itemHeight = 38.0;

  /// Corner radius of a rail row pill.
  static const double itemRadius = 19.0;

  /// Maximum corner radius of the rail surface itself.
  static const double maxCornerRadius = 28.0;

  /// Horizontal distance an unselected icon travels when the rail expands.
  static const double iconTravel = 2.0;

  /// Distance the label slides in from.
  static const double labelSlideIn = 8.0;

  static double clamp(double progress) =>
      progress.isNaN ? 0.0 : progress.clamp(0.0, 1.0).toDouble();

  /// Current width of the rail.
  static double widthFor(double progress) {
    final p = clamp(progress);
    return collapsedWidth + (expandedWidth - collapsedWidth) * p;
  }

  /// Progress mapped with the rail's decelerating curve (width and surface
  /// shape follow the finger linearly; label opacity eases in later).
  static double labelProgressFor(double progress) {
    final p = clamp(progress);
    // Labels only start appearing once the rail has room for them.
    return ((p - 0.25) / 0.75).clamp(0.0, 1.0).toDouble();
  }

  /// Opacity of row labels.
  static double labelOpacityFor(double progress) => labelProgressFor(progress);

  /// Horizontal offset of row labels (slides in from the left).
  static double labelOffsetFor(double progress) =>
      (1.0 - labelProgressFor(progress)) * -labelSlideIn;

  /// Horizontal offset of icons (slight settle as the rail widens).
  static double iconOffsetFor(double progress) =>
      (1.0 - clamp(progress)) * iconTravel;

  /// Corner radius of the rail surface: folds to a tighter radius when
  /// collapsed and opens into a softer card when expanded.
  static double cornerRadiusFor(double progress) {
    final p = clamp(progress);
    return 16.0 + (maxCornerRadius - 16.0) * p;
  }

  /// Refraction strength hint in `[0.4, 1.0]` for the glass material.
  static double refractionFor(double progress) => 0.4 + 0.6 * clamp(progress);

  /// Glass blur intensity shared with label/width progress. The folded rail
  /// stays lighter; expanding increases frost without changing the quality
  /// tier or restarting surface identity.
  static double blurSigmaFor(double progress) => 11.0 + 7.0 * clamp(progress);
}

/// Liquid-glass presentation of the Miuix side rail.
///
/// The rail does not own page selection or action registration — those stay in
/// [NaviPaneState]. It only paints the rail background with the shared
/// [MiuixLiquidGlassSurface] (quality resolved by the policy) and wraps the
/// scrolling content in a [RepaintBoundary] so expanding the rail never
/// repaints the page stack.
class MiuixLiquidSideRail extends StatelessWidget {
  const MiuixLiquidSideRail({
    super.key,
    required this.progress,
    required this.child,
    this.solidFallback,
    this.qualityOverride,
  });

  /// `0` folded icon rail, `1` expanded rail with labels.
  final double progress;

  /// Rail content (logo block + navigation groups).
  final Widget child;

  /// Painted instead of glass when the quality policy resolves to solid.
  final LiquidGlassSolidFallbackBuilder? solidFallback;

  /// Overrides the policy (tests / forced quality).
  final LiquidGlassTier? qualityOverride;

  @override
  Widget build(BuildContext context) {
    final p = MiuixSideRailMetrics.clamp(progress);
    final width = MiuixSideRailMetrics.widthFor(p);
    return SizedBox(
      width: width,
      height: double.infinity,
      child: MiuixLiquidGlassSurface(
        role: LiquidGlassRole.sideRail,
        radius: MiuixSideRailMetrics.cornerRadiusFor(p),
        width: width,
        blurSigma: MiuixSideRailMetrics.blurSigmaFor(p),
        qualityOverride: qualityOverride,
        solidFallback: solidFallback,
        child: RepaintBoundary(child: child),
      ),
    );
  }
}
