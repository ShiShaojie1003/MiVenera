import 'package:flutter/animation.dart';
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:venera/components/liquid_glass/liquid_glass_quality_policy.dart';

/// Fallback painter used when the resolved [LiquidGlassTier] is solid.
typedef LiquidGlassSolidFallbackBuilder = Widget Function(BuildContext context);

/// A rounded liquid glass surface backed by `liquid_glass_widgets`.
///
/// This is the single adapter every MiVenera surface goes through. It resolves
/// a [LiquidGlassTier] from the current [LiquidGlassEnvironment] with
/// [LiquidGlassQualityPolicy], then renders one of:
///
/// * [GlassQuality.premium] / [GlassQuality.standard] — shader glass via
///   [AdaptiveGlass];
/// * [GlassQuality.minimal] — shader-free blur via [AdaptiveGlass];
/// * [LiquidGlassTier.solid] — [solidFallback] (the existing MiVenera glass
///   without blur) or a flat theme-coloured box.
///
/// The surface never stacks a second blur: when the tier is not solid, the
/// package's own layer is the only blur pass.
class MiuixLiquidGlassSurface extends StatefulWidget {
  const MiuixLiquidGlassSurface({
    super.key,
    required this.child,
    required this.role,
    this.radius = 24,
    this.width,
    this.height,
    this.padding,
    this.solidFallback,
    this.qualityOverride,
    this.scrolling = false,
    this.animating = false,
    this.activity,
    this.tint,
    this.blurSigma = 14,
    this.clipBehavior = Clip.antiAlias,
    this.useOwnLayer = true,
    this.semanticsLabel,
  });

  final Widget child;

  /// Where this surface sits; decides the default quality tier.
  final LiquidGlassRole role;

  /// Corner radius of the rounded superellipse shape.
  final double radius;

  final double? width;
  final double? height;
  final EdgeInsetsGeometry? padding;

  /// Rendered when the resolved tier is solid. Usually the existing
  /// `AppGlassSurface` without its blur.
  final LiquidGlassSolidFallbackBuilder? solidFallback;

  /// Forces a specific tier (tests and explicit overrides).
  final LiquidGlassTier? qualityOverride;

  /// Whether the owning scrollable is currently being dragged.
  final bool scrolling;

  /// Whether the surface is currently morphing (e.g. the search pill).
  final bool animating;

  /// Optional driving controller. While it is animating the surface is treated
  /// as [animating] so the quality policy drops from premium to standard. The
  /// widget only rebuilds when the running state flips, never per frame.
  final AnimationController? activity;

  /// Optional glass tint colour. Defaults to the theme surface colour.
  final Color? tint;

  /// Blur strength expressed in MiVenera points (14 ≈ existing search pill).
  final double blurSigma;

  final Clip clipBehavior;

  /// Own compositing layer. Static chrome prefers `true`; surfaces whose bounds
  /// animate every frame pass `false` to avoid layer churn.
  final bool useOwnLayer;

  final String? semanticsLabel;

  @override
  State<MiuixLiquidGlassSurface> createState() =>
      _MiuixLiquidGlassSurfaceState();
}

class _MiuixLiquidGlassSurfaceState extends State<MiuixLiquidGlassSurface> {
  bool _active = false;

  @override
  void initState() {
    super.initState();
    _syncActivity();
    widget.activity?.addListener(_handleActivity);
  }

  @override
  void didUpdateWidget(covariant MiuixLiquidGlassSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activity != widget.activity) {
      oldWidget.activity?.removeListener(_handleActivity);
      widget.activity?.addListener(_handleActivity);
      _syncActivity();
    }
  }

  @override
  void dispose() {
    widget.activity?.removeListener(_handleActivity);
    super.dispose();
  }

  void _syncActivity() {
    _active = widget.activity?.isAnimating ?? false;
  }

  void _handleActivity() {
    final next = widget.activity?.isAnimating ?? false;
    if (next == _active) return;
    setState(() => _active = next);
  }

  @override
  Widget build(BuildContext context) {
    final animating = widget.animating || _active;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final env = LiquidGlassEnvironment.fromContext(
      context,
      scrolling: widget.scrolling,
      animating: animating,
    );
    final tier =
        widget.qualityOverride ??
        LiquidGlassQualityPolicy.resolve(role: widget.role, env: env);

    if (tier == LiquidGlassTier.solid) {
      final fallback = widget.solidFallback;
      return _withSemantics(
        fallback != null ? fallback(context) : _flatSolid(context, dark),
      );
    }

    final quality = LiquidGlassQualityPolicy.toGlassQuality(tier)!;
    final baseColor =
        widget.tint ?? (dark ? const Color(0xFF1C1C1E) : Colors.white);
    final settings = LiquidGlassSettings(
      thickness: 20,
      blur: LiquidGlassQualityPolicy.packageBlur(widget.blurSigma),
      glassColor: baseColor.withValues(alpha: dark ? 0.30 : 0.46),
      saturation: 1.4,
      lightIntensity: 1.1,
      chromaticAberration: 0.02,
      refractiveIndex: 1.2,
      glowIntensity: 0.5,
    );

    Widget content = widget.padding == null
        ? widget.child
        : Padding(padding: widget.padding!, child: widget.child);

    Widget surface = AdaptiveGlass(
      shape: LiquidRoundedSuperellipse(borderRadius: widget.radius),
      settings: settings,
      quality: quality,
      useOwnLayer: widget.useOwnLayer && !animating,
      clipBehavior: widget.clipBehavior,
      isInteractive: animating,
      child: content,
    );

    if (widget.width != null || widget.height != null) {
      surface = SizedBox(
        width: widget.width,
        height: widget.height,
        child: surface,
      );
    }
    return _withSemantics(surface);
  }

  Widget _withSemantics(Widget surface) {
    final label = widget.semanticsLabel;
    return label == null
        ? surface
        : Semantics(container: true, label: label, child: surface);
  }

  Widget _flatSolid(BuildContext context, bool dark) {
    Widget content = widget.padding == null
        ? widget.child
        : Padding(padding: widget.padding!, child: widget.child);
    Widget box = DecoratedBox(
      decoration: BoxDecoration(
        color: (widget.tint ?? (dark ? const Color(0xFF1C1C1E) : Colors.white))
            .withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(widget.radius),
      ),
      child: content,
    );
    if (widget.width != null || widget.height != null) {
      box = SizedBox(width: widget.width, height: widget.height, child: box);
    }
    return box;
  }
}
