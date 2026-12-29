part of 'settings_page.dart';

/// Theme colour selector with an inline custom HSV colour picker.
///
/// Keeps the existing system/preset options and adds the "Custom" option. When
/// "Custom" is selected, [CustomColorPanel] is shown below the selector.
class ThemeColorSetting extends StatelessWidget {
  const ThemeColorSetting({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appdata.settings,
      builder: (context, _) {
        final selected = appdata.settings['color'];
        final isCustom = AppThemeColor.isCustomSetting(selected);
        final customColor =
            AppThemeColor.parseCustomColor(
              appdata.settings[AppThemeColor.customColorSettingKey],
            ) ??
            AppThemeColor.defaultCustomColor;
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
              onChanged: () async {
                if (AppThemeColor.isCustomSetting(appdata.settings['color']) &&
                    AppThemeColor.parseCustomColor(
                          appdata.settings[AppThemeColor.customColorSettingKey],
                        ) ==
                        null) {
                  appdata.settings[AppThemeColor.customColorSettingKey] =
                      AppThemeColor.encodeCustomColor(
                        AppThemeColor.defaultCustomColor,
                      );
                  await appdata.saveData();
                }
                await App.init();
                App.forceRebuild();
              },
            ),
            if (isCustom)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: CustomColorPanel(
                  key: const ValueKey('custom_color_panel'),
                  initialColor: customColor,
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Inline HSV picker panel for the custom theme colour.
class CustomColorPanel extends StatefulWidget {
  const CustomColorPanel({super.key, required this.initialColor});

  final Color initialColor;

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
    // Follow external changes (e.g. resetting settings) unless the user is in
    // the middle of dragging the local picker.
    if (oldWidget.initialColor.toARGB32() != widget.initialColor.toARGB32()) {
      _color = widget.initialColor;
    }
  }

  Future<void> _apply(Color color) async {
    if (mounted) setState(() => _color = color);
    appdata.settings[AppThemeColor.customColorSettingKey] =
        AppThemeColor.encodeCustomColor(color);
    await appdata.saveData();
    App.forceRebuild();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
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
            "Drag to pick a color. Release to apply.".tl,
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
            onChangeEnd: _apply,
          ),
        ],
      ),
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
