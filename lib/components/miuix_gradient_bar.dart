import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:venera/components/liquid_glass/liquid_glass_helpers.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';

/// Defaults for the Miuix gradient-blur top bar, taken from the reference
/// HyperOS 4 top bar: a sigma-24 blur under a surface tint of about 73 %, both
/// fading completely over an overhang below the bar row.
abstract final class MiuixGradientBarDefaults {
  /// Test-only switch that forces the non-shader fallback path so tests can
  /// assert both progressive rendering paths deterministically.
  @visibleForTesting
  static bool debugForceFallback = false;

  /// Height of the title/actions row, excluding the status bar inset.
  static const double barHeight = 56;

  /// Distance the blur/tint band continues below the bar row while it fades
  /// out, so the band never ends in a hard blurred edge.
  static const double overhang = 24;

  /// Gaussian blur sigma of the band.
  static const double blurSigma = 24;

  /// Surface tint alpha at the top of the band.
  static const double tintAlpha = 0.73;

  /// Fraction of the band that keeps the full blur strength. The rest fades
  /// progressively to sharp.
  static const double blurHold = 0.55;
}

/// Lazily loads the progressive blur shader once for the process.
abstract final class _ProgressiveBlurProgram {
  static Future<ui.FragmentProgram?>? _future;
  static ui.FragmentProgram? _cached;

  static ui.FragmentProgram? get cached => _cached;

  static Future<ui.FragmentProgram?> load() {
    return _future ??= _load();
  }

  static Future<ui.FragmentProgram?> _load() async {
    if (!ui.ImageFilter.isShaderFilterSupported) return null;
    try {
      final program = await ui.FragmentProgram.fromAsset(
        'shaders/progressive_blur.frag',
      );
      _cached = program;
      return program;
    } catch (_) {
      return null;
    }
  }
}

/// The blurred, tinted band painted behind a [MiuixGradientTopBar].
///
/// It fills its parent's bounds (the whole band, from the top of the pane down
/// to [MiuixGradientBarDefaults.overhang] below the bar row). The backdrop is
/// blurred at full strength through the foreground and then by progressively
/// smaller blur bands in the fade tail, ending completely sharp, while the
/// surface tint is painted above it with a matching fade.
///
/// Place it outside the page's backdrop-capture layer so the band samples the
/// page underneath and the floating glass capsule never samples the band.
class MiuixGradientBarBackdrop extends StatelessWidget {
  const MiuixGradientBarBackdrop({
    super.key,
    required this.color,
    this.blurSigma = MiuixGradientBarDefaults.blurSigma,
    this.tintAlpha = MiuixGradientBarDefaults.tintAlpha,
    this.progress = 0,
  });

  /// Surface colour token, usually `MiuixTheme.of(context).colors.surface`.
  final Color color;

  final double blurSigma;

  /// Surface tint alpha at the top of the band.
  final double tintAlpha;

  /// Canonical header collapse progress (0 expanded .. 1 collapsed). Blur
  /// strength, tint opacity and the clipped extent of the band are all
  /// derived from this one value.
  final double progress;

  /// Band stops from top to bottom. The tint alphas mirror the official
  /// `MiuixGlassTopAppBarDefaults.bandBrush` (which tops out at .62), scaled to
  /// [tintAlpha] (.73 by default).
  static const _tintStopRatios = <double>[0, .45, .58, .72, .86, 1];
  static const _tintAlphaFactors = <double>[1, 1, .806, .548, .29, 0];

  /// Warms the progressive blur shader once at startup so the first header
  /// frame does not use the banded fallback.
  static Future<void> preload() async {
    await _ProgressiveBlurProgram.load();
  }

  @override
  Widget build(BuildContext context) {
    final t = progress.clamp(0.0, 1.0).toDouble();
    final scaledBlur = blurSigma * (1.0 - 0.08 * t);
    final scaledTint = tintAlpha * (1.0 - 0.08 * t);
    if (isLiquidGlassStyle &&
        (GlassAccessibilityData.of(context).reduceTransparency ||
            MediaQuery.highContrastOf(context))) {
      // Reduced transparency / high contrast: keep the header readable with a
      // flat, opaque-at-the-top surface band instead of a shader or backdrop
      // blur pass.
      return ClipRect(
        child: DecoratedBox(
          key: const ValueKey('miuix-gradient-bar-flat-fallback'),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const [0, .72, 1],
              colors: [
                color,
                color.withValues(alpha: .94),
                color.withValues(alpha: 0),
              ],
            ),
          ),
        ),
      );
    }
    final tint = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: _tintStopRatios,
          colors: [
            for (final factor in _tintAlphaFactors)
              color.withValues(alpha: scaledTint * factor),
          ],
        ),
      ),
    );
    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          _MiuixProgressiveBlurLayer(
            blurSigma: scaledBlur,
            hold: MiuixGradientBarDefaults.blurHold,
            tint: tint,
          ),
        ],
      ),
    );
  }
}

/// One blurred backdrop. On Impeller this runs a smooth variable-radius
/// Gaussian through two separable shader passes; elsewhere it falls back to
/// clipped bands.
class _MiuixProgressiveBlurLayer extends StatefulWidget {
  const _MiuixProgressiveBlurLayer({
    required this.blurSigma,
    required this.hold,
    required this.tint,
  });

  final double blurSigma;
  final double hold;
  final Widget tint;

  @override
  State<_MiuixProgressiveBlurLayer> createState() =>
      _MiuixProgressiveBlurLayerState();
}

