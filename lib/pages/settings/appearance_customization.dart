part of 'settings_page.dart';

/// Theme colour selector with an inline custom HSV colour picker.
///
/// Keeps the existing system/preset options and adds the "Custom" option. When
/// "Custom" is selected, [CustomColorPanel] is shown below the selector.
class ThemeColorSetting extends StatefulWidget {
  const ThemeColorSetting({super.key});

  @override
  State<ThemeColorSetting> createState() => _ThemeColorSettingState();
}

class _ThemeColorSettingState extends State<ThemeColorSetting> {
  bool _pickerOpen = false;
  bool _suppressPickerOpen = false;
  Object? _lastSelected;

  @override
  void initState() {
    super.initState();
    _lastSelected = appdata.settings['color'];
    // A saved custom colour must not reopen the picker every time Appearance
    // & Layout is revisited. It opens only when the user actively switches to
    // Custom or taps the Edit action above the saved colour chips.
    _pickerOpen = false;
    appdata.settings.addListener(_handleSettingsChanged);
  }

  @override
  void dispose() {
    appdata.settings.removeListener(_handleSettingsChanged);
    super.dispose();
  }

  void _handleSettingsChanged() {
    final selected = appdata.settings['color'];
    final isCustom = AppThemeColor.isCustomSetting(selected);
    if (!_suppressPickerOpen) {
      if (isCustom &&
          !AppThemeColor.isCustomSetting(_lastSelected)) {
        _pickerOpen = true;
      } else if (!isCustom) {
        _pickerOpen = false;
      }
    }
    _lastSelected = selected;
    if (mounted) setState(() {});
  }

  Future<void> _saveCustomColor(Color color) async {
    final encoded = AppThemeColor.encodeCustomColor(color);
    final existing = AppThemeColor.savedCustomColors(
      appdata.settings[AppThemeColor.customColorsSettingKey],
    );
    _suppressPickerOpen = true;
    appdata.settings[AppThemeColor.customColorSettingKey] = encoded;
    appdata.settings[AppThemeColor.customColorsSettingKey] =
        AppThemeColor.encodeSavedCustomColors([
          color,
          ...existing.where(
            (item) => AppThemeColor.encodeCustomColor(item) != encoded,
          ),
        ]);
    appdata.settings['color'] = AppThemeColor.custom;
    _suppressPickerOpen = false;
    _lastSelected = AppThemeColor.custom;
    if (mounted) {
      setState(() => _pickerOpen = false);
    }
    await appdata.saveData();
    App.forceRebuild();
  }

  Future<void> _selectSavedColor(Color color) async {
    final encoded = AppThemeColor.encodeCustomColor(color);
    _suppressPickerOpen = true;
    appdata.settings[AppThemeColor.customColorSettingKey] = encoded;
    appdata.settings['color'] = AppThemeColor.custom;
    _suppressPickerOpen = false;
    _lastSelected = AppThemeColor.custom;
    await appdata.saveData();
    App.forceRebuild();
    if (mounted) setState(() => _pickerOpen = false);
  }

  Future<void> _deleteSavedColor(Color color) async {
    final encoded = AppThemeColor.encodeCustomColor(color);
    final remaining = AppThemeColor.savedCustomColors(
      appdata.settings[AppThemeColor.customColorsSettingKey],
    ).where((item) => AppThemeColor.encodeCustomColor(item) != encoded).toList();
    final current = AppThemeColor.parseCustomColor(
      appdata.settings[AppThemeColor.customColorSettingKey],
    );
    _suppressPickerOpen = true;
    appdata.settings[AppThemeColor.customColorsSettingKey] =
        AppThemeColor.encodeSavedCustomColors(remaining);
    if (current != null && AppThemeColor.encodeCustomColor(current) == encoded) {
      if (remaining.isNotEmpty) {
        appdata.settings[AppThemeColor.customColorSettingKey] =
            AppThemeColor.encodeCustomColor(remaining.first);
      } else {
        appdata.settings['color'] = AppThemeColor.system;
      }
      _pickerOpen = false;
    }
    _suppressPickerOpen = false;
    _lastSelected = appdata.settings['color'];
    await appdata.saveData();
    App.forceRebuild();
    if (mounted) setState(() {});
  }

