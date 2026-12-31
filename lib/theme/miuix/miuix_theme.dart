import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_miuix/miuix.dart' as miuix;
import 'package:venera/foundation/appdata.dart';
import 'package:venera/theme/custom_font.dart';
import 'package:venera/theme/miuix/miuix_page_transitions.dart';

/// User selectable system-wide visual style.
enum AppSystemStyle {
  miuix('miuix', 'Miuix / HyperOS 4 style'),
  material('material', 'MaterialDesign'),
  liquidGlass('liquidGlass', 'Liquid Glass');

  const AppSystemStyle(this.value, this.label);

  final String value;
  final String label;

  /// Persisted value used by versions that only had the Material style.
  static const String legacyMaterialValue = 'default';

  /// Backwards-compatible source alias for the Material style.
  static const AppSystemStyle defaultStyle = material;

  /// Returns the persisted style for [value].
  ///
  /// Missing values (fresh installs, tests that never set the key) use Miuix.
  /// The legacy `'default'` value keeps selecting the Material style so
  /// existing installs keep their look; new installs persist `'material'`.
  static AppSystemStyle fromValue(Object? value) {
    if (value == material.value || value == legacyMaterialValue) {
      return material;
    }
    if (value == liquidGlass.value) {
      return liquidGlass;
    }
    return miuix;
  }
}

const String kSystemStyleKey = 'systemStyle';

AppSystemStyle get currentSystemStyle =>
    AppSystemStyle.fromValue(appdata.settings[kSystemStyleKey]);

bool get isLiquidGlassStyle =>
    currentSystemStyle == AppSystemStyle.liquidGlass;

/// Modern (non-Material) layout shell. Liquid Glass reuses the Miuix layout
/// chrome (rolling headers, floating bottom bar, settings cards) and swaps the
/// materials/controls inside shared primitives via [isLiquidGlassStyle].
bool get isMiuixStyle =>
    currentSystemStyle == AppSystemStyle.miuix || isLiquidGlassStyle;

/// Applies the user-selected custom font to an explicitly built [TextStyle].
///
/// Returns [style] unchanged when no custom font is active so the default
/// look is untouched. Styles that already carry a [TextStyle.fontFamily]
/// (for example icon fonts) should not be passed through this helper.
TextStyle applyAppFont(TextStyle style) {
  final family = CustomFontManager.instance.activeFamily;
  if (family == null) return style;
  return style.copyWith(fontFamily: family);
}

/// Applies the custom font to every style of a Miuix text style set.
miuix.MiuixTextStyles applyAppFontToMiuixTextStyles(
  miuix.MiuixTextStyles styles,
) {
  final family = CustomFontManager.instance.activeFamily;
  if (family == null) return styles;
  TextStyle apply(TextStyle style) => style.copyWith(fontFamily: family);
  return styles.copy(
    main: apply(styles.main),
    paragraph: apply(styles.paragraph),
    body1: apply(styles.body1),
    body2: apply(styles.body2),
    button: apply(styles.button),
    footnote1: apply(styles.footnote1),
    footnote2: apply(styles.footnote2),
    headline1: apply(styles.headline1),
    headline2: apply(styles.headline2),
    subtitle: apply(styles.subtitle),
    title1: apply(styles.title1),
    title2: apply(styles.title2),
    title3: apply(styles.title3),
    title4: apply(styles.title4),
  );
}

/// HyperOS-style neutral surfaces on top of the dynamic accent palette.
///
/// The stock Miuix generator derives all surface roles from the seed hue, which
/// produces blue-tinted dark cards. HyperOS keeps the accent for controls only:
/// the dark canvas is true black, grouped cards are #1C1C1E, and raised
/// surfaces are #2C2C2E / #3A3A3C. Light mode uses #F2F2F7 / pure white groups.
miuix.MiuixColors hyperOsMiuixColors({
  required Color seed,
  required bool dark,
}) {
  final base = miuix.miuixColorsFromSeed(seed: seed, dark: dark);
  final canvas = dark ? const Color(0xFF000000) : const Color(0xFFF2F2F7);
  final card = dark ? const Color(0xFF1C1C1E) : const Color(0xFFFFFFFF);
  final raised = dark ? const Color(0xFF2C2C2E) : const Color(0xFFE5E5EA);
  final highest = dark ? const Color(0xFF3A3A3C) : const Color(0xFFD1D1D6);
  final onSurface = dark ? const Color(0xFFF5F5F7) : const Color(0xFF1C1C1E);
  final secondary = dark ? const Color(0xFFC7C7CC) : const Color(0xFF48484A);
  final variant = dark ? const Color(0xFF98989F) : const Color(0xFF6C6C70);
  final disabled = dark ? const Color(0xFF7C7C80) : const Color(0xFF8E8E93);
  final outline = dark ? const Color(0xFF48484A) : const Color(0xFFC7C7CC);
  final divider = dark ? const Color(0xFF38383A) : const Color(0xFFD1D1D6);
  return base.copy(
    background: canvas,
    onBackground: onSurface,
    surface: canvas,
    onSurface: onSurface,
    surfaceVariant: raised,
    onSurfaceSecondary: secondary,
    onSurfaceVariantSummary: variant,
    onSurfaceVariantActions: variant,
    disabledOnSurface: disabled,
    surfaceContainer: card,
    onSurfaceContainer: onSurface,
    onSurfaceContainerVariant: variant,
    surfaceContainerHigh: raised,
    onSurfaceContainerHigh: secondary,
    surfaceContainerHighest: highest,
    onSurfaceContainerHighest: onSurface,
    outline: outline,
    dividerLine: divider,
  );
}

