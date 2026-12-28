part of 'components.dart';

/// Color tokens shared by the app-wide Miuix / HyperOS liquid-glass controls.
///
/// The palette follows [MiuixTokens] when the theme was built through
/// [MiuixTheme.apply] and gracefully derives the same neutral glass look from
/// the ambient [ColorScheme] for plain [MaterialApp]s (for example in tests).
@immutable
class AppGlassColors {
  const AppGlassColors({
    required this.dark,
    required this.foreground,
    required this.secondary,
    required this.accent,
    required this.controlGradient,
    required this.selectedGradient,
    required this.selectedForeground,
    required this.border,
    required this.selectedBorder,
    required this.highlight,
    required this.shadow,
    required this.menuTint,
    required this.menuBorder,
    required this.menuShadow,
    required this.chipSelectedBackground,
    required this.chipSelectedForeground,
    required this.chipSelectedBorder,
  });

  factory AppGlassColors.of(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = MiuixTokens.of(context);
    final dark = tokens.isDark;

    final tint = tokens.glassTint;
    final tintStrong = tokens.glassTintStrong;
    final primary = scheme.primary;

    final controlGradient = dark
        ? [tint.withValues(alpha: 0.78), tintStrong.withValues(alpha: 0.68)]
        : [tint.withValues(alpha: 0.86), tintStrong.withValues(alpha: 0.70)];
    final selectedGradient = dark
        ? [
            Color.alphaBlend(
              primary.withValues(alpha: 0.44),
              tint,
            ).withValues(alpha: 0.90),
            Color.alphaBlend(
              primary.withValues(alpha: 0.30),
              tintStrong,
            ).withValues(alpha: 0.84),
          ]
        : [
            Color.alphaBlend(
              primary.withValues(alpha: 0.24),
              Colors.white,
            ).withValues(alpha: 0.90),
            Color.alphaBlend(
              primary.withValues(alpha: 0.16),
              tintStrong,
            ).withValues(alpha: 0.84),
          ];
    final border = dark
        ? Colors.white.withValues(alpha: 0.20)
        : Colors.white.withValues(alpha: 0.72);
    final selectedBorder = Color.alphaBlend(
      primary.withValues(alpha: 0.55),
      Colors.white.withValues(alpha: dark ? 0.22 : 0.70),
    );

    return AppGlassColors(
      dark: dark,
      foreground: scheme.onSurface,
      secondary: scheme.onSurfaceVariant,
      accent: primary,
      controlGradient: controlGradient,
      selectedGradient: selectedGradient,
      selectedForeground: scheme.onPrimaryContainer,
      border: border,
      selectedBorder: selectedBorder,
      highlight: Colors.white.withValues(alpha: dark ? 0.15 : 0.55),
      shadow: tokens.glassShadow,
      menuTint: dark
          ? const Color(0xFF1C1C1E).withValues(alpha: 0.92)
          : Colors.white.withValues(alpha: 0.82),
      menuBorder: dark
          ? Colors.white.withValues(alpha: 0.22)
          : Colors.white.withValues(alpha: 0.78),
      menuShadow: Colors.black.withValues(alpha: dark ? 0.46 : 0.16),
      // HyperOS uses a neutral, high-contrast selected chip in both modes:
      // white glass with a dark charcoal pill in light mode, and a light
      // silver pill with near-black text on dark backgrounds. Using the theme
      // accent here made the selected chip look Material rather than Miuix.
      chipSelectedBackground: dark
          ? const Color(0xFFE5E5E5)
          : const Color(0xFF1C1C1E),
      chipSelectedForeground: dark ? const Color(0xFF1B1B1D) : Colors.white,
      chipSelectedBorder: dark
          ? Colors.white.withValues(alpha: 0.30)
          : Colors.white.withValues(alpha: 0.10),
    );
  }

  /// Whether the ambient theme is dark.
  final bool dark;

  /// Primary text / icon color on glass.
  final Color foreground;

  /// Secondary text / icon color on glass.
  final Color secondary;

  /// Accent color (the theme primary).
  final Color accent;