class _MiuixProgressiveBlurLayerState
    extends State<_MiuixProgressiveBlurLayer> {
  ui.FragmentProgram? _program;
  ui.FragmentShader? _horizontal;
  ui.FragmentShader? _vertical;
  bool _loadStarted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MiuixGradientBarDefaults.debugForceFallback) return;
    if (_loadStarted || !ui.ImageFilter.isShaderFilterSupported) return;
    _loadStarted = true;
    final cached = _ProgressiveBlurProgram.cached;
    if (cached != null) {
      _program = cached;
      _horizontal = cached.fragmentShader();
      _vertical = cached.fragmentShader();
      return;
    }
    _ProgressiveBlurProgram.load().then((program) {
      if (!mounted || program == null) return;
      setState(() {
        _program = program;
        _horizontal = program.fragmentShader();
        _vertical = program.fragmentShader();
      });
    });
  }

  @override
  void dispose() {
    _horizontal?.dispose();
    _vertical?.dispose();
    super.dispose();
  }

  void _configure(
    ui.FragmentShader shader, {
    required double dx,
    required double dy,
    required double sigma,
    required Size view,
    required double regionHeight,
    required double hold,
  }) {
    // Floats 0 and 1 (uSize) are written by the engine.
    shader
      ..setFloat(2, dx)
      ..setFloat(3, dy)
      ..setFloat(4, sigma)
      ..setFloat(5, view.width)
      ..setFloat(6, view.height)
      ..setFloat(7, 0.0)
      ..setFloat(8, 0.0)
      ..setFloat(9, 1.0)
      ..setFloat(10, regionHeight)
      ..setFloat(11, hold);
  }

  @override
  Widget build(BuildContext context) {
    final horizontal = _horizontal;
    final vertical = _vertical;
    if (_program == null || horizontal == null || vertical == null) {
      return Stack(
        fit: StackFit.expand,
        children: [
          _MiuixProgressiveBlurFallback(
            blurSigma: widget.blurSigma,
            hold: widget.hold,
          ),
          widget.tint,
        ],
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final view = MediaQuery.sizeOf(context);
        final height = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : view.height;
        final regionHeight = view.height <= 0
            ? 1.0
            : (height / view.height).clamp(0.0, 1.0).toDouble();
        final sigma = widget.blurSigma;
        _configure(
          horizontal,
          dx: 1.0,
          dy: 0.0,
          sigma: sigma,
          view: view,
          regionHeight: regionHeight,
          hold: widget.hold,
        );
        _configure(
          vertical,
          dx: 0.0,
          dy: 1.0,
          sigma: sigma,
          view: view,
          regionHeight: regionHeight,
          hold: widget.hold,
        );
        return Stack(
          fit: StackFit.expand,
          children: [
            BackdropFilter(
              filter: ui.ImageFilter.shader(horizontal),
              child: const SizedBox.expand(),
            ),
            BackdropFilter(
              filter: ui.ImageFilter.shader(vertical),
              child: const SizedBox.expand(),
            ),
            IgnorePointer(child: widget.tint),
          ],
        );
      },
    );
  }
}

/// Single-layer fallback used when custom shader image filters are not
/// available (Skia / web / shader program load failure).
///
/// One [BackdropFilter] filters the whole band and a vertical [ShaderMask]
/// fades its opacity continuously to zero over the fade tail. This avoids the
/// visible 12-step banding of the old stacked fallback while keeping only one
/// backdrop pass per frame. Impeller uses the two-pass separable progressive
/// shader above instead.
class _MiuixProgressiveBlurFallback extends StatelessWidget {
  const _MiuixProgressiveBlurFallback({
    required this.blurSigma,
    required this.hold,
  });

  final double blurSigma;
  final double hold;

  @override
  Widget build(BuildContext context) {
    if (blurSigma <= 0) return const SizedBox.expand();
    return ShaderMask(
      key: const ValueKey('miuix-progressive-blur-fallback-mask'),
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) {
        return LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: const [Colors.white, Colors.white, Colors.transparent],
          stops: [0, hold.clamp(0.0, 1.0), 1],
        ).createShader(bounds);
      },
      child: ClipRect(
        child: BackdropFilter(
          key: const ValueKey('miuix-progressive-blur-fallback'),
          filter: ui.ImageFilter.blur(
            sigmaX: blurSigma,
            sigmaY: blurSigma,
            tileMode: ui.TileMode.mirror,
          ),
          child: const SizedBox.expand(),
        ),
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
    this.overhang = MiuixGradientBarDefaults.overhang,
    this.progress = 0,
    this.showBackdrop = true,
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

  /// Extra blur/tint height after [extent]. Zero makes the band stop cleanly
  /// at the foreground edge (used above floating filter pills so the overlay
  /// never covers them).
  final double overhang;

  /// Canonical rolling-header progress driving blur and tint intensity in
  /// lockstep with [extent].
  final double progress;

  /// Whether this widget paints the blurred/tinted backdrop itself.
  ///
  /// Pages with a floating capsule row host the full backdrop behind that row
  /// inside [MiuixCollapsingHeaderBar], so this overlay only contributes the
  /// foreground title/actions and avoids covering the capsules.
  final bool showBackdrop;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: topInset + extent + overhang,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        // The blur/tint band shrinks as the page collapses, while the
        // foreground window ([childHeight]) stays tall enough for the rolling
        // title. Never clip that foreground to the shorter backdrop.
        clipBehavior: Clip.none,
        children: [
          if (showBackdrop)
            IgnorePointer(
              child: MiuixGradientBarBackdrop(color: color, progress: progress),
            ),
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
