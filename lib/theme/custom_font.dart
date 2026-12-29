import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/foundation/log.dart';
import 'package:venera/utils/io.dart';

/// A font file selected by the user, before it is copied into app storage.
class CustomFontFile {
  const CustomFontFile({required this.name, required this.bytes});

  /// Original file name, including extension. Shown in settings.
  final String name;

  final Uint8List bytes;
}

/// Picks a font file. Returns `null` when the user cancels.
typedef CustomFontPicker = Future<CustomFontFile?> Function();

enum CustomFontApplyResult { success, cancelled, invalid, failed }

/// Manages the user selected global font.
///
/// The selected font file is copied into `<dataPath>/custom_fonts/` so it
/// stays readable after the picker's temporary access expires (Android SAF
/// content URIs, desktop file renames, etc.). Only the copied relative path
/// and the original display name are persisted in [appdata.settings]:
/// [pathSettingKey] and [nameSettingKey].
///
/// The runtime font family is derived deterministically from the stored path,
/// so the same file registers under the same family after every restart.
class CustomFontManager {
  CustomFontManager._();

  static final CustomFontManager instance = CustomFontManager._();

  static const String pathSettingKey = 'customFontPath';
  static const String nameSettingKey = 'customFontName';

  static const String _fontDir = 'custom_fonts';
  static const String _familyPrefix = 'VeneraCustomFont_';
  static const List<String> allowedExtensions = ['ttf', 'otf'];

  /// Injectable picker, used by tests to avoid the platform file dialog.
  CustomFontPicker? pickerOverride;

  String? _activeFamily;
  String? _activeName;

  /// Font family of the active custom font, or `null` when using the default.
  String? get activeFamily => _activeFamily;

  /// Display name of the active custom font, or `null` when using the default.
  String? get activeName => _activeFamily == null ? null : _activeName;

  bool get hasCustomFont => _activeFamily != null;

  /// Resets runtime state only (used between tests).
  void resetForTest() {
    _activeFamily = null;
    _activeName = null;
    pickerOverride = null;
  }

  /// Returns the family name for a persisted relative font path.
  static String familyForPath(String storedPath) {
    return '$_familyPrefix${_fnv1a32(storedPath)}';
  }