  /// Top-left to bottom-right fill for an unselected glass surface.
  final List<Color> controlGradient;

  /// Top-left to bottom-right fill for a selected glass surface.
  final List<Color> selectedGradient;

  /// Foreground that stays readable on [selectedGradient].
  final Color selectedForeground;

  /// 1px highlight border for unselected glass.
  final Color border;

  /// 1px accent-tinted border for selected glass.
  final Color selectedBorder;

  /// Top-edge highlight painted over the glass fill.
  final Color highlight;

  /// Soft drop shadow below glass surfaces.
  final Color shadow;

  /// Opaque-ish tint used by the glass menu panel so text stays legible
  /// over busy content.
  final Color menuTint;

  /// Highlight border for the glass menu panel.
  final Color menuBorder;

  /// Drop shadow for the glass menu panel.
  final Color menuShadow;

  /// Opaque chip fill when selected: a dark pill on light, a light pill on dark.
  final Color chipSelectedBackground;

  /// Contrasting chip text when selected.
  final Color chipSelectedForeground;

  /// Subtle rim of a selected chip.
  final Color chipSelectedBorder;
}

/// Blends [tint] over every base glass color while preserving the tint's
/// alpha, then returns the two-stop gradient.
List<Color> _tintGlassGradient(List<Color> base, Color tint) {
  final tintAlpha = tint.a;
  Color blend(Color color) => Color.alphaBlend(
    tint.withValues(alpha: 1),
    color.withValues(alpha: 1),
  ).withValues(alpha: tintAlpha);
  return [blend(base.first), blend(base.last)];
}

/// Rounded liquid-glass surface shared by app pages and their top bars.
///
/// It draws a real [BackdropFilter] blur, a translucent top-left to
/// bottom-right gradient fill, a subtle top highlight and a 1px rim, all
/// clipped to [borderRadius] (or [radius]). The optional drop shadow is drawn
/// outside the clip so it remains soft.
class AppGlassSurface extends StatelessWidget {
  const AppGlassSurface({
    super.key,
    required this.child,
    this.borderRadius,
    this.radius = 24,
    this.padding,
    this.blur = 18,
    this.selected = false,
    this.shadow,
    this.width,
    this.height,
    this.transform,
    this.tint,
    this.borderColor,
    this.alignment,
    this.showHighlight = true,
  });

  final Widget child;

  /// Overrides [radius].
  final BorderRadius? borderRadius;

  /// Corner radius used when [borderRadius] is null.
  final double radius;

  final EdgeInsetsGeometry? padding;

  /// Blur strength passed to [ui.ImageFilter.blur].
  final double blur;

  final bool selected;

  /// Overrides the default soft drop shadow.
  final BoxShadow? shadow;

  final double? width;
  final double? height;
  final Matrix4? transform;

  /// Overrides the glass fill with a translucent (or opaque) tint.
  final Color? tint;

  /// Overrides the 1px rim color.
  final Color? borderColor;

  /// Optional alignment of [child] inside the surface; useful when [width] or
  /// [height] is specified.
  final AlignmentGeometry? alignment;

  final bool showHighlight;

  @override
  Widget build(BuildContext context) {
    final colors = AppGlassColors.of(context);
    final resolvedRadius = borderRadius ?? BorderRadius.circular(radius);
    final baseGradient = selected
        ? colors.selectedGradient
        : colors.controlGradient;
    final fillGradient = tint == null
        ? baseGradient
        : _tintGlassGradient(baseGradient, tint!);
    final rimColor =
        borderColor ?? (selected ? colors.selectedBorder : colors.border);
    final gloss = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      stops: const [0.0, 0.42, 1.0],
      colors: [
        colors.highlight,
        colors.highlight.withValues(alpha: 0),
        Colors.transparent,
      ],
    );

    Widget content = Padding(padding: padding ?? EdgeInsets.zero, child: child);
    if (alignment != null) {
      content = Align(alignment: alignment!, child: content);
    }