  Future<void> _onSelectionChanged() async {
    final isCustom = AppThemeColor.isCustomSetting(appdata.settings['color']);
    if (isCustom &&
        AppThemeColor.parseCustomColor(
              appdata.settings[AppThemeColor.customColorSettingKey],
            ) ==
            null) {
      appdata.settings[AppThemeColor.customColorSettingKey] =
          AppThemeColor.encodeCustomColor(AppThemeColor.defaultCustomColor);
      await appdata.saveData();
    }
    if (mounted) setState(() => _pickerOpen = isCustom);
    App.forceRebuild();
  }

  @override
  Widget build(BuildContext context) {
    final selected = appdata.settings['color'];
    final isCustom = AppThemeColor.isCustomSetting(selected);
    final currentCustom =
        AppThemeColor.parseCustomColor(
          appdata.settings[AppThemeColor.customColorSettingKey],
        ) ??
        AppThemeColor.defaultCustomColor;
    final savedColors = AppThemeColor.savedCustomColors(
      appdata.settings[AppThemeColor.customColorsSettingKey],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SelectSetting(
          title: "Theme Color".tl,
          settingKey: "color",
          optionTranslation: {
            "system": "System".tl,
            "red": "Red".tl,
            "pink": "Pink".tl,
            "purple": "Purple".tl,
            "green": "Green".tl,
            "orange": "Orange".tl,
            "blue": "Blue".tl,
            "yellow": "Yellow".tl,
            "cyan": "Cyan".tl,
            "custom": "Custom".tl,
          },
          onChanged: _onSelectionChanged,
        ),
        if (savedColors.isNotEmpty || (isCustom && !_pickerOpen))
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        "Saved colors".tl,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: context.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    if (isCustom && !_pickerOpen)
                      IconButton(
                        key: const ValueKey('custom_color_edit'),
                        tooltip: "Edit".tl,
                        visualDensity: VisualDensity.compact,
                        iconSize: 18,
                        icon: const Icon(Icons.tune_rounded),
                        onPressed: () => setState(() => _pickerOpen = true),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final color in savedColors)
                      _SavedThemeColorChip(
                        color: color,
                        selected:
                            isCustom &&
                            AppThemeColor.encodeCustomColor(color) ==
                                AppThemeColor.encodeCustomColor(currentCustom),
                        onSelect: () => _selectSavedColor(color),
                        onDelete: () => _deleteSavedColor(color),
                      ),
                  ],
                ),
              ],
            ),
          ),
        if (isCustom && _pickerOpen)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: CustomColorPanel(
              key: const ValueKey('custom_color_panel'),
              initialColor: currentCustom,
              onSave: _saveCustomColor,
            ),
          ),
      ],
    );
  }
}

class _SavedThemeColorChip extends StatelessWidget {
  const _SavedThemeColorChip({
    required this.color,
    required this.selected,
    required this.onSelect,
    required this.onDelete,
  });

