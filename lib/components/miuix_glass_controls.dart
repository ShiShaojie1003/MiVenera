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
      // Selected pills follow the user's chosen theme color: a solid primary
      // fill with its contrast-safe `onPrimary` content color. Material's
      // light/dark tonal primary (plus its generated onPrimary) keeps the
      // pill readable in both modes while tinting every capsule consistently
      // with the active color setting. The rim is a lighter primary tint so
      // it stays in the same hue family instead of introducing a neutral edge.
      chipSelectedBackground: primary,
      chipSelectedForeground: scheme.onPrimary,
      chipSelectedBorder: Color.alphaBlend(
        Colors.white.withValues(alpha: dark ? 0.30 : 0.22),
        primary,
      ),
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

  /// Solid chip fill when selected, derived from the theme primary so capsules
  /// follow the user's accent color in both light and dark themes.
  final Color chipSelectedBackground;

  /// Contrasting chip text when selected (`onPrimary` of the active theme).
  final Color chipSelectedForeground;

  /// Subtle accent-tinted rim of a selected chip.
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

    // A zero-blur surface only needs its translucent gradient fill and rim.
    // Keeping BackdropFilter would still capture and resample the backdrop
    // every frame, which is especially costly for a long row of source pills.
    final clipped = ClipRRect(
      borderRadius: resolvedRadius,
      clipBehavior: Clip.antiAlias,
      child: blur > 0
          ? BackdropFilter(
              filter: ui.ImageFilter.blur(
                sigmaX: blur,
                sigmaY: blur,
                tileMode: TileMode.mirror,
              ),
              child: surface,
            )
          : surface,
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

/// Single glass surface shared by every stage of the global search morph and
/// by every [AppSearchField].
///
/// The toolbar's circular search action, the pull-down preview pill, the Hero
/// flight shuttle, the search page's persistent text field and embedded page
/// search fields all render this widget, so height, corner radius, glass tint,
/// rim, blur radius, icon size, content padding, hint text and semantics stay
/// identical across the whole transition. [progress] is the morph value: 0 is
/// the 42dp action circle, 1 is the expanded pill.
///
/// When [child] is provided (the search field row) it is rendered as the pill
/// content for `progress >= 0.5`; below that the search glyph is painted
/// instead, which keeps the flight from ghosting two surfaces at once.
///
/// MaterialDesign falls back to a flat filled Material pill. Liquid Glass
/// falls back to the flat [AppGlassSurface] when the quality policy degrades
/// the surface or an ancestor (`InheritedGlassSurfaceStyle`) requires a solid
/// platter with no nested refraction.
class MiuixSearchHeroSurface extends StatelessWidget {
  const MiuixSearchHeroSurface({
    super.key,
    required this.progress,
    this.child,
    this.onTap,
    this.tooltip,
    this.width,
    this.height = heightDefault,
    this.radius,
    this.blur = blurDefault,
    this.enabled = true,
    this.padding,
    this.pullGeometry,
  });

  /// Diameter of the collapsed action circle and height of the expanded pill.
  static const double heightDefault = 42.0;

  /// Corner radius of both stages (a stadium for the 42dp height).
  static const double radiusDefault = 21.0;

  /// Search glyph size used while collapsed / morphing.
  static const double iconSize = 21.0;

  /// Blur strength of the glass backdrop.
  static const double blurDefault = 14.0;

  /// Horizontal padding of the text field inside the expanded pill.
  static const EdgeInsets expandedPadding = EdgeInsets.symmetric(
    horizontal: 16,
  );

  /// Morph progress, 0 (round action) to 1 (expanded field).
  final double progress;

  /// Optional field content. Null renders the glyph + hint morph content.
  final Widget? child;

  final VoidCallback? onTap;

  final String? tooltip;

  /// Optional fixed width; when null the surface fills its constraints.
  final double? width;

  final double height;

  /// Corner radius; defaults to half the height so every search pill is a
  /// stadium at any height (42dp toolbar action, 40dp app-bar title field,
  /// 52dp page field).
  final double? radius;

  final double blur;

  final bool enabled;

  /// Overrides the content padding of an expanded surface.
  final EdgeInsetsGeometry? padding;

  /// Optional geometry from the top-pull gesture. When present, the surface
  /// reads blur, tint and corner values from this same snapshot instead of
  /// deriving a second set of values from [progress].
  final MiuixSearchPullGeometry? pullGeometry;

  @override
  Widget build(BuildContext context) {
    final p = progress.clamp(0.0, 1.0).toDouble();
    final geometry = pullGeometry;
    final backgroundProgress = geometry?.backgroundTintProgress ?? p;
    final blurProgress = geometry?.backgroundBlurProgress ?? p;
    final colors = AppGlassColors.of(context);
    final interactive = enabled && onTap != null;
    final effectiveRadius = geometry?.cornerRadius ?? radius ?? height / 2;
    final hintOpacity = ((p - 0.2) / 0.35).clamp(0.0, 1.0).toDouble();
    final iconPad = 10.5 + ((p - 0.0) * 5.5);
    final icon = Icon(
      Icons.search,
      size: iconSize,
      color: colors.foreground.withValues(alpha: enabled ? 1.0 : 0.38),
    );

    Widget content;
    EdgeInsetsGeometry effectivePadding;
    if (child != null) {
      // Keep the real field mounted for the whole morph instead of replacing
      // a glyph/hint at progress 0.5. There is therefore only one search
      // icon, one text style and one clear button, and no swap frame that
      // could flash or ghost two surfaces.
      content = child!;
      effectivePadding = padding ?? expandedPadding;
    } else {
      effectivePadding = EdgeInsets.only(left: iconPad, right: 8);
      content = Row(
        children: [
          icon,
          if (hintOpacity > 0.0) ...[
            const SizedBox(width: 10),
            Expanded(
              child: ClipRect(
                child: Opacity(
                  opacity: hintOpacity,
                  child: Text(
                    'Search'.tl,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.clip,
                    style: _searchFieldTextStyle(
                      context,
                      color: colors.secondary,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      );
    }

    Widget contentBox = Align(
      alignment: Alignment.centerLeft,
      child: Padding(padding: effectivePadding, child: content),
    );
    if (interactive && child == null) {
      // The ripple fills the whole glass surface so a tap anywhere on the
      // circular action is accepted, not only on the glyph.
      contentBox = InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        overlayColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.pressed)) {
            return colors.foreground.withValues(alpha: 0.12);
          }
          if (states.contains(WidgetState.focused)) {
            return colors.foreground.withValues(alpha: 0.10);
          }
          if (states.contains(WidgetState.hovered)) {
            return colors.foreground.withValues(alpha: 0.07);
          }
          return null;
        }),
        child: contentBox,
      );
    }
    // A light/dark wash grows with the shared pull progress. It is painted
    // inside the surface (same clip) so the expanded field visibly settles
    // into a white (light) or black (dark) frosted pill without a second
    // full-screen BackdropFilter. Use the Miuix dark token so this follows the
    // app appearance rather than only the Material brightness.
    final washColor = colors.dark ? Colors.black : Colors.white;
    final washProgress = MiuixSearchEasing.easeOut(
      backgroundProgress.clamp(0.0, 1.0).toDouble(),
    );
    final washAlpha = 0.62 * washProgress;
    final Widget body = Material(
      type: MaterialType.transparency,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (washAlpha > 0.001)
            IgnorePointer(
              key: const ValueKey('miuix-search-background-wash'),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: washColor.withValues(alpha: washAlpha),
                  borderRadius: BorderRadius.circular(effectiveRadius),
                ),
              ),
            ),
          contentBox,
        ],
      ),
    );

    final Widget surfaceBody;
    if (!isMiuixStyle) {
      // MaterialDesign keeps its flat filled pill fallback.
      surfaceBody = Material(
        color: Theme.of(context).colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(effectiveRadius),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(width: width, height: height, child: body),
      );
    } else if (isLiquidGlassStyle &&
        InheritedGlassSurfaceStyle.maybeOf(context) !=
            GlassSurfaceStyle.solid) {
      surfaceBody = MiuixLiquidGlassSurface(
        role: LiquidGlassRole.searchBar,
        width: width,
        height: height,
        radius: effectiveRadius,
        blurSigma: blur * (0.35 + 0.65 * blurProgress.clamp(0.0, 1.0)),
        animating: p > 0.001 && p < 0.999,
        // The solid/reduced-transparency fallback must stay truly flat:
        // AppGlassSurface only skips its BackdropFilter when blur is zero.
        solidFallback: (context) => AppGlassSurface(
          width: width,
          height: height,
          radius: effectiveRadius,
          blur: 0,
          padding: EdgeInsets.zero,
          child: body,
        ),
        child: body,
      );
    } else {
      // Miuix glass pill, and the flat fallback for a Liquid Glass surface
      // scoped to a solid platter (for example inside a glass app bar) or
      // degraded by the quality policy.
      surfaceBody = AppGlassSurface(
        width: width,
        height: height,
        radius: effectiveRadius,
        blur: isLiquidGlassStyle
            ? 0
            : blur * (0.35 + 0.65 * blurProgress.clamp(0.0, 1.0)),
        padding: EdgeInsets.zero,
        child: body,
      );
    }
    Widget surface = Semantics(
      button: onTap != null,
      enabled: interactive,
      label: tooltip,
      onTap: interactive ? onTap : null,
      excludeSemantics: onTap != null,
      child: surfaceBody,
    );
    if (tooltip != null) {
      surface = Tooltip(message: tooltip!, child: surface);
    }
    return surface;
  }
}