    final surface = Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: resolvedRadius,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: fillGradient,
              ),
            ),
          ),
        ),
        if (showHighlight)
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: resolvedRadius,
                  gradient: gloss,
                ),
              ),
            ),
          ),
        content,
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: resolvedRadius,
                border: Border.all(color: rimColor, width: 1),
              ),
            ),
          ),
        ),
      ],
    );

    final clipped = ClipRRect(
      borderRadius: resolvedRadius,
      clipBehavior: Clip.antiAlias,
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(
          sigmaX: blur,
          sigmaY: blur,
          tileMode: TileMode.mirror,
        ),
        child: surface,
      ),
    );

    Widget result = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: resolvedRadius,
        boxShadow: [
          shadow ??
              BoxShadow(
                color: colors.shadow,
                blurRadius: 20,
                offset: const Offset(0, 8),
                spreadRadius: -6,
              ),
        ],
      ),
      child: clipped,
    );
    if (transform != null) {
      result = Transform(transform: transform!, child: result);
    }
    return SizedBox(width: width, height: height, child: result);
  }
}

/// Circular glass action button for toolbars and page headers.
///
/// Uses a transparent [Material] + [InkWell] clipped to a circle so ripples,
/// hover and focus feedback follow the theme, while [AppGlassSurface] supplies
/// the blur, gradient fill and shadow.
class AppGlassCircleButton extends StatelessWidget {
  const AppGlassCircleButton({
    super.key,
    required this.icon,
    this.onPressed,
    this.onLongPress,
    this.tooltip,
    this.semanticLabel,
    this.selected = false,
    this.size = 42,
    this.iconSize = 21,
    this.iconColor,
    this.selectedColor,
    this.blur = 14,
    this.enabled = true,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;
  final String? tooltip;
  final String? semanticLabel;
  final bool selected;

  /// Diameter of the button. Defaults to 42 logical pixels for toolbars.
  final double size;
  final double iconSize;

  /// Icon color when unselected (also wins when selected if explicitly set).
  final Color? iconColor;

  /// Overrides the selected-state container tint.
  final Color? selectedColor;
  final double blur;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colors = AppGlassColors.of(context);
    final interactive = enabled && (onPressed != null || onLongPress != null);
    final foreground = !enabled
        ? colors.foreground.withValues(alpha: 0.38)
        : selected
        ? (iconColor ?? colors.selectedForeground)
        : (iconColor ?? colors.foreground);
    final radius = BorderRadius.circular(size / 2);
    final label = semanticLabel ?? tooltip;

    final Widget circle = Semantics(
      button: true,
      enabled: interactive,
      selected: selected,
      label: label,
      onTap: interactive ? onPressed : null,
      onLongPress: interactive ? onLongPress : null,
      excludeSemantics: true,
      child: SizedBox(
        width: size,
        height: size,
        child: AppGlassSurface(
          borderRadius: radius,
          blur: blur,
          selected: selected,
          tint: selected ? selectedColor : null,
          padding: EdgeInsets.zero,
          child: Material(
            type: MaterialType.transparency,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: interactive ? onPressed : null,
              onLongPress: interactive ? onLongPress : null,
              customBorder: const CircleBorder(),
              overlayColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.pressed)) {
                  return foreground.withValues(alpha: 0.12);
                }
                if (states.contains(WidgetState.focused)) {
                  return foreground.withValues(alpha: 0.10);
                }
                if (states.contains(WidgetState.hovered)) {
                  return foreground.withValues(alpha: 0.07);
                }
                return null;
              }),
              child: Center(
                child: Icon(icon, size: iconSize, color: foreground),
              ),
            ),
          ),
        ),
      ),
    );

    if (tooltip == null) return circle;
    return Tooltip(message: tooltip!, child: circle);
  }
}

