import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:venera/components/liquid_glass/liquid_glass_helpers.dart';
import 'package:venera/components/liquid_glass/liquid_glass_quality_policy.dart';
import 'package:venera/components/liquid_glass/miuix_liquid_glass_surface.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';

export 'package:venera/components/liquid_glass/liquid_glass_helpers.dart';

/// Color tokens for the Miuix / HyperOS style reader chrome.
///
/// The glass surfaces are real [BackdropFilter] layers drawn on top of the
/// reading content, so they blur the actual page underneath.
class ReaderGlassPalette {
  const ReaderGlassPalette({
    required this.dark,
    required this.controlGradient,
    required this.panelGradient,
    required this.selectedGradient,
    required this.selectedForeground,
    required this.border,
    required this.foreground,
    required this.secondary,
    required this.accent,
    required this.shadow,
    required this.topScrim,
  });

  final bool dark;
  final List<Color> controlGradient;
  final List<Color> panelGradient;
  final List<Color> selectedGradient;
  final Color selectedForeground;
  final Color border;
  final Color foreground;
  final Color secondary;
  final Color accent;
  final Color shadow;
  final Color topScrim;

  static ReaderGlassPalette of(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final tokens = Theme.of(context).extension<MiuixTokens>();
    final accent = scheme.primary;
    final border = dark
        ? Colors.white.withValues(alpha: 0.20)
        : const Color(0xFF1C1C1E).withValues(alpha: 0.13);
    final shadow =
        tokens?.glassShadow ??
        Colors.black.withValues(alpha: dark ? 0.42 : 0.13);
    final foreground = scheme.onSurface;
    return ReaderGlassPalette(
      dark: dark,
      controlGradient: dark
          ? const [Color(0xBD2A2C31), Color(0x94141518)]
          : [
              Colors.white.withValues(alpha: 0.82),
              const Color(0xFFEDF1F8).withValues(alpha: 0.62),
            ],
      panelGradient: dark
          ? const [Color(0xD61F2126), Color(0xB3111214)]
          : [
              Colors.white.withValues(alpha: 0.80),
              const Color(0xFFE9EDF5).withValues(alpha: 0.68),
            ],
      selectedGradient: dark
          ? [
              Color.alphaBlend(
                accent.withValues(alpha: 0.48),
                const Color(0xFF2A2C31),
              ).withValues(alpha: 0.86),
              Color.alphaBlend(
                accent.withValues(alpha: 0.32),
                const Color(0xFF141518),
              ).withValues(alpha: 0.74),
            ]
          : [
              Color.alphaBlend(
                accent.withValues(alpha: 0.24),
                Colors.white,
              ).withValues(alpha: 0.86),
              Color.alphaBlend(
                accent.withValues(alpha: 0.16),
                const Color(0xFFEDF1F8),
              ).withValues(alpha: 0.72),
            ],
      selectedForeground: dark
          ? Color.lerp(accent, Colors.white, 0.35)!
          : accent,
      border: border,
      foreground: foreground,
      secondary: scheme.onSurfaceVariant,
      accent: accent,
      shadow: shadow,
      topScrim: dark
          ? Colors.black.withValues(alpha: 0.50)
          : scheme.surface.withValues(alpha: 0.60),
    );
  }

  double get labelOpacity => dark ? 0.86 : 0.78;
}

/// Button style for an existing [IconButton] that turns it into a transparent
/// 44dp glyph living on top of a [ReaderGlassIconButtonFrame].
ButtonStyle readerGlassIconButtonStyle(
  BuildContext context, {
  required Color foreground,
}) {
  return ButtonStyle(
    fixedSize: const WidgetStatePropertyAll(Size(44, 44)),
    minimumSize: const WidgetStatePropertyAll(Size(44, 44)),
    padding: const WidgetStatePropertyAll(EdgeInsets.zero),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
    foregroundColor: WidgetStatePropertyAll(foreground),
    iconSize: const WidgetStatePropertyAll(22),
    shape: const WidgetStatePropertyAll(CircleBorder()),
    overlayColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.pressed)) {
        return ReaderGlassPalette.of(
          context,
        ).foreground.withValues(alpha: 0.10);
      }
      return Colors.transparent;
    }),
  );
}

