import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

/// Fidelity tier requested from the liquid glass renderer.
///
/// MiVenera layers one more tier ([solid]) on top of the package's
/// `GlassQuality` enum:
///
/// * [premium] – multi-pass shader glass for static focal chrome.
/// * [standard] – single-pass lightweight shader glass.
/// * [minimal] – shader-free frosted blur (`BackdropFilter` + saturation).
/// * [solid] – no glass at all; the caller paints its opaque/solid surface.
///
/// The mapping to the package enum lives in [LiquidGlassQualityPolicy.toGlassQuality]
/// so the rest of the app never has to depend on the package directly.
enum LiquidGlassTier { premium, standard, minimal, solid }

/// Where a glass surface sits in the UI.
///
/// The quality policy treats chrome ([topBar], [sideRail], [bottomBar],
/// [searchBar], [popup], [floatingAction]) differently from content rendered
/// inside scrolling lists or the comic reader: content surfaces never get the
/// premium shaders and collapse to solid while the list is scrolling.
enum LiquidGlassRole {
  topBar,
  sideRail,
  bottomBar,
  searchBar,
  popup,
  floatingAction,
  listItem,
  readerSurface,
  gridItem,
}

/// Inputs used to resolve a [LiquidGlassTier].
///
/// Everything here is plain data so the decision can be unit tested without a
/// widget tree. [fromContext] reads the current [MediaQuery], platform and
/// display from the live app.
@immutable
class LiquidGlassEnvironment {
  const LiquidGlassEnvironment({
    required this.platform,
    required this.shaderSupported,
    this.impeller = false,
    this.refreshRate = 60.0,
    this.scrolling = false,
    this.animating = false,
    this.reduceTransparency = false,
    this.reduceMotion = false,
    this.highContrast = false,
  });

  /// Resolves the current environment from [context].
  factory LiquidGlassEnvironment.fromContext(
    BuildContext context, {
    bool scrolling = false,
    bool animating = false,
    bool reduceTransparency = false,
  }) {
    final media = MediaQuery.maybeOf(context);
    final highContrast = media?.highContrast ?? false;
    final disableAnimations =
        media?.disableAnimations ??
        WidgetsBinding
            .instance
            .platformDispatcher
            .accessibilityFeatures
            .disableAnimations;
    final refreshRate =
        WidgetsBinding
            .instance
            .platformDispatcher
            .implicitView
            ?.display
            .refreshRate ??
        60.0;
    return LiquidGlassEnvironment(
      platform: defaultTargetPlatform,
      shaderSupported: ui.ImageFilter.isShaderFilterSupported,
      impeller: _isImpeller,
      refreshRate: refreshRate.isFinite && refreshRate > 0 ? refreshRate : 60.0,
      scrolling: scrolling,
      animating: animating,
      reduceTransparency: reduceTransparency || highContrast,
      reduceMotion: disableAnimations,
      highContrast: highContrast,
    );
  }

  final TargetPlatform platform;

  /// Whether custom fragment shaders are available (`ImageFilter.isShaderFilterSupported`).
  final bool shaderSupported;

  /// Whether the Impeller renderer is in use (only meaningful when [shaderSupported]).
  final bool impeller;

  /// Display refresh rate in Hz.
  final double refreshRate;

  /// True while a list/scrollable that owns the surface is being dragged.
  final bool scrolling;

  /// True while the surface itself is morphing (for example the search pill).
  final bool animating;

  /// System or app-level "Reduce Transparency".
  final bool reduceTransparency;

  /// System or app-level "Reduce Motion".
  final bool reduceMotion;

  /// System high-contrast flag.
  final bool highContrast;

  bool get isApple =>
      platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;

  bool get isDesktop =>
      platform == TargetPlatform.windows ||
      platform == TargetPlatform.linux ||
      platform == TargetPlatform.macOS;

  bool get isHighRefreshRate => refreshRate >= 90.0;
}

/// Whether the platform is expected to use Impeller shaders.
///
/// Kept private: it is only a hint for the premium selection heuristic, never
/// a hard requirement — [LiquidGlassEnvironment.shaderSupported] is the gate.
bool get _isImpeller =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.android);