/// Shared text metrics of every search field and the morph preview hint.
TextStyle _searchFieldTextStyle(BuildContext context, {required Color color}) {
  return (Theme.of(context).textTheme.bodyLarge ?? const TextStyle()).copyWith(
    color: color,
    fontSize: 16,
    fontWeight: FontWeight.w400,
    height: 1.2,
  );
}

/// Circular glass action button for toolbars and page headers.
///
/// Uses a transparent [Material] + [InkWell] clipped to a circle so ripples,
/// hover and focus feedback follow the theme, while [AppGlassSurface] supplies
/// the blur, gradient fill and shadow.
///
/// A press first shrinks the circle to [AppGlassMenuMetrics.pressScale] and
/// only then invokes [onPressed], so an opened glass menu grows out of the
/// already pressed button. A quick tap still plays the full shrink (about
/// [AppGlassMenuMetrics.pressShrinkDuration]) before the callback fires; once
/// the shrink has finished, a held press invokes the callback on release.
/// [onLongPress] cancels the pending tap and fires directly. When
/// [MediaQuery.disableAnimationsOf] is true the scale is skipped and
/// [onPressed] fires immediately. Disabled buttons ignore presses.
class AppGlassCircleButton extends StatefulWidget {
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

  /// Key of the [ScaleTransition] that shrinks the circle while pressed.
  static const ValueKey<String> pressScaleKey = ValueKey(
    'appGlassCirclePressScale',
  );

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
  State<AppGlassCircleButton> createState() => _AppGlassCircleButtonState();
}