/// Rounded rectangle glass surface: soft shadow, rounded clip, backdrop blur,
/// translucent gradient fill and a thin highlight border.
class ReaderGlassSurface extends StatelessWidget {
  const ReaderGlassSurface({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(999)),
    this.padding = EdgeInsets.zero,
    this.blur = 24,
    this.selected = false,
    this.shadow = true,
    this.width,
    this.height,
    this.glassRole,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry padding;
  final double blur;
  final bool selected;
  final bool shadow;
  final double? width;
  final double? height;

  /// When set on Liquid Glass, this surface itself becomes the single
  /// refractive glass layer for [glassRole]. Only use this on a container
  /// whose interactive children are either siblings (not nested inside it) or
  /// inherit a solid surface style; the bottom menu panel keeps the matte
  /// branch so its glass circle buttons never nest refraction inside
  /// refraction.
  final LiquidGlassRole? glassRole;

  @override
  Widget build(BuildContext context) {
    final palette = ReaderGlassPalette.of(context);
    if (isLiquidGlassStyle) {
      // Matte, lightly translucent surface: stacking heavy BackdropFilter blur
      // under Liquid Glass sliders/buttons hurts touch responsiveness and
      // flattens nested glass controls.
      final scheme = Theme.of(context).colorScheme;
      final fill = selected
          ? Color.alphaBlend(
              palette.accent.withValues(alpha: 0.20),
              scheme.surface,
            ).withValues(alpha: 0.94)
          : scheme.surface.withValues(alpha: 0.92);
      final Widget body = Padding(padding: padding, child: child);
      final Widget box = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          color: fill,
          border: Border.all(color: palette.border, width: 1),
        ),
        child: body,
      );
      final Widget clipped = ClipRRect(borderRadius: borderRadius, child: box);
      final Widget matte = !shadow
          ? SizedBox(width: width, height: height, child: clipped)
          : SizedBox(
              width: width,
              height: height,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: borderRadius,
                  boxShadow: [
                    BoxShadow(
                      color: palette.shadow,
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                      spreadRadius: -4,
                    ),
                  ],
                ),
                child: clipped,
              ),
            );
      final role = glassRole;
      if (role == null) return matte;
      return MiuixLiquidGlassSurface(
        role: role,
        radius: borderRadius.topLeft.x,
        width: width,
        height: height,
        padding: padding,
        blurSigma: blur.clamp(8.0, 24.0),
        tint: selected
            ? Color.alphaBlend(
                palette.accent.withValues(alpha: 0.18),
                scheme.surface,
              )
            : scheme.surface,
        solidFallback: (context) => matte,
        child: child,
      );
    }
    final gradient = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: selected ? palette.selectedGradient : palette.controlGradient,
    );
    final Widget shape = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        gradient: gradient,
        border: Border.all(color: palette.border, width: 1),
      ),
      child: Padding(padding: padding, child: child),
    );
    final Widget blurred = blur > 0
        ? BackdropFilter(
            filter: ui.ImageFilter.blur(
              sigmaX: blur,
              sigmaY: blur,
              tileMode: TileMode.mirror,
            ),
            child: shape,
          )
        : shape;
    final Widget clipped = ClipRRect(
      borderRadius: borderRadius,
      child: blurred,
    );
    if (!shadow) {
      return SizedBox(width: width, height: height, child: clipped);
    }
    return SizedBox(
      width: width,
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          boxShadow: [
            BoxShadow(
              color: palette.shadow,
              blurRadius: 18,
              offset: const Offset(0, 6),
              spreadRadius: -4,
            ),
          ],
        ),
        child: clipped,
      ),
    );
  }
}

/// Slight top-edge gloss painted over the glass gradient.
class _GlassGloss extends StatelessWidget {
  const _GlassGloss({required this.borderRadius});

  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    final palette = ReaderGlassPalette.of(context);
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0.0, 0.35, 1.0],
            colors: [
              Colors.white.withValues(alpha: palette.dark ? 0.16 : 0.50),
              Colors.white.withValues(alpha: 0.0),
              Colors.white.withValues(alpha: 0.0),
            ],
          ),
        ),
      ),
    );
  }
}