/// Pill-shaped glass filter chip.
///
/// Unselected chips are frosted glass with an outline. Selected chips are
/// opaque with contrasting text: a dark chip with white text on light themes,
/// and a light chip with dark text on dark themes.
class AppGlassChip extends StatelessWidget {
  const AppGlassChip({
    super.key,
    required this.label,
    this.selected = false,
    this.onTap,
    this.leadingIcon,
    this.trailing,
    this.padding = const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
    this.height,
    this.blur = 16,
    this.textStyle,
    this.selectedColor,
    this.selectedTextColor,
    this.semanticLabel,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? leadingIcon;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  /// Minimum pill height; the pill grows when text scaling requires it.
  final double? height;
  final double blur;
  final TextStyle? textStyle;

  /// Overrides the selected chip background.
  final Color? selectedColor;

  /// Overrides the selected chip text color.
  final Color? selectedTextColor;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final colors = AppGlassColors.of(context);
    final radius = BorderRadius.circular(999);
    final background = selected
        ? (selectedColor ?? colors.chipSelectedBackground)
        : null;
    final foreground = selected
        ? (selectedTextColor ?? colors.chipSelectedForeground)
        : (textStyle?.color ?? colors.foreground);
    final effectiveTextStyle = TextStyle(
      fontSize: 14,
      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
      height: 1.2,
    ).merge(textStyle).copyWith(color: foreground);

    return Semantics(
      button: true,
      enabled: onTap != null,
      selected: selected,
      label: semanticLabel ?? label,
      onTap: onTap,
      excludeSemantics: true,
      child: AppGlassSurface(
        borderRadius: radius,
        blur: blur,
        selected: selected,
        tint: background,
        borderColor: selected
            ? (selectedColor != null && selectedColor!.a >= 1
                  ? Colors.transparent
                  : colors.chipSelectedBorder)
            : null,
        padding: EdgeInsets.zero,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            customBorder: const StadiumBorder(),
            overlayColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.pressed)) {
                return foreground.withValues(alpha: 0.12);
              }
              if (states.contains(WidgetState.focused)) {
                return foreground.withValues(alpha: 0.10);
              }
              if (states.contains(WidgetState.hovered)) {
                return foreground.withValues(alpha: 0.06);
              }
              return null;
            }),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: height ?? 38),
              child: Padding(
                padding: padding,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (leadingIcon != null) ...[
                      Icon(leadingIcon, size: 16, color: foreground),
                      const SizedBox(width: 6),
                    ],
                    Flexible(
                      fit: FlexFit.loose,
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: effectiveTextStyle,
                      ),
                    ),
                    if (trailing != null) ...[
                      const SizedBox(width: 6),
                      trailing!,
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One entry of a glass menu created with [showAppGlassMenu].
@immutable
class AppGlassMenuItem<T> {
  const AppGlassMenuItem({
    required this.value,
    required this.label,
    this.icon,
    this.foregroundColor,
    this.trailing,
    this.enabled = true,
  });

  final T value;
  final String label;
  final IconData? icon;
  final Color? foregroundColor;
  final Widget? trailing;
  final bool enabled;
}

/// Shared visual metrics of the compact, phone-sized glass menus.
///
/// Every "more" menu of the app (favorites, reader, comic details and any
/// menu opened through `showMenuX` on the Miuix style) uses these values so
/// that the panel never covers most of the screen again: it is at most about
/// 240dp wide and a bit over half of the usable height, while rows stay
/// comfortable for touch and large text.
abstract final class AppGlassMenuMetrics {
  const AppGlassMenuMetrics._();

  /// Maximum panel width in logical pixels.
  static const double maxWidth = 240;

  /// Panel width as a fraction of the usable width, applied when the usable
  /// width is below [maxWidth] / [widthFactor].
  static const double widthFactor = 0.74;

  /// Fraction of the usable height the panel may occupy before scrolling.
  static const double heightFactor = 0.56;

  static const double rowMinHeight = 44;
  static const double horizontalPadding = 16;
  static const double verticalPadding = 9;
  static const double iconWidth = 24;
  static const double iconSize = 19;
  static const double iconGap = 10;
  static const double labelFontSize = 14.5;
  static const double subtitleFontSize = 11.5;
  static const double radius = 24;
  static const double blur = 24;
  static const double panelVerticalPadding = 5;
  static const double inset = 12;
  static const Duration transitionDuration = Duration(milliseconds: 180);
}

double _compactGlassMenuWidth(double usableWidth) => math.min(
  AppGlassMenuMetrics.maxWidth,
  usableWidth * AppGlassMenuMetrics.widthFactor,
);

double _compactGlassMenuMaxHeight(double usableHeight) =>
    usableHeight * AppGlassMenuMetrics.heightFactor;

/// A single compact row used by every glass menu (generic value menus and
/// [MenuEntry] action menus alike).
class _CompactGlassMenuRow extends StatelessWidget {
  const _CompactGlassMenuRow({
    required this.label,
    this.icon,
    this.subtitle,
    this.foreground,
    this.trailing,
    this.onTap,
    this.enabled = true,
    this.selected = false,
  });

  final String label;
  final IconData? icon;
  final String? subtitle;
  final Color? foreground;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool enabled;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final colors = AppGlassColors.of(context);
    final base = foreground ?? colors.foreground;
    final labelColor = enabled ? base : base.withValues(alpha: 0.38);
    final subtitleColor = colors.secondary.withValues(
      alpha: enabled ? 0.86 : 0.38,
    );

    final row = ConstrainedBox(
      constraints: const BoxConstraints(
        minHeight: AppGlassMenuMetrics.rowMinHeight,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppGlassMenuMetrics.horizontalPadding,
          vertical: AppGlassMenuMetrics.verticalPadding,
        ),
        child: Row(
          children: [
            if (icon != null) ...[
              SizedBox(
                width: AppGlassMenuMetrics.iconWidth,
                child: Icon(
                  icon,
                  size: AppGlassMenuMetrics.iconSize,
                  color: labelColor,
                ),
              ),
              const SizedBox(width: AppGlassMenuMetrics.iconGap),
            ],
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: AppGlassMenuMetrics.labelFontSize,
                      height: 1.25,
                      fontWeight: FontWeight.w500,
                      color: labelColor,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 1),
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: AppGlassMenuMetrics.subtitleFontSize,
                        height: 1.3,
                        fontWeight: FontWeight.w400,
                        color: subtitleColor,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 10),
              IconTheme(
                data: IconThemeData(size: 18, color: labelColor),
                child: trailing!,
              ),
            ],
          ],
        ),
      ),
    );
    return Semantics(
      button: true,
      enabled: enabled,
      selected: selected,
      child: InkWell(
        onTap: enabled ? onTap : null,
        overlayColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.pressed)) {
            return base.withValues(alpha: 0.12);
          }
          if (states.contains(WidgetState.focused)) {
            return base.withValues(alpha: 0.10);
          }
          if (states.contains(WidgetState.hovered)) {
            return base.withValues(alpha: 0.07);
          }
          return null;
        }),
        child: row,
      ),
    );
  }
}