class _AppGlassCircleButtonState extends State<AppGlassCircleButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppGlassMenuMetrics.pressShrinkDuration,
    reverseDuration: AppGlassMenuMetrics.pressRestoreDuration,
  );
  late final Animation<double> _scale =
      Tween<double>(begin: 1.0, end: AppGlassMenuMetrics.pressScale).animate(
        CurvedAnimation(
          parent: _controller,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        ),
      );

  /// A tap was released while the shrink was still playing; the pending
  /// [AppGlassCircleButton.onPressed] fires when the controller completes.
  bool _tapPending = false;

  /// Pointers currently held down on the button. Raw pointer events start the
  /// press feedback immediately instead of waiting for the tap recognizer's
  /// press deadline, so a held press starts shrinking under the finger.
  final Set<int> _activePointers = <int>{};

  bool get _interactive =>
      widget.enabled &&
      (widget.onPressed != null || widget.onLongPress != null);

  bool get _reduceMotion => MediaQuery.disableAnimationsOf(context);

  @override
  void initState() {
    super.initState();
    _controller.addStatusListener(_handleAnimationStatus);
  }

  @override
  void didUpdateWidget(covariant AppGlassCircleButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_interactive) {
      _tapPending = false;
      _activePointers.clear();
      _restore();
    }
  }

  @override
  void dispose() {
    _tapPending = false;
    _activePointers.clear();
    _controller.removeStatusListener(_handleAnimationStatus);
    _controller.dispose();
    super.dispose();
  }

  /// Starts restoring the circle unless a restore is already running.
  void _restore() {
    if (_controller.status == AnimationStatus.reverse) {
      return;
    }
    if (_controller.value <= 0) {
      // A long press or drag can be decided in the same frame the press began,
      // before the shrink ticker has advanced. Stop it so it cannot start
      // shrinking after the gesture was already cancelled.
      if (_controller.isAnimating) _controller.stop(canceled: false);
      return;
    }
    _controller.reverse();
  }

  void _handleAnimationStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || !_tapPending) return;
    _tapPending = false;
    _restore();
    widget.onPressed?.call();
  }

  void _handlePointerDown(PointerDownEvent event) {
    if (!_interactive || _reduceMotion) return;
    _activePointers.add(event.pointer);
    if (_activePointers.length != 1) return;
    // Continue from the current value when a new press lands during the
    // restore, so repeated taps never jump back to full size.
    _controller.forward();
  }

  void _handlePointerUp(PointerUpEvent event) {
    _activePointers.remove(event.pointer);
    // The tap recognizer decides the outcome of a release: a tap either starts
    // the pending callback or fires it immediately, while a drag/long press
    // calls [_handleTapCancel]/[_handleLongPress] which restore the circle.
  }

  void _handlePointerCancel(PointerCancelEvent event) {
    _activePointers.remove(event.pointer);
    _tapPending = false;
    _restore();
  }

  void _handleTap() {
    if (!_interactive) return;
    if (_reduceMotion) {
      widget.onPressed?.call();
      return;
    }
    _tapPending = true;
    if (_controller.status == AnimationStatus.completed) {
      // The finger was held long enough that the circle is already fully
      // pressed; release opens the menu without any extra delay.
      _tapPending = false;
      _restore();
      widget.onPressed?.call();
    } else if (!_controller.isAnimating) {
      // Keyboard and focus activation invoke onTap without a pointer-down
      // event, so the shrink has not been started yet.
      _controller.forward();
    }
  }

  void _handleTapCancel() {
    _tapPending = false;
    _restore();
  }

  void _handleLongPress() {
    _tapPending = false;
    _restore();
    widget.onLongPress?.call();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppGlassColors.of(context);
    final interactive = _interactive;
    final foreground = !widget.enabled
        ? colors.foreground.withValues(alpha: 0.38)
        : widget.selected
        ? (widget.iconColor ?? colors.selectedForeground)
        : (widget.iconColor ?? colors.foreground);
    final radius = BorderRadius.circular(widget.size / 2);
    final label = widget.semanticLabel ?? widget.tooltip;

    if (isLiquidGlassStyle) {
      Widget glassButton = GlassIconButton(
        icon: Icon(widget.icon),
        onPressed: interactive ? (widget.onPressed ?? () {}) : null,
        size: widget.size,
        iconSize: widget.iconSize,
        iconColor: foreground,
        shape: GlassIconButtonShape.circle,
        tintColor: widget.selected
            ? (widget.selectedColor ?? colors.accent.withValues(alpha: 0.28))
            : null,
        quality: liquidGlassControlQuality(context),
        semanticLabel: label,
      );
      if (widget.onLongPress != null) {
        glassButton = GestureDetector(
          behavior: HitTestBehavior.translucent,
          onLongPress: interactive ? widget.onLongPress : null,
          child: glassButton,
        );
      }
      Widget result = Semantics(
        button: true,
        enabled: interactive,
        selected: widget.selected,
        label: label,
        onTap: interactive ? widget.onPressed : null,
        onLongPress: interactive ? widget.onLongPress : null,
        excludeSemantics: true,
        child: SizedBox(
          width: widget.size,
          height: widget.size,
          child: glassButton,
        ),
      );
      if (widget.tooltip != null) {
        result = Tooltip(message: widget.tooltip!, child: result);
      }
      return result;
    }

    final Widget circle = Semantics(
      button: true,
      enabled: interactive,
      selected: widget.selected,
      label: label,
      // Assistive technology activates the action directly; the shrink is
      // purely a touch/pointer affordance.
      onTap: interactive ? widget.onPressed : null,
      onLongPress: interactive ? widget.onLongPress : null,
      excludeSemantics: true,
      child: ScaleTransition(
        key: AppGlassCircleButton.pressScaleKey,
        scale: _scale,
        alignment: Alignment.center,
        child: SizedBox(
          width: widget.size,
          height: widget.size,
          child: AppGlassSurface(
            borderRadius: radius,
            blur: widget.blur,
            selected: widget.selected,
            tint: widget.selected ? widget.selectedColor : null,
            padding: EdgeInsets.zero,
            child: Material(
              type: MaterialType.transparency,
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: interactive ? _handlePointerDown : null,
                onPointerUp: interactive ? _handlePointerUp : null,
                onPointerCancel: interactive ? _handlePointerCancel : null,
                child: InkWell(
                  onTap: interactive ? _handleTap : null,
                  onTapCancel: interactive ? _handleTapCancel : null,
                  onLongPress: interactive ? _handleLongPress : null,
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
                    child: Icon(
                      widget.icon,
                      size: widget.iconSize,
                      color: foreground,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    if (widget.tooltip == null) return circle;
    return Tooltip(message: widget.tooltip!, child: circle);
  }
}

/// Pill-shaped glass filter chip.
///
/// Unselected chips are frosted glass with an outline. Selected chips are
/// filled with the theme primary and use its contrasting `onPrimary` content
/// color, so capsules follow the user's selected theme color in both light
/// and dark themes.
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

    if (isLiquidGlassStyle) {
      final chipForeground = selected
          ? (selectedTextColor ??
                (selectedColor != null
                    ? (selectedColor!.computeLuminance() > 0.55
                          ? const Color(0xFF101010)
                          : Colors.white)
                    : colors.chipSelectedForeground))
          : foreground;
      // Chips are filter/toggle controls used in scrolling bars and list
      // headers, so they stay shader-free under the package's solid policy.
      // GlassToggle.button is not a drop-in match: it changes semantics from
      // a selected button to a toggled/radio control, adds haptics and a
      // 44pt minimum target, and reports onChanged instead of onTap.
      return GlassButton.custom(
        onTap: onTap ?? () {},
        enabled: onTap != null,
        isSelected: selected,
        label: semanticLabel ?? label,
        height: null,
        shape: const LiquidRoundedSuperellipse(borderRadius: 1000),
        style: selected ? GlassButtonStyle.prominent : GlassButtonStyle.filled,
        surfaceStyle: GlassSurfaceStyle.solid,
        tintColor: selected
            ? (selectedColor ?? colors.chipSelectedBackground)
            : null,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: height ?? 38),
          child: Padding(
            padding: padding,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (leadingIcon != null) ...[
                  Icon(leadingIcon, size: 16, color: chipForeground),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  fit: FlexFit.loose,
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: effectiveTextStyle.copyWith(color: chipForeground),
                  ),
                ),
                if (trailing != null) ...[const SizedBox(width: 6), trailing!],
              ],
            ),
          ),
        ),
      );
    }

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
    this.selected = false,
    this.enabled = true,
    this.instantDismiss = false,
  });

  final T value;
  final String label;
  final IconData? icon;
  final Color? foregroundColor;
  final Widget? trailing;
  final bool selected;
  final bool enabled;

  /// Removes the menu route without the collapse-back-to-trigger morph.
  ///
  /// Used when the chosen entry immediately pushes another page so the new
  /// page slides in over the current one without a retracting button first.
  final bool instantDismiss;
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

  /// Time the panel takes to grow from the trigger rectangle into the full
  /// list (and to collapse back into the trigger when closed).
  static const Duration transitionDuration = Duration(milliseconds: 320);

  /// Scale of a circular trigger while it is held pressed. The trigger
  /// returns to 1.0 right after it opens the menu.
  static const double pressScale = 0.86;

  /// Time the trigger takes to shrink to [pressScale] after a press begins.
  static const Duration pressShrinkDuration = Duration(milliseconds: 90);

  /// Time the trigger takes to restore after the press completes or cancels.
  static const Duration pressRestoreDuration = Duration(milliseconds: 180);

  /// Diameter of the circular origin used when a menu has no trigger anchor.
  static const double fallbackTriggerSize = 42;

  /// Corner radius a non-square trigger rectangle collapses into.
  static const double triggerRoundedRadius = 12;

  /// Gap kept between the trigger and an adaptively placed panel so the
  /// trigger stays visible (and tappable) while the menu is open.
  static const double adaptiveGap = 8;
}

/// Shape a glass menu collapses into while it is anchored to a trigger.
///
/// The expanded panel always settles at [AppGlassMenuMetrics.radius]; this
/// only controls the shape at the start/end of the morph, so a menu opened
/// from a circular button visibly shrinks back into a circle instead of
/// inheriting the panel's rounded-corner rectangle scaled down.
enum AppGlassMenuTriggerShape {
  /// A circle when the trigger bounds are square, otherwise a rounded
  /// rectangle sized to the trigger. This keeps every existing caller
  /// (including the 42dp circular top "more" button) working automatically.
  auto,

  /// Always collapse into a circle fitting inside the trigger bounds.
  circle,

  /// Always collapse into a rounded rectangle using
  /// [AppGlassMenuMetrics.triggerRoundedRadius] (clamped to the trigger's
  /// shorter side).
  roundedRect,
}

// List rows start revealing once the morph has covered roughly a third of its
// curved progress, then fade/slide in over a short staggered window so the
// list feels present early without delaying reading.
const double _kMenuRowRevealStart = 0.30;
const double _kMenuRowRevealDuration = 0.34;
const double _kMenuRowStagger = 0.032;
const double _kMenuRowStaggerSpan = 0.28;
const double _kMenuRowSlide = 8;

double _compactGlassMenuWidth(double usableWidth) => math.min(
  AppGlassMenuMetrics.maxWidth,
  usableWidth * AppGlassMenuMetrics.widthFactor,
);

double _compactGlassMenuMaxHeight(double usableHeight) =>
    usableHeight * AppGlassMenuMetrics.heightFactor;

bool _appGlassMenuHasUsableAnchor(Rect? rect) =>
    rect != null && rect.isFinite && rect.width > 0 && rect.height > 0;

/// Corner radius of the collapsed trigger shape.
double _appGlassMenuTriggerRadius(
  Rect trigger,
  AppGlassMenuTriggerShape shape,
) {
  final shortSide = math.min(trigger.width, trigger.height);
  if (!shortSide.isFinite || shortSide <= 0) return 0;
  const rounded = AppGlassMenuMetrics.triggerRoundedRadius;
  switch (shape) {
    case AppGlassMenuTriggerShape.circle:
      return shortSide / 2;
    case AppGlassMenuTriggerShape.roundedRect:
      return math.min(rounded, shortSide / 2);
    case AppGlassMenuTriggerShape.auto:
      // Square bounds (the 42dp circular top "more" button and the 48dp
      // square IconButton on comic tiles) collapse into a circle; any other
      // trigger keeps a rounded-rectangle silhouette.
      return (trigger.width - trigger.height).abs() <= 0.5
          ? shortSide / 2
          : math.min(rounded, shortSide / 2);
  }
}