/// Material 3 theme tuned to the HyperOS 4 / Miuix visual language.
///
/// Only the user-selected accent hue is kept from the regular Venera theme so
/// the existing "Theme Color" setting still works under Miuix.
class MiuixTheme {
  const MiuixTheme._();

  static ThemeData apply(ThemeData base) {
    final scheme = _scheme(base.colorScheme);
    final isDark = scheme.brightness == Brightness.dark;
    final tokens = MiuixTokens._fromScheme(scheme);
    final customFont = CustomFontManager.instance.activeFamily;
    final textTheme = base.textTheme.apply(
      bodyColor: scheme.onSurface,
      displayColor: scheme.onSurface,
      fontFamily: customFont,
    );
    final shaped = textTheme.copyWith(
      headlineSmall: textTheme.headlineSmall?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
      ),
      titleLarge: textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
      ),
      titleMedium: textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: -0.1,
      ),
      titleSmall: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
      labelLarge: textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
    );

    final borderSide = BorderSide(
      color: scheme.outlineVariant.withValues(alpha: 0.6),
      width: 0.8,
    );
    final chipBase = ChipThemeData.fromDefaults(
      brightness: scheme.brightness,
      secondaryColor: scheme.primary,
      labelStyle: shaped.labelMedium ?? const TextStyle(),
    );
    final buttonTextStyle = applyAppFont(
      TextStyle(fontSize: 14, fontWeight: FontWeight.w600, letterSpacing: 0),
    );

    final themed = base.copyWith(
      colorScheme: scheme,
      primaryColor: scheme.primary,
      scaffoldBackgroundColor: scheme.surface,
      canvasColor: scheme.surface,
      cardColor: scheme.surfaceContainerLow,
      dividerColor: scheme.outlineVariant.withValues(alpha: 0.7),
      textTheme: shaped,
      primaryTextTheme: base.primaryTextTheme.apply(
        bodyColor: scheme.onSurface,
        displayColor: scheme.onSurface,
        fontFamily: customFont,
      ),
      iconTheme: IconThemeData(color: scheme.onSurface, size: 24),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant.withValues(alpha: 0.7),
        thickness: 0.7,
        space: 1,
      ),
      cardTheme: CardThemeData(
        color: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: borderSide,
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        barrierColor: Colors.black.withValues(alpha: isDark ? 0.55 : 0.32),
        titleTextStyle: shaped.titleLarge,
        contentTextStyle: shaped.bodyMedium,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        modalBackgroundColor: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        modalElevation: 0,
        showDragHandle: true,
        dragHandleColor: scheme.outline.withValues(alpha: 0.5),
        clipBehavior: Clip.antiAlias,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: scheme.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shadowColor: Colors.black.withValues(alpha: 0.18),
        textStyle: shaped.bodyMedium,
        labelTextStyle: WidgetStatePropertyAll(shaped.bodyMedium),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark
            ? scheme.inverseSurface
            : const Color(0xFF2B2D31),
        contentTextStyle: applyAppFont(
          TextStyle(
            color: isDark ? scheme.onInverseSurface : Colors.white,
            fontSize: 14,
          ),
        ),
        actionTextColor: isDark
            ? scheme.inversePrimary
            : const Color(0xFFB8D3FF),
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface.withValues(alpha: 0.86),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: shaped.titleLarge?.copyWith(fontSize: 21),
        iconTheme: IconThemeData(color: scheme.onSurface, size: 23),
        actionsIconTheme: IconThemeData(color: scheme.onSurface, size: 22),
        systemOverlayStyle: isDark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHigh,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        hintStyle: shaped.bodyMedium?.copyWith(
          color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
        ),
        labelStyle: shaped.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        floatingLabelStyle: shaped.bodyMedium?.copyWith(color: scheme.primary),
        prefixIconColor: scheme.onSurfaceVariant,
        suffixIconColor: scheme.onSurfaceVariant,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: 0.5),
            width: 0.8,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(
            color: scheme.primary.withValues(alpha: 0.75),
            width: 1.4,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: scheme.error, width: 1),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: scheme.error, width: 1.4),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          textStyle: buttonTextStyle,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: scheme.surfaceContainerHigh,
          foregroundColor: scheme.onSurface,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          textStyle: buttonTextStyle,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: scheme.surfaceContainerLow,
          foregroundColor: scheme.onSurface,
          side: borderSide,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          textStyle: buttonTextStyle,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: scheme.primary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: buttonTextStyle,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: scheme.onSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: scheme.onSurfaceVariant,
        textColor: scheme.onSurface,
        titleTextStyle: shaped.bodyLarge?.copyWith(
          fontSize: 15,
          fontWeight: FontWeight.w500,
        ),
        subtitleTextStyle: shaped.bodySmall?.copyWith(
          color: scheme.onSurfaceVariant,
          fontSize: 12.5,
          height: 1.35,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      chipTheme: chipBase.copyWith(
        backgroundColor: scheme.surfaceContainerHigh,
        selectedColor: scheme.primaryContainer,
        disabledColor: scheme.surfaceContainerHigh.withValues(alpha: 0.5),
        side: BorderSide(
          color: scheme.outlineVariant.withValues(alpha: 0.7),
          width: 0.8,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        labelStyle: shaped.labelMedium?.copyWith(fontWeight: FontWeight.w500),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        showCheckmark: false,
        elevation: 0,
        pressElevation: 0,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return scheme.outline;
          if (states.contains(WidgetState.selected)) return scheme.onPrimary;
          return scheme.surfaceContainerLowest;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return scheme.surfaceContainerHighest;
          }
          if (states.contains(WidgetState.selected)) return scheme.primary;
          return scheme.surfaceContainerHighest;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          return states.contains(WidgetState.selected)
              ? Colors.transparent
              : scheme.outline.withValues(alpha: 0.55);
        }),
        trackOutlineWidth: const WidgetStatePropertyAll(1),
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          return states.contains(WidgetState.selected)
              ? scheme.primary
              : Colors.transparent;
        }),
        checkColor: WidgetStatePropertyAll(scheme.onPrimary),
        side: BorderSide(color: scheme.outline, width: 1.6),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          return states.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.outline;
        }),
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      sliderTheme: base.sliderTheme.copyWith(
        activeTrackColor: scheme.primary,
        inactiveTrackColor: scheme.surfaceContainerHighest,
        thumbColor: scheme.primary,
        overlayColor: scheme.primary.withValues(alpha: 0.12),
        trackHeight: 6,
        trackShape: const RoundedRectSliderTrackShape(),
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 9),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 20),
        disabledActiveTrackColor: scheme.onSurface.withValues(alpha: 0.3),
        disabledInactiveTrackColor: scheme.onSurface.withValues(alpha: 0.1),
        disabledThumbColor: scheme.outline,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: scheme.onSurface,
        unselectedLabelColor: scheme.onSurfaceVariant,
        labelStyle: applyAppFont(
          const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
        unselectedLabelStyle: applyAppFont(
          const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
        ),
        indicatorColor: scheme.primary,
        indicatorSize: TabBarIndicatorSize.label,
        indicator: UnderlineTabIndicator(
          borderSide: BorderSide(color: scheme.primary, width: 3),
          borderRadius: BorderRadius.circular(2),
          insets: EdgeInsets.zero,
        ),
        dividerColor: Colors.transparent,
        overlayColor: WidgetStatePropertyAll(
          scheme.primary.withValues(alpha: 0.06),
        ),
        splashFactory: NoSplash.splashFactory,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: scheme.surfaceContainerHighest,
        circularTrackColor: scheme.surfaceContainerHighest,
        linearMinHeight: 4,
        refreshBackgroundColor: scheme.surfaceContainerLow,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF3A3D44) : const Color(0xFF2B2D31),
          borderRadius: BorderRadius.circular(12),
        ),
        textStyle: applyAppFont(
          const TextStyle(color: Colors.white, fontSize: 12),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        waitDuration: const Duration(milliseconds: 500),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: Colors.transparent,
        elevation: 0,
        type: BottomNavigationBarType.fixed,
        selectedItemColor: scheme.primary,
        unselectedItemColor: scheme.onSurfaceVariant,
        selectedLabelStyle: applyAppFont(
          const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
        ),
        unselectedLabelStyle: applyAppFont(
          const TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.transparent,
        elevation: 0,
        height: 64,
        indicatorColor: scheme.primaryContainer,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return applyAppFont(
            TextStyle(
              fontSize: 11,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? scheme.primary : scheme.onSurfaceVariant,
            ),
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          return IconThemeData(
            size: 24,
            color: states.contains(WidgetState.selected)
                ? scheme.primary
                : scheme.onSurfaceVariant,
          );
        }),
      ),
      searchBarTheme: SearchBarThemeData(
        backgroundColor: WidgetStatePropertyAll(scheme.surfaceContainerHigh),
        elevation: const WidgetStatePropertyAll(0),
        side: WidgetStatePropertyAll(
          BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6)),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        ),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 14),
        ),
        textStyle: WidgetStatePropertyAll(shaped.bodyMedium),
        hintStyle: WidgetStatePropertyAll(
          shaped.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        ),
        constraints: const BoxConstraints(minHeight: 44),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thickness: const WidgetStatePropertyAll(3.5),
        radius: const Radius.circular(4),
        thumbColor: WidgetStatePropertyAll(
          scheme.onSurface.withValues(alpha: 0.22),
        ),
        trackColor: const WidgetStatePropertyAll(Colors.transparent),
        crossAxisMargin: 2,
        mainAxisMargin: 2,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: scheme.primary,
        selectionColor: scheme.primary.withValues(alpha: 0.25),
        selectionHandleColor: scheme.primary,
      ),
      splashFactory: NoSplash.splashFactory,
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      hoverColor: scheme.primary.withValues(alpha: 0.05),
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          for (final platform in TargetPlatform.values)
            platform: const MiuixPageTransitionsBuilder(),
        },
      ),
      extensions: [
        ...base.extensions.values.where(
          (extension) => extension is! MiuixTokens,
        ),
        tokens,
      ],
    );

    return themed;
  }

  static ColorScheme _scheme(ColorScheme base) {
    final dark = base.brightness == Brightness.dark;
    // HyperOS-style grouped surfaces: pure black / off-white canvas with
    // slightly lifted rounded groups, kept neutral so the user's accent hue
    // stays the only strong colour in the interface.
    final surface = dark ? const Color(0xFF000000) : const Color(0xFFF2F2F7);
    final low = dark ? const Color(0xFF1C1C1E) : const Color(0xFFFFFFFF);
    final container = dark ? const Color(0xFF1C1C1E) : const Color(0xFFFFFFFF);
    final high = dark ? const Color(0xFF2C2C2E) : const Color(0xFFE5E5EA);
    final highest = dark ? const Color(0xFF3A3A3C) : const Color(0xFFD1D1D6);

    Color tinted(Color source, double alpha) =>
        Color.alphaBlend(source.withValues(alpha: alpha), surface);
    Color onTint(Color source) => Color.lerp(
      source,
      dark ? Colors.white : Colors.black,
      dark ? 0.55 : 0.32,
    )!;

    return base.copyWith(
      surface: surface,
      onSurface: dark ? const Color(0xFFF5F5F7) : const Color(0xFF1C1C1E),
      onSurfaceVariant: dark
          ? const Color(0xFF98989F)
          : const Color(0xFF6C6C70),
      surfaceContainerLowest: dark
          ? const Color(0xFF000000)
          : const Color(0xFFFFFFFF),
      surfaceContainerLow: low,
      surfaceContainer: container,
      surfaceContainerHigh: high,
      surfaceContainerHighest: highest,
      surfaceDim: dark ? const Color(0xFF000000) : const Color(0xFFE5E5EA),
      surfaceBright: dark ? const Color(0xFF3A3A3C) : Colors.white,
      outline: dark ? const Color(0xFF48484A) : const Color(0xFFC7C7CC),
      outlineVariant: dark ? const Color(0xFF38383A) : const Color(0xFFD1D1D6),
      surfaceTint: Colors.transparent,
      shadow: Colors.black,
      scrim: Colors.black,
      inverseSurface: dark ? const Color(0xFFF2F2F7) : const Color(0xFF1C1C1E),
      onInverseSurface: dark
          ? const Color(0xFF1C1C1E)
          : const Color(0xFFF5F5F7),
      inversePrimary: dark ? const Color(0xFF2D5FA8) : const Color(0xFFA9C8FF),
      primaryContainer: tinted(base.primary, dark ? 0.30 : 0.13),
      onPrimaryContainer: onTint(base.primary),
      secondaryContainer: tinted(base.secondary, dark ? 0.26 : 0.12),
      onSecondaryContainer: onTint(base.secondary),
      tertiaryContainer: tinted(base.tertiary, dark ? 0.26 : 0.12),
      onTertiaryContainer: onTint(base.tertiary),
    );
  }
}