Widget _compactGlassMenuDivider(AppGlassColors colors) => Divider(
  height: 9,
  thickness: 0.5,
  indent: 12,
  endIndent: 12,
  color: colors.foreground.withValues(alpha: 0.12),
);

Widget _compactGlassMenuSectionLabel(BuildContext context, String text) {
  final colors = AppGlassColors.of(context);
  return Padding(
    padding: const EdgeInsets.fromLTRB(16, 7, 16, 2),
    child: Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 11.5,
        height: 1.2,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.2,
        color: colors.secondary.withValues(alpha: 0.8),
      ),
    ),
  );
}

/// Opens a rounded liquid-glass menu panel anchored inside the safe area.
///
/// The panel is sized to `min(240, 74% of usable width)` unless [width] is
/// given, and to at most 56% of the usable height unless [maxHeight] is
/// given. Rows are 44dp high with 14.5sp labels so long menus scroll inside
/// a compact panel. Tapping an entry completes the returned future with its
/// value; tapping the barrier or pressing back completes it with null.
Future<T?> showAppGlassMenu<T>({
  required BuildContext context,
  required List<AppGlassMenuItem<T>> items,
  Offset? anchorOffset,
  Alignment alignment = Alignment.topRight,
  double? width,
  double? maxHeight,
  String? semanticLabel,
}) {
  if (items.isEmpty) return Future<T?>.value();
  final theme = Theme.of(context);
  final dark = theme.brightness == Brightness.dark;
  final barrierLabel = MaterialLocalizations.of(
    context,
  ).modalBarrierDismissLabel;

  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: barrierLabel,
    barrierColor: Colors.black.withValues(alpha: dark ? 0.34 : 0.16),
    transitionDuration: AppGlassMenuMetrics.transitionDuration,
    pageBuilder: (dialogContext, animation, secondaryAnimation) {
      return _CompactGlassMenuPanel(
        alignment: alignment,
        anchorOffset: anchorOffset ?? Offset.zero,
        width: width,
        maxHeight: maxHeight,
        semanticLabel: semanticLabel,
        rowsBuilder: (rowContext, colors) => [
          for (final item in items)
            _CompactGlassMenuRow(
              label: item.label,
              icon: item.icon,
              foreground: item.foregroundColor,
              trailing: item.trailing,
              enabled: item.enabled,
              onTap: item.enabled
                  ? () => Navigator.of(rowContext).pop(item.value)
                  : null,
            ),
        ],
      );
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
          alignment: alignment,
          child: child,
        ),
      );
    },
  );
}