  final Color color;
  final bool selected;
  final VoidCallback onSelect;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final checkColor =
        ThemeData.estimateBrightnessForColor(color) == Brightness.dark
        ? Colors.white
        : Colors.black;
    return Material(
      color: scheme.surfaceContainerLow,
      shape: StadiumBorder(
        side: BorderSide(
          color: selected
              ? scheme.primary
              : scheme.outlineVariant.withValues(alpha: 0.55),
          width: selected ? 1.4 : 0.8,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(5, 4, 2, 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              key: ValueKey(
                'saved_theme_color_${AppThemeColor.encodeCustomColor(color)}',
              ),
              customBorder: const CircleBorder(),
              onTap: onSelect,
              child: Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: scheme.surface.withValues(alpha: 0.9),
                    width: 1.5,
                  ),
                ),
                child: selected
                    ? Icon(Icons.check_rounded, size: 15, color: checkColor)
                    : null,
              ),
            ),
            const SizedBox(width: 2),
            Tooltip(
              message: "Delete".tl,
              child: InkWell(
                key: ValueKey(
                  'delete_theme_color_${AppThemeColor.encodeCustomColor(color)}',
                ),
                customBorder: const CircleBorder(),
                onTap: onDelete,
                child: SizedBox(
                  width: 26,
                  height: 26,
                  child: Icon(
                    Icons.close_rounded,
                    size: 15,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Inline HSV picker panel for the custom theme colour.
class CustomColorPanel extends StatefulWidget {
  const CustomColorPanel({
    super.key,
    required this.initialColor,
    required this.onSave,
  });

  final Color initialColor;
  final ValueChanged<Color> onSave;

  @override
  State<CustomColorPanel> createState() => _CustomColorPanelState();
}

class _CustomColorPanelState extends State<CustomColorPanel> {
  late Color _color;

  @override
  void initState() {
    super.initState();
    _color = widget.initialColor;
  }

  @override
  void didUpdateWidget(covariant CustomColorPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Follow external changes (e.g. switching saved colors) unless the user is
    // in the middle of dragging the local picker.
    if (oldWidget.initialColor.toARGB32() != widget.initialColor.toARGB32()) {
      _color = widget.initialColor;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final content = Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            "Custom theme color".tl,
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            "Drag to pick a color, then tap Save.".tl,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontSize: 12.5,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 12),
          AppColorPicker(
            initialColor: _color,
            onChanged: (color) {
              if (mounted) setState(() => _color = color);
            },
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              key: const ValueKey('custom_color_save'),
              onPressed: () => widget.onSave(_color),
              icon: const Icon(Icons.check_rounded, size: 18),
              label: Text("Save".tl),
            ),
          ),
        ],
      ),
    );

    if (isLiquidGlassStyle) {
      return GlassContainer.card(
        surfaceStyle: kLiquidGlassCardSurfaceStyle,
        color: scheme.surfaceContainerLow,
        shape: const LiquidRoundedRectangle(borderRadius: 20),
        padding: EdgeInsets.zero,
        clipBehavior: Clip.none,
        child: content,
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.6),
          width: 0.8,
        ),
      ),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: content.child,
    );
  }
}

/// Settings row for the app-wide custom font.
///
/// Selecting a font copies it into app storage and registers it with a
/// [FontLoader]; clearing restores the default font. The row shows the
/// original file name as the current selection.
class CustomFontSetting extends StatefulWidget {
  const CustomFontSetting({super.key});

  @override
  State<CustomFontSetting> createState() => _CustomFontSettingState();
}

class _CustomFontSettingState extends State<CustomFontSetting> {
  bool _busy = false;

  Future<void> _selectFont() async {
    if (_busy) return;
    setState(() => _busy = true);
    final result = await CustomFontManager.instance.pickAndApplyFont();
    if (!mounted) return;
    setState(() => _busy = false);
    switch (result) {
      case CustomFontApplyResult.success:
        App.forceRebuild();
        context.showMessage(message: "Font applied".tl);
      case CustomFontApplyResult.invalid:
        context.showMessage(message: "Invalid font file".tl);
      case CustomFontApplyResult.failed:
        context.showMessage(message: "Failed to apply font".tl);
      case CustomFontApplyResult.cancelled:
        // User cancelled the picker: keep everything unchanged, no error.
        break;
    }
  }

  Future<void> _clearFont() async {
    if (_busy) return;
    setState(() => _busy = true);
    await CustomFontManager.instance.clearFont();
    if (!mounted) return;
    setState(() => _busy = false);
    App.forceRebuild();
    context.showMessage(message: "Restored default font".tl);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appdata.settings,
      builder: (context, _) {
        final manager = CustomFontManager.instance;
        final activeName = manager.activeName;
        final hasCustom = manager.hasCustomFont;
        final scheme = context.colorScheme;
        return ListTile(
          key: const ValueKey('custom_font_setting'),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 2,
          ),
          title: Text("Custom Font".tl),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              activeName ?? "Default font".tl,
              key: const ValueKey('custom_font_status'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: hasCustom ? scheme.primary : scheme.onSurfaceVariant,
                fontWeight: hasCustom ? FontWeight.w600 : null,
                fontSize: 12.5,
              ),
            ),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (hasCustom)
                IconButton(
                  key: const ValueKey('custom_font_clear'),
                  tooltip: "Clear".tl,
                  iconSize: 20,
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close_rounded),
                  onPressed: _busy ? null : _clearFont,
                ),
              const SizedBox(width: 4),
              OutlinedButton(
                key: const ValueKey('custom_font_select'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: _busy ? null : _selectFont,
                child: _busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text("Select file".tl),
              ),
            ],
          ),
        );
      },
    );
  }
}
