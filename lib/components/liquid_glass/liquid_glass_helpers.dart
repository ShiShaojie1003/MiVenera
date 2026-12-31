import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';

export 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

/// Shared Liquid Glass (`AppSystemStyle.liquidGlass`) styling decisions.
///
/// Contract agreed with the project owner:
/// * Liquid Glass is a standalone third [AppSystemStyle] (Material and Miuix
///   remain selectable fallbacks).
/// * Grouped cards are matte/solid (`surfaceStyle: GlassSurfaceStyle.solid`)
///   and the controls inside them are glass — never glass cards containing
///   glass switches/sliders (the package blocks nested refraction otherwise).
/// * Visual baseline is iOS 27 (`GlassStyle.ios27`) presets.

/// Card surface style used for grouped containers holding glass controls.
const GlassSurfaceStyle kLiquidGlassCardSurfaceStyle =
    GlassSurfaceStyle.solid;

/// Default [GlassQuality] for interactive controls and bars.
///
/// `GlassQuality.standard` uses the single-pass `lightweight_glass.frag` shader
/// which runs on both Impeller and Skia (unlike `premium`, which is Impeller-only
/// and meant for static high-end chrome). Falls back to `minimal`
/// (`BackdropFilter` blur) on devices without runtime shader support or when
/// accessibility asks for reduced effects.
GlassQuality liquidGlassControlQuality(BuildContext context) {
  final media = MediaQuery.maybeOf(context);
  if (!ui.ImageFilter.isShaderFilterSupported ||
      (media?.highContrast ?? false) ||
      (media?.disableAnimations ?? false)) {
    return GlassQuality.minimal;
  }
  return GlassQuality.standard;
}

/// iOS 27 baseline theme data bridged to MiVenera's brightness.
///
/// The variant `quality` is `GlassQuality.standard` so widgets that do not pass
/// an explicit `quality:` do not silently default to heavy `premium` shaders.
GlassThemeData buildLiquidGlassThemeData() {
  return GlassThemeData(
    style: GlassStyle.ios27,
    light: const GlassThemeVariant(
      settings: GlassThemeSettings.ios27Light,
      quality: GlassQuality.standard,
    ),
    dark: const GlassThemeVariant(
      settings: GlassThemeSettings.ios27Dark,
      quality: GlassQuality.standard,
    ),
  );
}

/// Whether the current build should render `liquid_glass_widgets` controls.
bool useLiquidGlassControls(BuildContext context) => isLiquidGlassStyle;