/// Trigger bounds clamped into the safe area, matching the render object's
/// [currentVisualRect] origin.
Rect _appGlassMenuTriggerBounds({required Rect anchor, required Size area}) {
  final width = math.min(anchor.width, area.width);
  final height = math.min(anchor.height, area.height);
  final left = anchor.left
      .clamp(0.0, math.max(0.0, area.width - width))
      .toDouble();
  final top = anchor.top
      .clamp(0.0, math.max(0.0, area.height - height))
      .toDouble();
  return Rect.fromLTWH(left, top, width, height);
}

/// Corner radius for the current trigger. Must stay in sync with the render
/// object so the painted shell and the clip around the rows agree.
double _appGlassMenuTriggerRadiusFor({
  required Size area,
  required Rect? anchorRect,
  required double fallbackTriggerSize,
  required AppGlassMenuTriggerShape shape,
}) {
  if (_appGlassMenuHasUsableAnchor(anchorRect) && !area.isEmpty) {
    return _appGlassMenuTriggerRadius(
      _appGlassMenuTriggerBounds(anchor: anchorRect!, area: area),
      shape,
    );
  }
  return fallbackTriggerSize / 2;
}

/// Keeps the trigger bounds inside the morph box so space calculations stay
/// finite and never depend on an off-screen/invalid anchor.
Rect _appGlassMenuAnchorInArea(Rect anchor, Size area) {
  final left = anchor.left.clamp(0.0, math.max(0.0, area.width)).toDouble();
  final top = anchor.top.clamp(0.0, math.max(0.0, area.height)).toDouble();
  final right = anchor.right.clamp(left, math.max(left, area.width)).toDouble();
  final bottom = anchor.bottom
      .clamp(top, math.max(top, area.height))
      .toDouble();
  return Rect.fromLTRB(left, top, right, bottom);
}

/// Free vertical space above and below the trigger, and the side the panel
/// should open into. Ties open below so the panel reads top-to-bottom.
({bool opensAbove, double above, double below}) _appGlassMenuVerticalSpaces({
  required Size area,
  required Rect anchor,
  required double inset,
  required double gap,
}) {
  final above = math.max(0.0, anchor.top - inset - gap);
  final below = math.max(0.0, area.height - inset - anchor.bottom - gap);
  return (opensAbove: above > below, above: above, below: below);
}

/// Maximum panel height an adaptively placed menu may use: the trigger-side
/// free space, never exceeding the normal panel limit or the safe area.
double _appGlassMenuAdaptiveMaxHeight({
  required Size area,
  required Rect anchorRect,
  required double preferredMaxHeight,
  required double inset,
  required double gap,
}) {
  final anchor = _appGlassMenuAnchorInArea(anchorRect, area);
  final spaces = _appGlassMenuVerticalSpaces(
    area: area,
    anchor: anchor,
    inset: inset,
    gap: gap,
  );
  final available = spaces.opensAbove ? spaces.above : spaces.below;
  final maxScreenHeight = math.max(0.0, area.height - inset * 2);
  return math.min(math.min(preferredMaxHeight, available), maxScreenHeight);
}

/// Offset of an adaptively placed panel.
///
/// Horizontally the panel's right edge hugs the trigger's right edge and the
/// panel grows leftwards (then clamps into the safe-area inset). Vertically
/// it opens into whichever side has more room, [gap] away from the trigger,
/// and is clamped inside the safe area.
Offset _appGlassMenuAdaptiveOffset({
  required Size area,
  required Size childSize,
  required Rect anchorRect,
  required double inset,
  required double gap,
}) {
  final anchor = _appGlassMenuAnchorInArea(anchorRect, area);
  final spaces = _appGlassMenuVerticalSpaces(
    area: area,
    anchor: anchor,
    inset: inset,
    gap: gap,
  );
  final maxX = math.max(inset, area.width - inset - childSize.width);
  final minX = math.min(inset, maxX);
  final x = (anchor.right - childSize.width).clamp(minX, maxX).toDouble();
  final maxY = math.max(inset, area.height - inset - childSize.height);
  final minY = math.min(inset, maxY);
  final desiredY = spaces.opensAbove
      ? anchor.top - gap - childSize.height
      : anchor.bottom + gap;
  final y = desiredY.clamp(minY, maxY).toDouble();
  return Offset(x, y);
}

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

/// Resolves the trigger rectangle of a popover in global coordinates.
///
/// An explicit [anchorRect] wins. Otherwise the render box of
/// [anchorContext] (typically the tapped button's `BuildContext`) is used.
/// A missing or unmounted context gracefully falls back to the legacy
/// alignment-based placement and animation.
Rect? _resolveAppGlassMenuAnchorRect({
  Rect? anchorRect,
  BuildContext? anchorContext,
}) {
  if (anchorRect != null) return anchorRect;
  if (anchorContext == null) return null;
  final renderObject = anchorContext.findRenderObject();
  if (renderObject is! RenderBox ||
      !renderObject.attached ||
      !renderObject.hasSize) {
    return null;
  }
  final topLeft = renderObject.localToGlobal(Offset.zero);
  return topLeft & renderObject.size;
}

/// Converts a trigger's global bounds into the coordinate space of the root
/// overlay that hosts the dialog route.
///
/// This must happen before the route builds: inside the first layout pass the
/// route's transition wrappers are not laid out yet, so the panel/transition
/// builders cannot call `globalToLocal` through those ancestors. The root
/// overlay, on the other hand, is already laid out when the trigger is tapped.
Rect? _overlayLocalAnchorRect(BuildContext context, Rect? globalRect) {
  if (globalRect == null || !globalRect.isFinite) return null;
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  final renderObject = overlay?.context.findRenderObject();
  if (renderObject is! RenderBox ||
      !renderObject.attached ||
      !renderObject.hasSize) {
    return globalRect;
  }
  return Rect.fromPoints(
    renderObject.globalToLocal(globalRect.topLeft),
    renderObject.globalToLocal(globalRect.bottomRight),
  );
}