/// Opens a compact glass panel that renders [MenuEntry] items.
///
/// This is the Miuix counterpart of the phone bottom-sheet menu in
/// `showMenuX`: it keeps the entry semantics (icon, label, subtitle,
/// primary/quick prominence, grouping, selection marks, danger color and the
/// optional header with [title], [subtitle] and [leading]) while fitting a
/// phone-sized panel anchored at the trigger. Long lists scroll. The returned
/// future completes after the tapped entry's callback has run.
Future<void> showAppGlassActionMenu({
  required BuildContext context,
  required List<MenuEntry> entries,
  String? title,
  String? subtitle,
  Widget? leading,
  String? semanticLabel,
  Offset? anchorOffset,
  Alignment alignment = Alignment.topRight,
}) async {
  if (entries.isEmpty) return;
  final theme = Theme.of(context);
  final dark = theme.brightness == Brightness.dark;
  final barrierLabel = MaterialLocalizations.of(
    context,
  ).modalBarrierDismissLabel;

  final selected = await showGeneralDialog<MenuEntry>(
    context: context,
    barrierDismissible: true,
    barrierLabel: barrierLabel,
    barrierColor: Colors.black.withValues(alpha: dark ? 0.34 : 0.16),
    transitionDuration: AppGlassMenuMetrics.transitionDuration,
    pageBuilder: (dialogContext, animation, secondaryAnimation) {
      return _CompactGlassActionMenuPanel(
        entries: entries,
        title: title,
        subtitle: subtitle,
        leading: leading,
        semanticLabel: semanticLabel,
        alignment: alignment,
        anchorOffset: anchorOffset ?? Offset.zero,
      );
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
          alignment: alignment,
          child: child,
        ),
      );
    },
  );
  selected?.onClick();
}

class _CompactGlassActionMenuPanel extends StatelessWidget {
  const _CompactGlassActionMenuPanel({
    required this.entries,
    required this.title,
    required this.subtitle,
    required this.leading,
    required this.semanticLabel,
    required this.alignment,
    required this.anchorOffset,
  });

  final List<MenuEntry> entries;
  final String? title;
  final String? subtitle;
  final Widget? leading;
  final String? semanticLabel;
  final Alignment alignment;
  final Offset anchorOffset;

  @override
  Widget build(BuildContext context) {
    return _CompactGlassMenuPanel(
      alignment: alignment,
      anchorOffset: anchorOffset,
      width: null,
      maxHeight: null,
      semanticLabel: semanticLabel ?? title ?? 'Actions'.tl,
      rowsBuilder: _buildRows,
    );
  }

