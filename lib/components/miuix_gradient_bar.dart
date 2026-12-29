import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Defaults for the Miuix gradient-blur top bar, taken from the reference
/// HyperOS 4 top bar: a sigma-24 blur under a surface tint of about 73 %, both
/// fading completely over an overhang below the bar row.
abstract final class MiuixGradientBarDefaults {
  /// Height of the title/actions row, excluding the status bar inset.
  static const double barHeight = 56;

  /// Distance the blur/tint band continues below the bar row while it fades
  /// out, so the band never ends in a hard blurred edge.
  static const double overhang = 24;

  /// Gaussian blur sigma of the band.
  static const double blurSigma = 24;

  /// Surface tint alpha at the top of the band.
  static const double tintAlpha = 0.73;

  /// Blur mask: full strength until 55 % of the band, then fading out so the
  /// blurred and tinted areas end together instead of at a hard edge.
  static const LinearGradient blurMask = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    stops: [0, .55, 1],
    colors: [Color(0xFFFFFFFF), Color(0xFFFFFFFF), Color(0x00FFFFFF)],
  );
}

/// The blurred, tinted band painted behind a [MiuixGradientTopBar].
///
/// It fills its parent's bounds (the whole band, from the top of the pane down
/// to [MiuixGradientBarDefaults.overhang] below the bar row). The backdrop is
/// blurred under a vertical `dstIn` mask so the blur strength fades to zero
/// toward the bottom, and the surface tint is painted above it with a matching
/// fade.
///
/// Place it outside the page's backdrop-capture layer so the band samples the
/// page underneath and the floating glass capsule never samples the band.
class MiuixGradientBarBackdrop extends StatelessWidget {
  const MiuixGradientBarBackdrop({
    super.key,
    required this.color,
    this.blurSigma = MiuixGradientBarDefaults.blurSigma,
    this.tintAlpha = MiuixGradientBarDefaults.tintAlpha,
  });

  /// Surface colour token, usually `MiuixTheme.of(context).colors.surface`.
  final Color color;

  final double blurSigma;

  /// Surface tint alpha at the top of the band.
  final double tintAlpha;

  /// Band stops from top to bottom. The tint alphas mirror the official
  /// `MiuixGlassTopAppBarDefaults.bandBrush` (which tops out at .62), scaled to
  /// [tintAlpha] (.73 by default).
  static const _tintStopRatios = <double>[0, .45, .58, .72, .86, 1];
  static const _tintAlphaFactors = <double>[1, 1, .806, .548, .29, 0];

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: MiuixGradientBarDefaults.blurMask.createShader,
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(
                sigmaX: blurSigma,
                sigmaY: blurSigma,
                tileMode: ui.TileMode.mirror,
              ),
              child: const SizedBox.expand(),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: _tintStopRatios,
                colors: [
                  for (final factor in _tintAlphaFactors)
                    color.withValues(alpha: tintAlpha * factor),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Miuix gradient-blur top bar overlay.
///
/// The widget spans the status bar, a foreground band of [extent] (the action
/// row, the rolling page title, plus any page-specific search or filter row)
/// and the fade overhang below it. Only [child] reacts to pointers, so content
/// underneath keeps receiving scrolls and taps everywhere except on the
/// interactive actions. The page reserves the status bar plus
/// [MiuixGradientBarDefaults.barHeight] as its top inset, so its first item
/// starts below the title while the page background and scrolled content
/// continue behind the taller band.
class MiuixGradientTopBar extends StatelessWidget {
  const MiuixGradientTopBar({
    super.key,
    required this.color,
    required this.topInset,
    required this.child,
    this.extent = MiuixGradientBarDefaults.barHeight,
    this.childHeight = MiuixGradientBarDefaults.barHeight,
  });

  /// Surface colour token painted into the band.
  final Color color;

  /// Top window inset (status bar) painted as part of the band.
  final double topInset;

  /// Title/action row, laid out at [MiuixGradientBarDefaults.barHeight].
  final Widget child;

  /// Total height of the foreground band below [topInset], excluding the
  /// fading [MiuixGradientBarDefaults.overhang]. The default is the action row
  /// alone. Pages with a rolling title, a search field or filter chips placed
  /// just below that row can reserve a taller band so the blur/tint continues
  /// behind them. The navigation header shrinks this value in step with the
  /// page's rolling-header collapse while [childHeight] stays fixed, so the
  /// foreground title keeps its animation window.
  final double extent;

  /// Height given to [child] directly below [topInset]. Defaults to the action
  /// row alone; the navigation header passes the action row plus the rolling
  /// title band here.
  final double childHeight;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: topInset + extent + MiuixGradientBarDefaults.overhang,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        // The blur/tint band shrinks as the page collapses, while the
        // foreground window ([childHeight]) stays tall enough for the rolling
        // title. Never clip that foreground to the shorter backdrop.
        clipBehavior: Clip.none,
        children: [
          IgnorePointer(child: MiuixGradientBarBackdrop(color: color)),
          Positioned(
            top: topInset,
            left: 0,
            right: 0,
            height: childHeight,
            child: child,
          ),
        ],
      ),
    );
  }
}