  static String _fnv1a32(String value) {
    var hash = 0x811c9dc5;
    for (final unit in value.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }

  /// Whether [bytes] starts with a known TrueType/OpenType font signature.
  static bool looksLikeFont(Uint8List bytes) {
    if (bytes.length < 4) return false;
    final signature =
        (bytes[0] << 24) | (bytes[1] << 16) | (bytes[2] << 8) | bytes[3];
    return signature == 0x00010000 || // TrueType outlines
        signature == 0x4F54544F || // 'OTTO' CFF outlines
        signature == 0x74727565 || // 'true'
        signature == 0x74746366; // 'ttcf' collection
  }

  static bool _hasAllowedExtension(String name) {
    final extension = p.extension(name).toLowerCase();
    return extension.length > 1 &&
        allowedExtensions.contains(extension.substring(1));
  }

  static String _sanitizeBaseName(String name) {
    final base = p
        .basenameWithoutExtension(name)
        .replaceAll(RegExp(r'[^A-Za-z0-9_.\-]'), '_');
    if (base.isEmpty) return 'font';
    return base.length > 40 ? base.substring(0, 40) : base;
  }

  String _absolutePath(String stored) {
    if (p.isAbsolute(stored)) return stored;
    return FilePath.join(App.dataPath, stored);
  }

  String _fontsDir() => FilePath.join(App.dataPath, _fontDir);

  bool _isInsideFontsDir(String stored) {
    final fontsDir = p.normalize(_fontsDir());
    final abs = p.normalize(_absolutePath(stored));
    return p.isWithin(fontsDir, abs);
  }

  Future<void> _deleteCopiedFont(String? stored) async {
    if (stored == null || stored.isEmpty) return;
    if (!_isInsideFontsDir(stored)) return;
    try {
      await File(_absolutePath(stored)).deleteIgnoreError();
    } catch (_) {
      // Best effort cleanup; the old file being left behind is harmless.
    }
  }

  Future<void> _registerFont(String family, Uint8List bytes) async {
    final loader = FontLoader(family)
      ..addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
    await loader.load();
  }

  Future<void> _clearPersistedSilently() async {
    appdata.settings[pathSettingKey] = '';
    appdata.settings[nameSettingKey] = '';
    _activeFamily = null;
    _activeName = null;
    try {
      await appdata.saveData(false);
    } catch (e) {
      Log.warning('CustomFont', 'Failed to persist cleared font settings: $e');
    }
  }

  /// Loads the persisted custom font on app startup.
  ///
  /// Returns `true` when a custom font is active afterwards. When the file is
  /// missing, unreadable or invalid, the settings are cleared and the app
  /// falls back to the default font without throwing.
  Future<bool> loadSavedFont() async {
    final stored = appdata.settings[pathSettingKey];
    if (stored is! String || stored.isEmpty) {
      _activeFamily = null;
      _activeName = null;
      return false;
    }
    final file = File(_absolutePath(stored));
    if (!_isInsideFontsDir(stored) ||
        !_hasAllowedExtension(stored) ||
        !await file.exists()) {
      Log.warning(
        'CustomFont',
        'Custom font file is missing or unsupported: $stored, falling back to default font',
      );
      await _clearPersistedSilently();
      return false;
    }
    try {
      final bytes = await file.readAsBytes();
      if (!looksLikeFont(bytes)) {
        Log.warning(
          'CustomFont',
          'Custom font file is not a valid font: $stored, falling back to default font',
        );
        await _clearPersistedSilently();
        return false;
      }
      final family = familyForPath(stored);
      await _registerFont(family, bytes);
      final persistedName = appdata.settings[nameSettingKey];
      _activeName = persistedName is String && persistedName.isNotEmpty
          ? persistedName
          : p.basename(stored);
      _activeFamily = family;
      return true;
    } catch (e, s) {
      Log.error('CustomFont', 'Failed to load custom font: $e', s);
      await _clearPersistedSilently();
      return false;
    }
  }

  /// Copies, registers and persists [file] as the active custom font.
  Future<CustomFontApplyResult> importFont(CustomFontFile file) async {
    final extension = p.extension(file.name).toLowerCase();
    if (!_hasAllowedExtension(file.name) || !looksLikeFont(file.bytes)) {
      return CustomFontApplyResult.invalid;
    }

    final oldPath = appdata.settings[pathSettingKey];
    final oldName = appdata.settings[nameSettingKey];
    final oldFamily = _activeFamily;
    final oldActiveName = _activeName;
    File? copiedFile;
    try {
      final dir = Directory(_fontsDir());
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      final uniqueName =
          '${DateTime.now().microsecondsSinceEpoch}_${_sanitizeBaseName(file.name)}$extension';
      final relativePath = p.posix.join(_fontDir, uniqueName);
      copiedFile = File(FilePath.join(_fontsDir(), uniqueName));
      await copiedFile.writeAsBytes(file.bytes, flush: true);

      final family = familyForPath(relativePath);
      await _registerFont(family, file.bytes);

      appdata.settings[pathSettingKey] = relativePath;
      appdata.settings[nameSettingKey] = p.basename(file.name);
      await appdata.saveData();
      _activeFamily = family;
      _activeName = p.basename(file.name);
      if (oldPath is String && oldPath.isNotEmpty && oldPath != relativePath) {
        await _deleteCopiedFont(oldPath);
      }
      return CustomFontApplyResult.success;
    } catch (e, s) {
      Log.error('CustomFont', 'Failed to apply custom font: $e', s);
      if (copiedFile != null) {
        try {
          await copiedFile.deleteIgnoreError();
        } catch (_) {}
      }
      appdata.settings[pathSettingKey] = oldPath ?? '';
      appdata.settings[nameSettingKey] = oldName ?? '';
      _activeFamily = oldFamily;
      _activeName = oldActiveName;
      return CustomFontApplyResult.failed;
    }
  }

  Future<CustomFontFile?> _pickFontFile() async {
    final picker = pickerOverride;
    if (picker != null) return picker();
    final result = await selectFile(ext: allowedExtensions);
    if (result == null) return null;
    try {
      final bytes = await result.readAsBytes();
      return CustomFontFile(name: result.name, bytes: bytes);
    } finally {
      await result.release();
    }
  }

  /// Opens the file picker and applies the selected font.
  Future<CustomFontApplyResult> pickAndApplyFont() async {
    CustomFontFile? picked;
    try {
      picked = await _pickFontFile();
    } catch (e, s) {
      Log.error('CustomFont', 'Failed to pick custom font: $e', s);
      return CustomFontApplyResult.failed;
    }
    if (picked == null) return CustomFontApplyResult.cancelled;
    return importFont(picked);
  }

  /// Removes the custom font and restores the default font.
  Future<void> clearFont() async {
    final stored = appdata.settings[pathSettingKey];
    appdata.settings[pathSettingKey] = '';
    appdata.settings[nameSettingKey] = '';
    _activeFamily = null;
    _activeName = null;
    try {
      await appdata.saveData();
    } catch (e, s) {
      Log.error('CustomFont', 'Failed to persist cleared font: $e', s);
    }
    if (stored is String && stored.isNotEmpty) {
      await _deleteCopiedFont(stored);
    }
  }
}