  List<Widget> _buildRows(BuildContext context, AppGlassColors colors) {
    final error = Theme.of(context).colorScheme.error;

    MenuEntry? primary;
    for (final entry in entries) {
      if (entry.role == MenuEntryRole.primary && !entry.destructive) {
        primary = entry;
        break;
      }
    }
    final quick = <MenuEntry>[];
    for (final entry in entries) {
      if (quick.length >= 3) break;
      if (entry.role == MenuEntryRole.quick &&
          !entry.destructive &&
          entry != primary) {
        quick.add(entry);
      }
    }
    final claimed = <MenuEntry>{if (primary != null) primary, ...quick};
    final remaining = entries.where((e) => !claimed.contains(e)).toList();
    final plain = remaining
        .where(
          (e) =>
              !e.destructive &&
              e.group == null &&
              e.action != MenuAction.select,
        )
        .toList();
    claimed.addAll(plain);
    final destructive = remaining.where((e) => e.destructive).toList();

    Widget rowFor(MenuEntry entry) {
      final color =
          entry.color ??
          (entry.destructive
              ? error
              : (entry.isSelected ? colors.accent : null));
      Widget? trailing;
      if (entry.isSelected && !entry.destructive) {
        trailing = Icon(
          Icons.check_rounded,
          size: 18,
          color: entry.color ?? colors.accent,
        );
      } else if (entry.action == MenuAction.details) {
        trailing = Icon(
          Icons.chevron_right_rounded,
          size: 18,
          color: colors.secondary,
        );
      }
      return _CompactGlassMenuRow(
        label: entry.text,
        subtitle: entry.subtitle,
        icon: entry.icon,
        foreground: color,
        trailing: trailing,
        selected: entry.isSelected,
        onTap: () => Navigator.of(context).pop(entry),
      );
    }

    final children = <Widget>[];
    final hasHeader = title != null || subtitle != null || leading != null;
    if (hasHeader) {
      children.add(_buildHeader(context, colors));
    }
    if (primary != null) {
      if (children.isNotEmpty) children.add(_compactGlassMenuDivider(colors));
      children.add(rowFor(primary));
    }
    if (quick.isNotEmpty) {
      if (children.isNotEmpty) children.add(_compactGlassMenuDivider(colors));
      for (final entry in quick) {
        children.add(rowFor(entry));
      }
    }
    if (plain.isNotEmpty) {
      if (children.isNotEmpty) children.add(_compactGlassMenuDivider(colors));
      for (final entry in plain) {
        children.add(rowFor(entry));
      }
    }
    for (final group in const [
      MenuGroup.organize,
      MenuGroup.export,
      MenuGroup.source,
      MenuGroup.more,
    ]) {
      final items = remaining
          .where(
            (e) =>
                !e.destructive &&
                !claimed.contains(e) &&
                (e.group == group ||
                    (group == MenuGroup.organize &&
                        e.action == MenuAction.select)),
          )
          .toList();
      if (items.isEmpty) continue;
      claimed.addAll(items);
      if (children.isNotEmpty) children.add(_compactGlassMenuDivider(colors));
      // "More" entries stay separated without a redundant "More" caption
      // inside an already compact overflow menu.
      if (group != MenuGroup.more) {
        children.add(_compactGlassMenuSectionLabel(context, group.label));
      }
      for (final entry in items) {
        children.add(rowFor(entry));
      }
    }
    if (destructive.isNotEmpty) {
      if (children.isNotEmpty) children.add(_compactGlassMenuDivider(colors));
      for (final entry in destructive) {
        children.add(rowFor(entry));
      }
    }
    return children;
  }

