import 'package:flutter/material.dart';

/// Theme color setting helpers.
///
/// Persisted values:
/// - [system] for dynamic system color (or the platform default when dynamic
///   color is unavailable).
/// - One of the preset keys in [presets] (red, pink, ...).
/// - [custom] to use the user picked color stored in [customColorSettingKey].
class AppThemeColor {
  const AppThemeColor._();

  static const String system = 'system';
  static const String custom = 'custom';
  static const String customColorSettingKey = 'customThemeColor';
  static const String customColorsSettingKey = 'customThemeColors';

  /// Default color used when [custom] is selected before the user picks one.
  static const Color defaultCustomColor = Color(0xFF2196F3);

  /// Preset colors shown in the "Theme Color" selector.
  static const Map<String, Color> presets = {
    'red': Colors.red,
    'pink': Colors.pink,
    'purple': Colors.purple,
    'green': Colors.green,
    'orange': Colors.orange,
    'blue': Colors.blue,
    'yellow': Colors.yellow,
    'cyan': Colors.cyan,
  };

  static bool isSystemSetting(Object? value) => value == system;

  static bool isCustomSetting(Object? value) => value == custom;

  /// Resolves the theme primary seed color from the persisted settings.
  ///
  /// Unknown or malformed values fall back to [fallback] so corrupted data or
  /// values synced from an older build never break theming.
  static Color resolve({
    required Object? colorSetting,
    required Object? customColor,
    Color fallback = Colors.blue,
  }) {
    if (colorSetting == custom) {
      return parseCustomColor(customColor) ?? defaultCustomColor;
    }
    if (colorSetting is String) {
      final preset = presets[colorSetting];
      if (preset != null) return preset;
    }
    return fallback;
  }

  /// Decodes the saved custom theme colors list, dropping malformed entries
  /// and duplicates while preserving the user's saved order.
  static List<Color> savedCustomColors(Object? raw) {
    if (raw is! List) return const [];
    final seen = <int>{};
    final colors = <Color>[];
    for (final entry in raw) {
      final color = parseCustomColor(entry);
      if (color == null) continue;
      final value = encodeCustomColor(color);
      if (seen.add(value)) colors.add(color);
    }
    return colors;
  }

  /// Encodes saved custom theme colors for persistence.
  static List<int> encodeSavedCustomColors(Iterable<Color> colors) {
    final seen = <int>{};
    return [
      for (final color in colors)
        if (seen.add(encodeCustomColor(color))) encodeCustomColor(color),
    ];
  }

  /// Parses a persisted custom color.
  ///
  /// Accepts an ARGB/RGB integer, a hex string (`#RRGGBB`, `#AARRGGBB`,
  /// `0x...` or a decimal string), or a `[r, g, b]` / `[r, g, b, a]` list.
  /// Returns `null` when the value cannot be parsed. The alpha channel is
  /// always normalized to opaque because the color is used as a theme seed.
  static Color? parseCustomColor(Object? raw) {
    Color? parsed;
    if (raw is Color) {
      parsed = raw;
    } else if (raw is num) {
      parsed = Color(raw.toInt() & 0xFFFFFFFF);
    } else if (raw is String) {
      var text = raw.trim();
      var prefixed = false;
      if (text.startsWith('#')) {
        text = text.substring(1);
        prefixed = true;
      } else if (text.startsWith('0x') || text.startsWith('0X')) {
        text = text.substring(2);
        prefixed = true;
      }
      if (prefixed) {
        if (text.length == 6) {
          text = 'FF$text';
        }
        if (text.length == 8) {
          final value = int.tryParse(text, radix: 16);
          if (value != null) parsed = Color(value);
        }
      } else if (RegExp(r'^\d+$').hasMatch(text)) {
        final value = int.tryParse(text);
        if (value != null) parsed = Color(value & 0xFFFFFFFF);
      } else if (text.length == 6 || text.length == 8) {
        final value = int.tryParse(
          text.length == 6 ? 'FF$text' : text,
          radix: 16,
        );
        if (value != null) parsed = Color(value);
      }
    } else if (raw is List &&
        (raw.length == 3 || raw.length == 4) &&
        raw.every((element) => element is num)) {
      final values = [
        for (final element in raw) (element as num).toInt().clamp(0, 255),
      ];
      parsed = values.length == 3
          ? Color.fromARGB(255, values[0], values[1], values[2])
          : Color.fromARGB(values[3], values[0], values[1], values[2]);
    }
    if (parsed == null) return null;
    return parsed.withValues(alpha: 1.0);
  }

  /// Encodes a color for persistence as an opaque ARGB integer.
  static int encodeCustomColor(Color color) {
    return color.withValues(alpha: 1.0).toARGB32();
  }
}