/// Decides which [LiquidGlassTier] a surface should request.
///
/// The rules follow the MiVenera integration prompt:
///
/// 1. Reduce Transparency / high contrast always degrades to [solid].
/// 2. Without shader support, chrome falls back to [minimal] (plain blur) and
///    content falls back to [solid].
/// 3. Content roles ([listItem], [readerSurface], [gridItem]) never request
///    premium; they are [solid] while scrolling and [minimal] at rest.
/// 4. Chrome roles pick [premium] only when the device and frame state allow
///    it: shader-capable, not actively scrolling or morphing, and either an
///    Apple device or a high-refresh-rate display. Everything else is
///    [standard].
abstract final class LiquidGlassQualityPolicy {
  const LiquidGlassQualityPolicy._();

  /// Roles that sit above content and may use the full glass pipeline.
  static const Set<LiquidGlassRole> chromeRoles = {
    LiquidGlassRole.topBar,
    LiquidGlassRole.sideRail,
    LiquidGlassRole.bottomBar,
    LiquidGlassRole.searchBar,
    LiquidGlassRole.popup,
    LiquidGlassRole.floatingAction,
  };

  /// Roles rendered inside scrolling content or the reader.
  static const Set<LiquidGlassRole> contentRoles = {
    LiquidGlassRole.listItem,
    LiquidGlassRole.readerSurface,
    LiquidGlassRole.gridItem,
  };

  static bool isChrome(LiquidGlassRole role) => chromeRoles.contains(role);

  /// Resolves the tier for [role] in [env].
  static LiquidGlassTier resolve({
    required LiquidGlassRole role,
    required LiquidGlassEnvironment env,
  }) {
    if (env.reduceTransparency || env.highContrast) {
      return LiquidGlassTier.solid;
    }

    final chrome = isChrome(role);
    if (!env.shaderSupported) {
      return chrome ? LiquidGlassTier.minimal : LiquidGlassTier.solid;
    }

    if (!chrome) {
      // Content: never premium. A moving list is always solid so scrolling
      // never pays for a blur pass.
      return env.scrolling ? LiquidGlassTier.solid : LiquidGlassTier.minimal;
    }

    // Chrome: premium is reserved for a settled, idle surface on hardware
    // that can comfortably afford the multi-pass shader.
    if (env.scrolling || env.animating) {
      return LiquidGlassTier.standard;
    }
    // `GlassQuality.premium` is the multi-pass Impeller renderer. High refresh
    // rate alone is not enough on Skia-backed Windows/Linux/Web surfaces; keep
    // those on the package's portable single-pass standard shader.
    final premiumCapable =
        env.impeller && (env.isApple || env.isHighRefreshRate);
    return premiumCapable ? LiquidGlassTier.premium : LiquidGlassTier.standard;
  }

  /// Maps a tier to the package quality enum, or `null` for [LiquidGlassTier.solid]
  /// (the caller must paint its own solid surface instead of a glass widget).
  static GlassQuality? toGlassQuality(LiquidGlassTier tier) {
    switch (tier) {
      case LiquidGlassTier.premium:
        return GlassQuality.premium;
      case LiquidGlassTier.standard:
        return GlassQuality.standard;
      case LiquidGlassTier.minimal:
        return GlassQuality.minimal;
      case LiquidGlassTier.solid:
        return null;
    }
  }

  /// Whether [tier] uses the custom fragment shader pipeline.
  static bool usesShader(LiquidGlassTier tier) =>
      tier == LiquidGlassTier.premium || tier == LiquidGlassTier.standard;

  /// Blur strength in the package's `LiquidGlassSettings.blur` units.
  ///
  /// MiVenera's own glass uses `ImageFilter.blur` sigmas around 14–24; the
  /// package's blur is a smaller scalar. Mapping keeps the visual weight while
  /// staying inside the package's tested range.
  static double packageBlur(double sigma) => (sigma * 0.35).clamp(0.0, 20.0);
}