/// Miuix design tokens exposed through [ThemeData.extensions].
@immutable
class MiuixTokens extends ThemeExtension<MiuixTokens> {
  const MiuixTokens({
    required this.brightness,
    required this.glassTint,
    required this.glassTintStrong,
    required this.glassHighlight,
    required this.glassOutline,
    required this.glassRefraction,
    required this.glassShadow,
    required this.navPill,
    required this.navSelected,
    required this.navUnselected,
  });

  factory MiuixTokens._fromScheme(ColorScheme scheme) {
    final dark = scheme.brightness == Brightness.dark;
    final navPill = Color.alphaBlend(
      scheme.primary.withValues(alpha: dark ? 0.32 : 0.16),
      dark ? const Color(0xFF2B2E35) : const Color(0xFFF1F4FA),
    );
    return MiuixTokens(
      brightness: scheme.brightness,
      glassTint: dark ? const Color(0xFF24262B) : Colors.white,
      glassTintStrong: dark ? const Color(0xFF191B1F) : const Color(0xFFEDF1F8),
      glassHighlight: Colors.white.withValues(alpha: dark ? 0.26 : 0.80),
      glassOutline: (dark ? Colors.white : scheme.outline).withValues(
        alpha: dark ? 0.14 : 0.55,
      ),
      glassRefraction: scheme.primary.withValues(alpha: dark ? 0.22 : 0.10),
      glassShadow: Colors.black.withValues(alpha: dark ? 0.42 : 0.13),
      navPill: navPill,
      navSelected: scheme.primary,
      navUnselected: scheme.onSurfaceVariant,
    );
  }