  Widget _buildHeader(BuildContext context, AppGlassColors colors) {
    final hasTitle = title != null && title!.isNotEmpty;
    final hasSubtitle = subtitle != null && subtitle!.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 12, 6),
      child: Row(
        children: [
          if (leading != null) ...[
            SizedBox(width: 36, height: 48, child: leading),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (hasTitle)
                  Text(
                    title!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: AppGlassMenuMetrics.labelFontSize,
                      height: 1.25,
                      fontWeight: FontWeight.w600,
                      color: colors.foreground,
                    ),
                  ),
                if (hasSubtitle) ...[
                  if (hasTitle) const SizedBox(height: 1),
                  Text(
                    subtitle!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: AppGlassMenuMetrics.subtitleFontSize,
                      height: 1.3,
                      color: colors.secondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactGlassMenuPanel extends StatefulWidget {
  const _CompactGlassMenuPanel({
    required this.alignment,
    required this.anchorOffset,
    required this.width,
    required this.maxHeight,
    required this.semanticLabel,
    required this.rowsBuilder,
  });

  final Alignment alignment;
  final Offset anchorOffset;
  final double? width;
  final double? maxHeight;
  final String? semanticLabel;
  final List<Widget> Function(BuildContext context, AppGlassColors colors)
  rowsBuilder;

  @override
  State<_CompactGlassMenuPanel> createState() => _CompactGlassMenuPanelState();
}

class _CompactGlassMenuPanelState extends State<_CompactGlassMenuPanel> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppGlassColors.of(context);
    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final usableWidth = constraints.maxWidth;
          final usableHeight = constraints.maxHeight;
          final preferredWidth =
              widget.width ?? _compactGlassMenuWidth(usableWidth);
          final panelWidth = preferredWidth
              .clamp(
                0.0,
                math.max(0.0, usableWidth - AppGlassMenuMetrics.inset * 2),
              )
              .toDouble();
          final panelMaxHeight =
              (widget.maxHeight ?? _compactGlassMenuMaxHeight(usableHeight))
                  .clamp(
                    0.0,
                    math.max(0.0, usableHeight - AppGlassMenuMetrics.inset * 2),
                  )
                  .toDouble();

          return CustomSingleChildLayout(
            delegate: _AppGlassMenuLayoutDelegate(
              alignment: widget.alignment,
              offset: widget.anchorOffset,
              inset: AppGlassMenuMetrics.inset,
            ),
            child: SizedBox(
              width: panelWidth,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: panelMaxHeight),
                child: AppGlassSurface(
                  radius: AppGlassMenuMetrics.radius,
                  blur: AppGlassMenuMetrics.blur,
                  padding: const EdgeInsets.symmetric(
                    vertical: AppGlassMenuMetrics.panelVerticalPadding,
                  ),
                  tint: colors.menuTint,
                  borderColor: colors.menuBorder,
                  shadow: BoxShadow(
                    color: colors.menuShadow,
                    blurRadius: 24,
                    offset: const Offset(0, 10),
                    spreadRadius: -6,
                  ),
                  child: Semantics(
                    container: true,
                    explicitChildNodes: true,
                    label: widget.semanticLabel,
                    child: Material(
                      type: MaterialType.transparency,
                      child: Scrollbar(
                        controller: _scrollController,
                        child: SingleChildScrollView(
                          controller: _scrollController,
                          primary: false,
                          physics: const ClampingScrollPhysics(),
                          padding: EdgeInsets.zero,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: widget.rowsBuilder(context, colors),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _AppGlassMenuLayoutDelegate extends SingleChildLayoutDelegate {
  const _AppGlassMenuLayoutDelegate({
    required this.alignment,
    required this.offset,
    required this.inset,
  });

  final Alignment alignment;
  final Offset offset;
  final double inset;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    return BoxConstraints(
      maxWidth: math.max(0.0, constraints.maxWidth - inset * 2),
      maxHeight: math.max(0.0, constraints.maxHeight - inset * 2),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final alignedX = (alignment.x + 1) / 2 * (size.width - childSize.width);
    final alignedY = (alignment.y + 1) / 2 * (size.height - childSize.height);
    final maxX = math.max(inset, size.width - childSize.width - inset);
    final maxY = math.max(inset, size.height - childSize.height - inset);
    final dx = (alignedX + offset.dx).clamp(inset, maxX).toDouble();
    final dy = (alignedY + offset.dy).clamp(inset, maxY).toDouble();
    return Offset(dx, dy);
  }

  @override
  bool shouldRelayout(_AppGlassMenuLayoutDelegate oldDelegate) {
    return alignment != oldDelegate.alignment ||
        offset != oldDelegate.offset ||
        inset != oldDelegate.inset;
  }
}