/// Opens a rounded liquid-glass menu panel anchored inside the safe area.
///
/// The panel is sized to `min(240, 74% of usable width)` unless [width] is
/// given, and to at most 56% of the usable height unless [maxHeight] is
/// given. Rows are 44dp high with 14.5sp labels so long menus scroll inside
/// a compact panel. Tapping an entry completes the returned future with its
/// value; tapping the barrier or pressing back completes it with null.
///
/// Pass the trigger button's global bounds as [anchorRect], or its
/// [anchorContext], to open the menu from that button: the panel's
/// [alignment] point (its top-right by default, so the panel's top edge) is
/// aligned with the same point on the button. The panel morphs out of the
/// trigger rectangle. The collapsed shape follows [triggerShape]; by default
/// a square trigger (such as the 42dp circular "more" button) becomes a
/// circle, so the menu grows out of / collapses back into the button's round
/// silhouette, while the panel itself always settles at
/// [AppGlassMenuMetrics.radius]. [anchorOffset] is
/// ignored in anchored mode and only applies to legacy callers without an
/// anchor; those morph out of a [AppGlassMenuMetrics.fallbackTriggerSize]
/// circle at the panel's alignment point instead. Anchored placement is
/// shifted only as far as needed to keep the panel fully on screen.
///
/// With [adaptivePlacement] enabled, the panel opens into whichever side of
/// the trigger (above or below) has more free space — triggers near the
/// bottom open upwards, triggers in the upper half open downwards — staying
/// a small gap away from the trigger. Horizontally the panel's right edge is
/// aligned with the trigger's right edge and grows leftwards. The panel is
/// clamped into the safe area and its maximum height is limited to the space
/// on the chosen side, so tall menus scroll instead of being clipped.
Future<T?> showAppGlassMenu<T>({
  required BuildContext context,
  required List<AppGlassMenuItem<T>> items,
  Offset? anchorOffset,
  Alignment alignment = Alignment.topRight,
  Rect? anchorRect,
  BuildContext? anchorContext,
  double? width,
  double? maxHeight,
  String? semanticLabel,
  AppGlassMenuTriggerShape triggerShape = AppGlassMenuTriggerShape.auto,
  bool adaptivePlacement = false,
}) {
  if (items.isEmpty) return Future<T?>.value();
  final theme = Theme.of(context);
  final dark = theme.brightness == Brightness.dark;
  final barrierLabel = MaterialLocalizations.of(
    context,
  ).modalBarrierDismissLabel;
  final reduceMotion = MediaQuery.disableAnimationsOf(context);
  final overlayAnchorRect = _overlayLocalAnchorRect(
    context,
    _resolveAppGlassMenuAnchorRect(
      anchorRect: anchorRect,
      anchorContext: anchorContext,
    ),
  );

  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: barrierLabel,
    barrierColor: Colors.black.withValues(alpha: dark ? 0.34 : 0.16),
    transitionDuration: reduceMotion
        ? Duration.zero
        : AppGlassMenuMetrics.transitionDuration,
    pageBuilder: (dialogContext, animation, secondaryAnimation) {
      return _CompactGlassMenuPanel(
        animation: animation,
        reduceMotion: reduceMotion,
        alignment: alignment,
        anchorOffset: anchorOffset ?? Offset.zero,
        anchorRect: overlayAnchorRect,
        width: width,
        maxHeight: maxHeight,
        semanticLabel: semanticLabel,
        triggerShape: triggerShape,
        adaptivePlacement: adaptivePlacement,
        rowsBuilder: (rowContext, colors) => [
          for (final item in items)
            _CompactGlassMenuRow(
              label: item.label,
              icon: item.icon,
              foreground: item.selected
                  ? (item.foregroundColor ?? colors.accent)
                  : item.foregroundColor,
              trailing:
                  item.trailing ??
                  (item.selected
                      ? Icon(
                          Icons.check_rounded,
                          size: 18,
                          color: item.foregroundColor ?? colors.accent,
                        )
                      : null),
              selected: item.selected,
              enabled: item.enabled,
              onTap: item.enabled
                  ? () {
                      if (item.instantDismiss) {
                        final route = ModalRoute.of(rowContext);
                        if (route != null) {
                          Navigator.of(
                            rowContext,
                          ).removeRoute(route, item.value);
                          return;
                        }
                      }
                      Navigator.of(rowContext).pop(item.value);
                    }
                  : null,
            ),
        ],
      );
    },
    // The barrier still fades with the route; the panel itself is morphed in
    // _CompactGlassMenuPanel so it can grow out of the trigger rectangle.
    transitionBuilder: (context, animation, secondaryAnimation, child) => child,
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
///
/// See [showAppGlassMenu] for how [anchorRect], [anchorContext] and
/// [anchorOffset] control placement and the opening animation.
Future<void> showAppGlassActionMenu({
  required BuildContext context,
  required List<MenuEntry> entries,
  String? title,
  String? subtitle,
  Widget? leading,
  String? semanticLabel,
  Offset? anchorOffset,
  Alignment alignment = Alignment.topRight,
  Rect? anchorRect,
  BuildContext? anchorContext,
  AppGlassMenuTriggerShape triggerShape = AppGlassMenuTriggerShape.auto,
  bool adaptivePlacement = false,
}) async {
  if (entries.isEmpty) return;
  final theme = Theme.of(context);
  final dark = theme.brightness == Brightness.dark;
  final barrierLabel = MaterialLocalizations.of(
    context,
  ).modalBarrierDismissLabel;
  final reduceMotion = MediaQuery.disableAnimationsOf(context);
  final overlayAnchorRect = _overlayLocalAnchorRect(
    context,
    _resolveAppGlassMenuAnchorRect(
      anchorRect: anchorRect,
      anchorContext: anchorContext,
    ),
  );

  final selected = await showGeneralDialog<MenuEntry>(
    context: context,
    barrierDismissible: true,
    barrierLabel: barrierLabel,
    barrierColor: Colors.black.withValues(alpha: dark ? 0.34 : 0.16),
    transitionDuration: reduceMotion
        ? Duration.zero
        : AppGlassMenuMetrics.transitionDuration,
    pageBuilder: (dialogContext, animation, secondaryAnimation) {
      return _CompactGlassActionMenuPanel(
        animation: animation,
        reduceMotion: reduceMotion,
        entries: entries,
        title: title,
        subtitle: subtitle,
        leading: leading,
        semanticLabel: semanticLabel,
        alignment: alignment,
        anchorOffset: anchorOffset ?? Offset.zero,
        anchorRect: overlayAnchorRect,
        triggerShape: triggerShape,
        adaptivePlacement: adaptivePlacement,
      );
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) => child,
  );
  selected?.onClick();
}

class _CompactGlassActionMenuPanel extends StatelessWidget {
  const _CompactGlassActionMenuPanel({
    required this.animation,
    required this.reduceMotion,
    required this.entries,
    required this.title,
    required this.subtitle,
    required this.leading,
    required this.semanticLabel,
    required this.alignment,
    required this.anchorOffset,
    this.anchorRect,
    this.triggerShape = AppGlassMenuTriggerShape.auto,
    this.adaptivePlacement = false,
  });

  final Animation<double> animation;
  final bool reduceMotion;
  final List<MenuEntry> entries;
  final String? title;
  final String? subtitle;
  final Widget? leading;
  final String? semanticLabel;
  final Alignment alignment;
  final Offset anchorOffset;
  final Rect? anchorRect;
  final AppGlassMenuTriggerShape triggerShape;
  final bool adaptivePlacement;

  @override
  Widget build(BuildContext context) {
    return _CompactGlassMenuPanel(
      animation: animation,
      reduceMotion: reduceMotion,
      alignment: alignment,
      anchorOffset: anchorOffset,
      anchorRect: anchorRect,
      width: null,
      maxHeight: null,
      semanticLabel: semanticLabel ?? title ?? 'Actions'.tl,
      triggerShape: triggerShape,
      adaptivePlacement: adaptivePlacement,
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

/// Continuous morph progress for one glass-menu route.
///
/// A glass menu keeps one instance in its route panel state. It listens to the
/// route animation's value and status changes and advances a single
/// [MiuixMotionTrack] before notifying the morph render object, the painted
/// shell and the row reveal widgets, so an interrupted opening continues from
/// the last painted progress instead of switching curves.
class _AppGlassMenuMotion extends ChangeNotifier {
  _AppGlassMenuMotion({required this.animation, required this.reduceMotion}) {
    _attach();
  }

  final MiuixMotionTrack _track = MiuixMotionTrack(
    enterCurve: Curves.easeOutCubic,
    exitCurve: Curves.easeOutCubic,
  );

  Animation<double> animation;
  bool reduceMotion;

  /// Current visual morph progress, continuous across direction changes.
  double get value => _track.value;

  void reconfigure({
    required Animation<double> animation,
    required bool reduceMotion,
  }) {
    if (!identical(animation, this.animation)) {
      _detach();
      this.animation = animation;
      this.reduceMotion = reduceMotion;
      _attach();
      return;
    }
    if (reduceMotion != this.reduceMotion) {
      this.reduceMotion = reduceMotion;
      _update();
    }
  }

  void _attach() {
    animation.addListener(_handleAnimationValue);
    animation.addStatusListener(_handleAnimationStatus);
    _track.update(animation, reduceMotion: reduceMotion);
  }

  void _detach() {
    animation.removeListener(_handleAnimationValue);
    animation.removeStatusListener(_handleAnimationStatus);
  }

  void _update() {
    _track.update(animation, reduceMotion: reduceMotion);
  }

  void _handleAnimationValue() {
    _update();
    notifyListeners();
  }

  void _handleAnimationStatus(AnimationStatus status) {
    final previous = _track.value;
    _update();
    if (_track.value != previous) notifyListeners();
  }

  @override
  void dispose() {
    _detach();
    super.dispose();
  }
}

class _CompactGlassMenuPanel extends StatefulWidget {
  const _CompactGlassMenuPanel({
    required this.animation,
    required this.reduceMotion,
    required this.alignment,
    required this.anchorOffset,
    this.anchorRect,
    required this.width,
    required this.maxHeight,
    required this.semanticLabel,
    required this.rowsBuilder,
    this.triggerShape = AppGlassMenuTriggerShape.auto,
    this.adaptivePlacement = false,
  });

  final Animation<double> animation;
  final bool reduceMotion;
  final Alignment alignment;
  final Offset anchorOffset;
  final Rect? anchorRect;
  final double? width;
  final double? maxHeight;
  final String? semanticLabel;
  final List<Widget> Function(BuildContext context, AppGlassColors colors)
  rowsBuilder;
  final AppGlassMenuTriggerShape triggerShape;
  final bool adaptivePlacement;

  @override
  State<_CompactGlassMenuPanel> createState() => _CompactGlassMenuPanelState();
}

class _CompactGlassMenuPanelState extends State<_CompactGlassMenuPanel> {
  final ScrollController _scrollController = ScrollController();
  late final _AppGlassMenuMotion _motion;

  @override
  void initState() {
    super.initState();
    _motion = _AppGlassMenuMotion(
      animation: widget.animation,
      reduceMotion: widget.reduceMotion,
    );
  }

  @override
  void didUpdateWidget(covariant _CompactGlassMenuPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    _motion.reconfigure(
      animation: widget.animation,
      reduceMotion: widget.reduceMotion,
    );
  }

  @override
  void dispose() {
    _motion.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppGlassColors.of(context);
    // [widget.anchorRect] is in root-overlay coordinates; the LayoutBuilder
    // sits inside the SafeArea padding, so shift into its safe-area space.
    final safePadding = MediaQuery.paddingOf(context);
    final safeAnchorRect = widget.anchorRect?.shift(
      -Offset(safePadding.left, safePadding.top),
    );
    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final usableWidth = constraints.maxWidth;
          final usableHeight = constraints.maxHeight;
          final area = Size(usableWidth, usableHeight);
          const inset = AppGlassMenuMetrics.inset;
          final preferredWidth =
              widget.width ?? _compactGlassMenuWidth(usableWidth);
          final panelWidth = preferredWidth
              .clamp(0.0, math.max(0.0, usableWidth - inset * 2))
              .toDouble();
          final preferredMaxHeight =
              (widget.maxHeight ?? _compactGlassMenuMaxHeight(usableHeight))
                  .clamp(0.0, math.max(0.0, usableHeight - inset * 2))
                  .toDouble();
          // Adaptive placement is opt-in so the legacy callers (top "more"
          // button, `showMenuX` fallback) keep their aligned placement. When
          // enabled, the panel opens into the side with more room and is
          // capped to that side's free space.
          final adaptive =
              widget.adaptivePlacement &&
              _appGlassMenuHasUsableAnchor(safeAnchorRect);
          final panelMaxHeight = adaptive
              ? _appGlassMenuAdaptiveMaxHeight(
                  area: area,
                  anchorRect: safeAnchorRect!,
                  preferredMaxHeight: preferredMaxHeight,
                  inset: inset,
                  gap: AppGlassMenuMetrics.adaptiveGap,
                )
              : preferredMaxHeight;
          final rows = widget.rowsBuilder(context, colors);
          return _AppGlassMenuMorph(
            key: const ValueKey('appGlassMenuMorph'),
            motion: _motion,
            panelWidth: panelWidth,
            panelMaxHeight: panelMaxHeight,
            alignment: widget.alignment,
            anchorOffset: widget.anchorOffset,
            inset: inset,
            anchorRect: safeAnchorRect,
            fallbackTriggerSize: AppGlassMenuMetrics.fallbackTriggerSize,
            triggerShape: widget.triggerShape,
            adaptivePlacement: adaptive,
            adaptiveGap: AppGlassMenuMetrics.adaptiveGap,
            shell: _AppGlassMenuShell(
              key: const ValueKey('appGlassMenuShell'),
              motion: _motion,
              area: area,
              anchorRect: safeAnchorRect,
              fallbackTriggerSize: AppGlassMenuMetrics.fallbackTriggerSize,
              triggerShape: widget.triggerShape,
              colors: colors,
            ),
            content: SizedBox(
              width: panelWidth,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: 0.0,
                  maxHeight: panelMaxHeight,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: AppGlassMenuMetrics.panelVerticalPadding,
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
                            children: [
                              for (var i = 0; i < rows.length; i++)
                                _AppGlassMenuReveal(
                                  motion: _motion,
                                  reduceMotion: widget.reduceMotion,
                                  index: i,
                                  count: rows.length,
                                  child: rows[i],
                                ),
                            ],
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

/// Painted liquid-glass surface of the menu.
///
/// The morph lays this widget out at the final panel size and maps it through
/// a paint transform during the opening. This keeps the expensive child
/// layout stable while the radius, rim and shadow remain driven by progress.
class _AppGlassMenuShell extends StatelessWidget {
  const _AppGlassMenuShell({
    super.key,
    required this.motion,
    required this.area,
    required this.anchorRect,
    required this.fallbackTriggerSize,
    required this.triggerShape,
    required this.colors,
  });

  final _AppGlassMenuMotion motion;
  final Size area;
  final Rect? anchorRect;
  final double fallbackTriggerSize;
  final AppGlassMenuTriggerShape triggerShape;
  final AppGlassColors colors;

  @override
  Widget build(BuildContext context) {
    final triggerRadius = _appGlassMenuTriggerRadiusFor(
      area: area,
      anchorRect: anchorRect,
      fallbackTriggerSize: fallbackTriggerSize,
      shape: triggerShape,
    );
    return AnimatedBuilder(
      animation: motion,
      builder: (context, child) {
        final t = motion.value;
        final radius =
            triggerRadius + (AppGlassMenuMetrics.radius - triggerRadius) * t;
        return AppGlassSurface(
          radius: radius,
          blur: AppGlassMenuMetrics.blur,
          padding: EdgeInsets.zero,
          tint: colors.menuTint,
          borderColor: colors.menuBorder,
          shadow: BoxShadow(
            color: colors.menuShadow,
            blurRadius: 24,
            offset: const Offset(0, 10),
            spreadRadius: -6,
          ),
          child: const SizedBox.expand(),
        );
      },
    );
  }
}

/// Final (full-size) offset of the panel in the morph box's safe-area space.
Offset _appGlassMenuPanelOffset({
  required Size area,
  required Size childSize,
  required Alignment alignment,
  required Offset offset,
  required double inset,
  Rect? anchorRect,
  bool adaptive = false,
  double gap = 0,
}) {
  if (adaptive && _appGlassMenuHasUsableAnchor(anchorRect)) {
    return _appGlassMenuAdaptiveOffset(
      area: area,
      childSize: childSize,
      anchorRect: anchorRect!,
      inset: inset,
      gap: gap,
    );
  }
  final anchor = anchorRect;
  final fractionX = (alignment.x + 1) / 2;
  final fractionY = (alignment.y + 1) / 2;
  if (anchor != null) {
    // Anchor the panel's alignment point to the same point on the trigger
    // (top-right by default, so the panel's top edge is flush with the
    // button's top edge). Only shift as much as needed to keep the panel
    // fully on screen, so the flush alignment also holds for header buttons
    // sitting closer to the safe-area edge than [inset].
    final desiredX =
        anchor.left + anchor.width * fractionX - childSize.width * fractionX;
    final desiredY =
        anchor.top + anchor.height * fractionY - childSize.height * fractionY;
    final maxX = math.max(0.0, area.width - childSize.width);
    final maxY = math.max(0.0, area.height - childSize.height);
    return Offset(
      desiredX.clamp(0.0, maxX).toDouble(),
      desiredY.clamp(0.0, maxY).toDouble(),
    );
  }
  final alignedX = fractionX * (area.width - childSize.width);
  final alignedY = fractionY * (area.height - childSize.height);
  final maxX = math.max(inset, area.width - childSize.width - inset);
  final maxY = math.max(inset, area.height - childSize.height - inset);
  final dx = (alignedX + offset.dx).clamp(inset, maxX).toDouble();
  final dy = (alignedY + offset.dy).clamp(inset, maxY).toDouble();
  return Offset(dx, dy);
}

/// Applies the trigger-to-panel morph.
///
/// Two children are managed: the painted shell ([_AppGlassMenuShell]) and the
/// scrollable rows. The rows are laid out once at their final size/position
/// (so hit testing and semantics stay at the final panel bounds) and are
/// painted through a transform + rounded clip that maps the final rectangle
/// onto the interpolated trigger→panel rectangle. The shell, on the other
/// hand, is laid out at the *current* rectangle and only its corner radius is
/// interpolated, so the collapsing silhouette is a real circle for circular
/// triggers instead of the panel's rounded rectangle squeezed down. At the
/// end of the open animation the rows are painted unscaled and unclipped.
class _AppGlassMenuMorph extends MultiChildRenderObjectWidget {
  const _AppGlassMenuMorph({
    super.key,
    required this.motion,
    required this.panelWidth,
    required this.panelMaxHeight,
    required this.alignment,
    required this.anchorOffset,
    required this.inset,
    required this.anchorRect,
    required this.fallbackTriggerSize,
    required this.triggerShape,
    required this.adaptivePlacement,
    required this.adaptiveGap,
    required this.shell,
    required this.content,
  });

  final _AppGlassMenuMotion motion;
  final double panelWidth;
  final double panelMaxHeight;
  final Alignment alignment;
  final Offset anchorOffset;
  final double inset;
  final Rect? anchorRect;
  final double fallbackTriggerSize;
  final AppGlassMenuTriggerShape triggerShape;
  final bool adaptivePlacement;
  final double adaptiveGap;
  final Widget shell;
  final Widget content;

  @override
  List<Widget> get children => [shell, content];

  @override
  _RenderAppGlassMenuMorph createRenderObject(BuildContext context) {
    return _RenderAppGlassMenuMorph(
      motion: motion,
      panelWidth: panelWidth,
      panelMaxHeight: panelMaxHeight,
      alignment: alignment,
      anchorOffset: anchorOffset,
      inset: inset,
      anchorRect: anchorRect,
      fallbackTriggerSize: fallbackTriggerSize,
      triggerShape: triggerShape,
      adaptivePlacement: adaptivePlacement,
      adaptiveGap: adaptiveGap,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderAppGlassMenuMorph renderObject,
  ) {
    renderObject.update(
      motion: motion,
      panelWidth: panelWidth,
      panelMaxHeight: panelMaxHeight,
      alignment: alignment,
      anchorOffset: anchorOffset,
      inset: inset,
      anchorRect: anchorRect,
      fallbackTriggerSize: fallbackTriggerSize,
      triggerShape: triggerShape,
      adaptivePlacement: adaptivePlacement,
      adaptiveGap: adaptiveGap,
    );
  }
}

class _AppGlassMenuMorphParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderAppGlassMenuMorph extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _AppGlassMenuMorphParentData>,
        RenderBoxContainerDefaultsMixin<
          RenderBox,
          _AppGlassMenuMorphParentData
        > {
  _RenderAppGlassMenuMorph({
    required this.motion,
    required this.panelWidth,
    required this.panelMaxHeight,
    required this.alignment,
    required this.anchorOffset,
    required this.inset,
    required this.anchorRect,
    required this.fallbackTriggerSize,
    required this.triggerShape,
    required this.adaptivePlacement,
    required this.adaptiveGap,
  });

  _AppGlassMenuMotion motion;
  double panelWidth;
  double panelMaxHeight;
  Alignment alignment;
  Offset anchorOffset;
  double inset;
  Rect? anchorRect;
  double fallbackTriggerSize;
  AppGlassMenuTriggerShape triggerShape;
  bool adaptivePlacement;
  double adaptiveGap;

  RenderBox? get _shell => firstChild;

  RenderBox? get _content {
    final shell = firstChild;
    return shell == null ? null : childAfter(shell);
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _AppGlassMenuMorphParentData) {
      child.parentData = _AppGlassMenuMorphParentData();
    }
  }

  /// Applies new configuration, marking only what actually changed.
  void update({
    required _AppGlassMenuMotion motion,
    required double panelWidth,
    required double panelMaxHeight,
    required Alignment alignment,
    required Offset anchorOffset,
    required double inset,
    required Rect? anchorRect,
    required double fallbackTriggerSize,
    required AppGlassMenuTriggerShape triggerShape,
    required bool adaptivePlacement,
    required double adaptiveGap,
  }) {
    var layoutChanged = false;
    var paintChanged = false;
    if (!identical(motion, this.motion)) {
      if (attached) this.motion.removeListener(_handleMotionChanged);
      this.motion = motion;
      if (attached) this.motion.addListener(_handleMotionChanged);
      paintChanged = true;
    }
    if (panelWidth != this.panelWidth) {
      this.panelWidth = panelWidth;
      layoutChanged = true;
    }
    if (panelMaxHeight != this.panelMaxHeight) {
      this.panelMaxHeight = panelMaxHeight;
      layoutChanged = true;
    }
    if (alignment != this.alignment) {
      this.alignment = alignment;
      layoutChanged = true;
    }
    if (anchorOffset != this.anchorOffset) {
      this.anchorOffset = anchorOffset;
      layoutChanged = true;
    }
    if (inset != this.inset) {
      this.inset = inset;
      layoutChanged = true;
    }
    if (anchorRect != this.anchorRect) {
      this.anchorRect = anchorRect;
      layoutChanged = true;
    }
    if (fallbackTriggerSize != this.fallbackTriggerSize) {
      this.fallbackTriggerSize = fallbackTriggerSize;
      paintChanged = true;
    }
    if (triggerShape != this.triggerShape) {
      this.triggerShape = triggerShape;
      paintChanged = true;
    }
    if (adaptivePlacement != this.adaptivePlacement) {
      this.adaptivePlacement = adaptivePlacement;
      layoutChanged = true;
    }
    if (adaptiveGap != this.adaptiveGap) {
      this.adaptiveGap = adaptiveGap;
      layoutChanged = true;
    }
    if (layoutChanged) markNeedsLayout();
    if (paintChanged) markNeedsPaint();
  }

  void _handleMotionChanged() {
    // Content and shell are laid out once at their final bounds. Progress only
    // changes the mapped paint rectangle and corner clip.
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    motion.addListener(_handleMotionChanged);
  }

  @override
  void detach() {
    motion.removeListener(_handleMotionChanged);
    super.detach();
  }

  @override
  void performLayout() {
    size = constraints.biggest;
    final content = _content;
    final shell = _shell;
    if (content == null || shell == null) return;
    content.layout(
      BoxConstraints(
        minWidth: panelWidth,
        maxWidth: panelWidth,
        minHeight: 0.0,
        maxHeight: math.max(0.0, panelMaxHeight),
      ),
      parentUsesSize: true,
    );
    final contentParentData = content.parentData! as BoxParentData;
    contentParentData.offset = _appGlassMenuPanelOffset(
      area: size,
      childSize: content.size,
      alignment: alignment,
      offset: anchorOffset,
      inset: inset,
      anchorRect: anchorRect,
      adaptive: adaptivePlacement,
      gap: adaptiveGap,
    );
    // Keep the shell at the final panel size. During the morph it is painted
    // through the same transform as the rows, so progress never forces layout.
    final finalRect = contentParentData.offset & content.size;
    shell.layout(BoxConstraints.tight(finalRect.size), parentUsesSize: true);
    (shell.parentData! as BoxParentData).offset = finalRect.topLeft;
  }

  /// Bounds the morph starts from (in local coordinates), or null when the
  /// rows have not been laid out yet.
  Rect? get _triggerRect {
    final content = _content;
    if (content == null || content.size.isEmpty) return null;
    final contentParentData = content.parentData! as BoxParentData;
    final anchor = anchorRect;
    if (_appGlassMenuHasUsableAnchor(anchor) && !size.isEmpty) {
      // Keep the trigger shape inside the morph box even when a caller hands
      // us an anchor that is partially off-screen or under an inset, so the
      // opening morph never paints outside the safe area.
      return _appGlassMenuTriggerBounds(anchor: anchor!, area: size);
    }
    // No usable anchor: collapse into a circle the size of a circular button
    // at the panel's alignment point, kept on screen.
    final finalRect = contentParentData.offset & content.size;
    final fractionX = (alignment.x + 1) / 2;
    final fractionY = (alignment.y + 1) / 2;
    final radius = fallbackTriggerSize / 2;
    final centerX = (finalRect.left + finalRect.width * fractionX)
        .clamp(radius, math.max(radius, size.width - radius))
        .toDouble();
    final centerY = (finalRect.top + finalRect.height * fractionY)
        .clamp(radius, math.max(radius, size.height - radius))
        .toDouble();
    return Rect.fromCircle(center: Offset(centerX, centerY), radius: radius);
  }

  /// Corner radius at the trigger end of the morph (0..half the short side).
  double get _triggerRadius => _appGlassMenuTriggerRadiusFor(
    area: size,
    anchorRect: anchorRect,
    fallbackTriggerSize: fallbackTriggerSize,
    shape: triggerShape,
  );

  /// Interpolated panel corner radius for the current animation frame.
  double get currentCornerRadius {
    final t = motion.value;
    final start = _triggerRadius;
    return start + (AppGlassMenuMetrics.radius - start) * t;
  }

  /// Visual bounds of the panel for the current animation frame, in the morph
  /// box's local coordinates.
  Rect? get currentVisualRect {
    final content = _content;
    if (content == null || content.size.isEmpty) return null;
    final contentParentData = content.parentData! as BoxParentData;
    final finalRect = contentParentData.offset & content.size;
    final trigger = _triggerRect;
    if (trigger == null) return finalRect;
    final t = motion.value;
    final rect = Rect.lerp(trigger, finalRect, t);
    if (rect == null || !rect.isFinite) return finalRect;
    return rect;
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    // Only the rows are interactive, at their final laid-out bounds; the
    // decorative shell follows the morph and must not create a hit area that
    // moves while the menu is animating.
    final content = _content;
    if (content == null) return false;
    final contentParentData = content.parentData! as BoxParentData;
    return result.addWithPaintOffset(
      offset: contentParentData.offset,
      position: position,
      hitTest: (result, transformed) {
        return content.hitTest(result, position: transformed);
      },
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final shell = _shell;
    final content = _content;
    if (shell == null || content == null || content.size.isEmpty) return;
    final shellOffset = (shell.parentData! as BoxParentData).offset;
    final rect = currentVisualRect!;
    final t = motion.value;
    final contentParentData = content.parentData! as BoxParentData;
    if (t >= 1.0) {
      // Fully open: paint the rows untouched (no clip, no transform) so the
      // settled panel keeps its original content, shadow and blur.
      context.paintChild(shell, offset + shellOffset);
      context.paintChild(content, offset + contentParentData.offset);
      return;
    }
    // Rows stay laid out at their final bounds and are mapped onto [rect]
    // (the scaled-down panel) and clipped to its interpolated rounded shape.
    // Without the clip the scaled rounded rectangle would read as a sharp
    // rectangle near the trigger.
    final radius = currentCornerRadius;
    final clipRRect = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    context.pushClipRRect(needsCompositing, offset, rect, clipRRect, (
      context,
      offset,
    ) {
      final transform = Matrix4.identity()
        ..translateByDouble(rect.left, rect.top, 0.0, 1.0)
        ..scaleByDouble(
          rect.width / content.size.width,
          rect.height / content.size.height,
          1.0,
          1.0,
        );
      context.pushTransform(needsCompositing, offset, transform, (
        context,
        offset,
      ) {
        context.paintChild(shell, offset);
        context.paintChild(content, offset);
      });
    });
  }
}

/// Fades and slides a single menu row in after the panel morph has started.
///
/// Rows are staggered by a few percent of the open progress, but every row
/// starts revealing once the morph reaches roughly a third of its curve, so
/// long lists never feel sluggish. Only opacity and a small translation are
/// animated; layout stays fixed.
class _AppGlassMenuReveal extends StatelessWidget {
  const _AppGlassMenuReveal({
    required this.motion,
    required this.reduceMotion,
    required this.index,
    required this.count,
    required this.child,
  });

  final _AppGlassMenuMotion motion;
  final bool reduceMotion;
  final int index;
  final int count;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (reduceMotion) return child;
    final step = count <= 1
        ? 0.0
        : math.min(_kMenuRowStagger, _kMenuRowStaggerSpan / (count - 1));
    final start = _kMenuRowRevealStart + index * step;
    return AnimatedBuilder(
      animation: motion,
      child: child,
      builder: (context, child) {
        final t = motion.value;
        final local = ((t - start) / _kMenuRowRevealDuration)
            .clamp(0.0, 1.0)
            .toDouble();
        final eased = Curves.easeOutCubic.transform(local);
        if (eased >= 1.0) return child!;
        return Opacity(
          opacity: eased,
          child: Transform.translate(
            offset: Offset(0, (1 - eased) * _kMenuRowSlide),
            child: child,
          ),
        );
      },
    );
  }
}

/// Returns the panel's current visual bounds (in global coordinates) for the
/// compact glass menu, including the trigger-to-list morph transform.
///
/// Pass the element of the widget keyed `appGlassMenuMorph`. Returns null when
/// the menu is not mounted. Intended for widget tests that sample the motion
/// frame by frame.
@visibleForTesting
Rect? appGlassMenuVisualRectForTesting(BuildContext context) {
  final renderObject = context.findRenderObject();
  if (renderObject is! _RenderAppGlassMenuMorph || !renderObject.attached) {
    return null;
  }
  final rect = renderObject.currentVisualRect;
  if (rect == null) return null;
  return Rect.fromPoints(
    renderObject.localToGlobal(rect.topLeft),
    renderObject.localToGlobal(rect.bottomRight),
  );
}

/// Returns the corner radius the glass menu morph is painting at the current
/// animation frame.
///
/// At the trigger end this is half the trigger's shorter side for square
/// triggers (a true circle) and interpolates to [AppGlassMenuMetrics.radius]
/// when the panel is fully open. Returns null when the menu is not mounted.
/// Intended for widget tests that verify the collapse shape.
@visibleForTesting
double? appGlassMenuCornerRadiusForTesting(BuildContext context) {
  final renderObject = context.findRenderObject();
  if (renderObject is! _RenderAppGlassMenuMorph || !renderObject.attached) {
    return null;
  }
  return renderObject.currentCornerRadius;
}