  final Brightness brightness;
  final Color glassTint;
  final Color glassTintStrong;
  final Color glassHighlight;
  final Color glassOutline;
  final Color glassRefraction;
  final Color glassShadow;
  final Color navPill;
  final Color navSelected;
  final Color navUnselected;

  bool get isDark => brightness == Brightness.dark;

  static MiuixTokens of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<MiuixTokens>() ??
        MiuixTokens._fromScheme(theme.colorScheme);
  }

  @override
  MiuixTokens copyWith({
    Brightness? brightness,
    Color? glassTint,
    Color? glassTintStrong,
    Color? glassHighlight,
    Color? glassOutline,
    Color? glassRefraction,
    Color? glassShadow,
    Color? navPill,
    Color? navSelected,
    Color? navUnselected,
  }) {
    return MiuixTokens(
      brightness: brightness ?? this.brightness,
      glassTint: glassTint ?? this.glassTint,
      glassTintStrong: glassTintStrong ?? this.glassTintStrong,
      glassHighlight: glassHighlight ?? this.glassHighlight,
      glassOutline: glassOutline ?? this.glassOutline,
      glassRefraction: glassRefraction ?? this.glassRefraction,
      glassShadow: glassShadow ?? this.glassShadow,
      navPill: navPill ?? this.navPill,
      navSelected: navSelected ?? this.navSelected,
      navUnselected: navUnselected ?? this.navUnselected,
    );
  }

  @override
  MiuixTokens lerp(covariant ThemeExtension<MiuixTokens>? other, double t) {
    if (other is! MiuixTokens) return this;
    return MiuixTokens(
      brightness: t < 0.5 ? brightness : other.brightness,
      glassTint: Color.lerp(glassTint, other.glassTint, t)!,
      glassTintStrong: Color.lerp(glassTintStrong, other.glassTintStrong, t)!,
      glassHighlight: Color.lerp(glassHighlight, other.glassHighlight, t)!,
      glassOutline: Color.lerp(glassOutline, other.glassOutline, t)!,
      glassRefraction: Color.lerp(glassRefraction, other.glassRefraction, t)!,
      glassShadow: Color.lerp(glassShadow, other.glassShadow, t)!,
      navPill: Color.lerp(navPill, other.navPill, t)!,
      navSelected: Color.lerp(navSelected, other.navSelected, t)!,
      navUnselected: Color.lerp(navUnselected, other.navUnselected, t)!,
    );
  }
}