/// 44dp circular glass button with icon, tooltip and full semantics.
class ReaderGlassCircleButton extends StatelessWidget {
  const ReaderGlassCircleButton({
    super.key,
    required this.icon,
    this.onPressed,
    this.onLongPress,
    this.tooltip,
    this.tooltipTriggerMode = TooltipTriggerMode.longPress,
    this.selected = false,
    this.size = 44,
    this.iconSize = 22,
    this.color,
    this.semanticLabel,
    this.blur = 14,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;
  final String? tooltip;
  final TooltipTriggerMode tooltipTriggerMode;
  final bool selected;
  final double size;
  final double iconSize;
  final Color? color;
  final String? semanticLabel;
  final double blur;

  @override
  Widget build(BuildContext context) {
    final palette = ReaderGlassPalette.of(context);
    final foreground =
        color ?? (selected ? palette.selectedForeground : palette.foreground);
    final label = semanticLabel ?? tooltip;
    if (isLiquidGlassStyle) {
      Widget button = GlassIconButton(
        icon: Icon(icon, size: iconSize, color: foreground),
        onPressed: onPressed,
        size: size,
        iconSize: iconSize,
        iconColor: foreground,
        tintColor: selected ? palette.accent.withValues(alpha: 0.24) : null,
        quality: liquidGlassControlQuality(context),
        semanticLabel: label,
      );
      if (onLongPress != null) {
        button = GestureDetector(
          onLongPress: onLongPress,
          behavior: HitTestBehavior.translucent,
          child: button,
        );
      }
      final Widget circle = Semantics(
        button: true,
        enabled: onPressed != null || onLongPress != null,
        selected: selected,
        label: label,
        onTap: onPressed,
        onLongPress: onLongPress,
        excludeSemantics: true,
        child: SizedBox(width: size, height: size, child: button),
      );
      if (tooltip == null) return circle;
      return Tooltip(
        message: tooltip!,
        triggerMode: tooltipTriggerMode,
        child: circle,
      );
    }
    final radius = BorderRadius.circular(size / 2);
    final Widget circle = Semantics(
      button: true,
      enabled: onPressed != null || onLongPress != null,
      selected: selected,
      label: label,
      onTap: onPressed,
      onLongPress: onLongPress,
      excludeSemantics: true,
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ReaderGlassSurface(
              borderRadius: radius,
              blur: blur,
              selected: selected,
              padding: EdgeInsets.zero,
              child: const SizedBox.shrink(),
            ),
            const _GlassGloss(
              borderRadius: BorderRadius.all(Radius.circular(999)),
            ),
            Material(
              type: MaterialType.transparency,
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onPressed,
                onLongPress: onLongPress,
                customBorder: const CircleBorder(),
                child: Center(
                  child: Icon(icon, size: iconSize, color: foreground),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (tooltip == null) return circle;
    return Tooltip(
      message: tooltip!,
      triggerMode: tooltipTriggerMode,
      child: circle,
    );
  }
}

/// Glass circle frame that wraps an existing button (e.g. an [IconButton]
/// inside a `MenuAnchor`) without changing its gestures or semantics.
class ReaderGlassIconButtonFrame extends StatelessWidget {
  const ReaderGlassIconButtonFrame({
    super.key,
    required this.child,
    this.selected = false,
    this.size = 44,
    this.blur = 0,
  });

  final Widget child;
  final bool selected;
  final double size;
  final double blur;

  @override
  Widget build(BuildContext context) {
    final glassSurface = ReaderGlassSurface(
      borderRadius: BorderRadius.circular(size / 2),
      blur: isLiquidGlassStyle ? 0 : blur,
      selected: selected,
      padding: EdgeInsets.zero,
      child: const SizedBox.shrink(),
    );
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          glassSurface,
          if (!isLiquidGlassStyle)
            const _GlassGloss(
              borderRadius: BorderRadius.all(Radius.circular(999)),
            ),
          Center(child: child),
        ],
      ),
    );
  }
}

/// Short label drawn under a circular glass action in the bottom panel.
class ReaderGlassActionLabel extends StatelessWidget {
  const ReaderGlassActionLabel({
    super.key,
    required this.label,
    required this.child,
    this.labelWidth = 72,
  });

  final String label;
  final Widget child;
  final double labelWidth;

  @override
  Widget build(BuildContext context) {
    final palette = ReaderGlassPalette.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        child,
        const SizedBox(height: 4),
        SizedBox(
          width: labelWidth,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 10.5,
              height: 1.2,
              fontWeight: FontWeight.w500,
              color: palette.foreground.withValues(alpha: palette.labelOpacity),
            ),
          ),
        ),
      ],
    );
  }
}

/// Progressive blur + tint at the top of the reader. The blur fades out
/// towards the reading content, like HyperOS' status bar scrim.
class ReaderGlassTopFade extends StatelessWidget {
  const ReaderGlassTopFade({super.key, this.blur = 24});

  final double blur;

  @override
  Widget build(BuildContext context) {
    final palette = ReaderGlassPalette.of(context);
    final reduceTransparency =
        GlassAccessibilityData.of(context).reduceTransparency ||
        MediaQuery.highContrastOf(context);
    // Liquid Glass and reduced-transparency modes never mount a raw backdrop
    // blur here; the scrim gradient alone carries readability.
    final useBackdropBlur = !isLiquidGlassStyle && !reduceTransparency;
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (useBackdropBlur)
            ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (bounds) => const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.white, Colors.white, Colors.transparent],
                stops: [0.0, 0.45, 1.0],
              ).createShader(bounds),
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(
                  sigmaX: blur,
                  sigmaY: blur,
                  tileMode: TileMode.mirror,
                ),
                child: const ColoredBox(color: Color(0x01000000)),
              ),
            ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  palette.topScrim,
                  palette.topScrim.withValues(alpha: palette.topScrim.a * 0.55),
                  palette.topScrim.withValues(alpha: 0),
                ],
                stops: const [0.0, 0.55, 1.0],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
