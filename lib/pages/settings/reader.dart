part of 'settings_page.dart';

SelectSetting _translationLanguageField({
  required bool target,
  required String? comicId,
  required String? comicSource,
  required ValueChanged<String> onChanged,
}) {
  final config = comicId == null
      ? TranslationConfig.device
      : TranslationConfig.of(comicId, comicSource);
  final key = target
      ? TranslationConfig.targetKeyName
      : TranslationConfig.sourceKeyName;
  final current = target ? config.targetLang : config.sourceLang;
  final options = target
      ? {
          for (final item in TranslationTargets.builtIn.entries)
            item.key: item.value.label.tl,
          for (final item in TranslationTargets.custom) item.code: item.name,
        }
      : {
          'auto': 'Auto detect'.tl,
          for (final item in TranslationSources.builtIn.entries)
            item.key: item.value.tl,
          for (final item in TranslationSources.custom) item.code: item.name,
        };
  // An inherited code can outlive a custom language removed on this device.
  options.putIfAbsent(current, () => current);
  final perComic = appdata.settings.isComicSpecificSettingsEnabled(
    comicId,
    comicSource,
  );
  return SelectSetting(
    title: (target ? 'Target language' : 'Source language').tl,
    settingKey: key,
    optionTranslation: options,
    onChanged: () => onChanged(key),
    comicId: perComic ? comicId : null,
    comicSource: perComic ? comicSource : null,
    useDeviceSettings:
        !perComic && appdata.settings.isDeviceSpecificSettingsEnabled(),
  );
}

/// Goes back one step inside the reader-settings navigator first, and only
/// falls back to closing the enclosing side sheet when already at its root.
VoidCallback? _miuixReaderBack(BuildContext context, VoidCallback? fallback) {
  final navigator = Navigator.of(context);
  if (navigator.canPop()) return () => navigator.maybePop();
  return fallback;
}

/// Keeps settings routes inside the reader's sidebar.
class ReaderSettingsPanel extends StatefulWidget {
  const ReaderSettingsPanel({required this.child, super.key});
  final ReaderSettings child;

  @override
  State<ReaderSettingsPanel> createState() => _ReaderSettingsPanelState();
}

class _ReaderSettingsPanelState extends State<ReaderSettingsPanel> {
  final _navigator = GlobalKey<NavigatorState>();

  void close() => Navigator.of(context).maybePop();

  @override
  Widget build(BuildContext context) => NavigatorPopHandler(
    onPopWithResult: (_) => _navigator.currentState!.pop(),
    child: Navigator(
      key: _navigator,
      onGenerateRoute: (settings) =>
          AppPageRoute<void>(settings: settings, builder: (_) => widget.child),
    ),
  );
}

class ReaderSettings extends StatefulWidget {
  const ReaderSettings({
    super.key,
    this.onChanged,
    this.comicId,
    this.comicSource,
    this.translationOnly = false,
    this.showSearch = false,
    this.currentPageImage,
    this.currentReadingMode,
    this.section,
  });

  final void Function(String key)? onChanged;
  final String? comicId;
  final String? comicSource;
  final bool translationOnly;
  final bool showSearch;
  final String? section;

  /// Caller-owned copy of the page open in the reader, for the image
  /// enhancement preview. Null outside the reader.
  final ImageInfo? Function()? currentPageImage;

  /// The active layout may differ from the saved fallback while adapting.
  final String Function()? currentReadingMode;

  @override
  State<ReaderSettings> createState() => _ReaderSettingsState();
}

class _ReaderSettingsState extends State<ReaderSettings> {
  final _searchController = TextEditingController();
  String _searchQuery = '';
  _SettingsSearchEntry? _searchTarget;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    // The startup probe normally finished long ago; if not, show the ripple
    // rows as soon as it does.
    if (!EinkPanel.rippleProbed) {
      EinkPanel.probeRipple().then((_) => refreshSettings());
    }
  }

  void _setTranslationPreset(String value) {
    var preset = TranslationPerformanceConfig.fromSetting(value);
    TranslationPerformanceConfig.apply(preset);
    setState(() {});
  }

  void _markTranslationCustom(String key) {
    TranslationPerformanceConfig.markCustom(save: false);
    setState(() {});
    widget.onChanged?.call(key);
  }

  /// The value of [key] in this page's scope: the comic's own when opened for a
  /// specific comic with per-comic settings on, then this device's, else global.
  /// Used by conditional rows so they follow the same value the reader reads.
  dynamic _effectiveSetting(String key) {
    if (key == 'readerMode' &&
        _effectiveSetting('adaptiveReading') == true &&
        widget.currentReadingMode != null) {
      return widget.currentReadingMode!();
    }
    final comicId = widget.comicId;
    final sourceKey = widget.comicSource;
    if (comicId != null && sourceKey != null) {
      return appdata.settings.getReaderSetting(comicId, sourceKey, key);
    }
    return appdata.settings.getDeviceReaderSetting(key);
  }

  bool _isChapterCommentsAtEndSupported() {
    final mode = _effectiveSetting('readerMode');
    return _effectiveSetting('showChapterComments') == true &&
        (mode == 'galleryLeftToRight' || mode == 'galleryRightToLeft');
  }

  void refreshSettings() {
    if (mounted) setState(() {});
  }

  /// The source language that applies in this page's scope: the comic's own when
  /// opened for a specific comic with per-comic settings on, otherwise the
  /// device default. Drives the "models ready" summary and the test-translation
  /// target so both describe what this comic will actually use.
  TranslationConfig _effectiveTranslationConfig() {
    var comicId = widget.comicId;
    if (comicId == null) {
      return TranslationConfig.device;
    }
    return TranslationConfig.of(comicId, widget.comicSource);
  }

  String _effectiveSourceLang() => _effectiveTranslationConfig().sourceLang;

  String _effectiveTargetLang() => _effectiveTranslationConfig().targetLang;

  int _customLanguageCount() =>
      TranslationSources.custom.length + TranslationTargets.custom.length;

  Future<void> _openModelSettings({bool languages = false}) async {
    final bubbles = TranslationConfig.bubbleEnhancementEnabled;
    final sourceLang = _effectiveSourceLang();
    await context.to(
      () => languages
          ? TranslationLanguagesPage(sourceLang: sourceLang)
          : TranslationModelsPage(sourceLang: sourceLang),
    );
    if (!mounted) return;
    if (bubbles != TranslationConfig.bubbleEnhancementEnabled) {
      widget.onChanged?.call(TranslationConfig.bubbleEnhancementKey);
    }
    setState(() {});
  }

  /// Summary line for the LLM-providers entry: the active provider's name (or
  /// its URL when unnamed), how many others are configured, or "Not configured".
  String _activeProviderSubtitle() {
    var active = LlmProviderStore.active;
    if (active == null) {
      return "Not configured".tl;
    }
    var label = active.name.isNotEmpty
        ? active.name
        : (active.isPublicFree
              ? "Google Translate".tl
              : (active.url.isNotEmpty ? active.url : "Unnamed provider".tl));
    var count = LlmProviderStore.providers.length;
    if (count > 1) {
      label += " (${"@count configured".tlParams({'count': count})})";
    }
    return label;
  }

  Future<void> _openTranslationGuide() async {
    final bubbles = TranslationConfig.bubbleEnhancementEnabled;
    final changed = await context.to<bool>(
      () => TranslationGuidePage(
        comicId: widget.comicId,
        comicSource: widget.comicSource,
        onLanguageChanged: widget.onChanged,
      ),
    );
    if (!mounted) return;
    if (changed == true) widget.onChanged?.call('enableImageTranslation');
    if (bubbles != TranslationConfig.bubbleEnhancementEnabled) {
      widget.onChanged?.call(TranslationConfig.bubbleEnhancementKey);
    }
    refreshSettings();
  }

  Future<void> _setTranslationGuideVisible(bool show) async {
    final write = TranslationGuidePage.setShowAutomatically(show);
    refreshSettings();
    await write;
  }

  void _writeEffectiveSetting(String key, dynamic value) {
    appdata.settings.setEffectiveReaderSetting(
      widget.comicId,
      widget.comicSource,
      key,
      value,
    );
  }

  void _onShowChapterCommentsChanged() {
    if (_effectiveSetting('showChapterComments') != true) {
      _writeEffectiveSetting('showChapterCommentsAtEnd', false);
      widget.onChanged?.call('showChapterCommentsAtEnd');
    }
    refreshSettings();
    appdata.saveData();
    widget.onChanged?.call('showChapterComments');
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.showSearch) return _buildSettings(context);
    final target = _searchTarget;
    final panel = context.findAncestorStateOfType<_ReaderSettingsPanelState>();
    if (isMiuixStyle) {
      return _buildMiuixSearchPanel(context, panel, target);
    }
    return Column(
      children: [
        Appbar(
          title: Text('Reading settings'.tl),
          leading: panel != null
              ? IconButton(
                  tooltip: 'Back'.tl,
                  icon: const Icon(Icons.arrow_back),
                  onPressed: panel.close,
                )
              : null,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: AppSearchField(
            controller: _searchController,
            hintText: 'Search settings'.tl,
            onChanged: (query) => setState(() {
              _searchQuery = query;
              _searchTarget = null;
            }),
          ),
        ),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: _searchQuery.trim().isNotEmpty
                ? _buildSettingsSearchResults(
                    context,
                    _searchQuery,
                    (entry) {
                      FocusScope.of(context).unfocus();
                      _searchController.clear();
                      setState(() {
                        _searchQuery = '';
                        _searchTarget = entry;
                      });
                    },
                    entries: [
                      if (widget.comicId != null && widget.comicSource != null)
                        const _SettingsSearchEntry(
                          'Enable comic specific settings',
                          1,
                        ),
                      ..._settingsSearchIndex.where(
                        (entry) =>
                            (entry.category == 1 &&
                                (widget.comicId == null ||
                                    entry.title !=
                                        'Enable device specific settings')) ||
                            entry.title == 'AI Translation',
                      ),
                    ],
                  )
                : target == null
                ? Builder(builder: _buildSettings)
                : _SettingsDestination(
                    title: target.targetTitle,
                    fallback: target.fallbackTitle,
                    child: Builder(builder: _buildSettings),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildMiuixSearchPanel(
    BuildContext context,
    _ReaderSettingsPanelState? panel,
    _SettingsSearchEntry? target,
  ) {
    const searchHeaderExtent = _kMiuixSettingsHeaderExtent + 60.0;
    final media = MediaQuery.of(context);
    final contentTop = media.padding.top + searchHeaderExtent;
    final header = Column(
      children: [
        _MiuixReaderTopBar(
          title: 'Reading settings'.tl,
          onBack: _miuixReaderBack(context, panel?.close),
          backTooltip: 'Back'.tl,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
          child: _MiuixReaderSearchField(
            controller: _searchController,
            hintText: 'Search settings'.tl,
            onChanged: (query) => setState(() {
              _searchQuery = query;
              _searchTarget = null;
            }),
          ),
        ),
      ],
    );
    final bodyMedia = media.copyWith(
      padding: media.padding.copyWith(top: contentTop),
    );
    return Theme(
      data: _miuixReaderTheme(context),
      child: _MiuixReaderSurface(
        inSheet: true,
        child: _MiuixGradientHeaderScaffold(
          header: header,
          headerExtent: searchHeaderExtent,
          body: MediaQuery(
            data: bodyMedia,
            child: _searchQuery.trim().isNotEmpty
                ? Padding(
                    padding: EdgeInsets.fromLTRB(12, contentTop + 2, 12, 12),
                    child: _MiuixReaderGlassCard(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: _buildSettingsSearchResults(
                        context,
                        _searchQuery,
                        (entry) {
                          FocusScope.of(context).unfocus();
                          _searchController.clear();
                          setState(() {
                            _searchQuery = '';
                            _searchTarget = entry;
                          });
                        },
                        entries: [
                          if (widget.comicId != null &&
                              widget.comicSource != null)
                            const _SettingsSearchEntry(
                              'Enable comic specific settings',
                              1,
                            ),
                          ..._settingsSearchIndex.where(
                            (entry) =>
                                (entry.category == 1 &&
                                    (widget.comicId == null ||
                                        entry.title !=
                                            'Enable device specific settings')) ||
                                entry.title == 'AI Translation',
                          ),
                        ],
                      ),
                    ),
                  )
                : target == null
                ? Builder(builder: _buildSettings)
                : _SettingsDestination(
                    title: target.targetTitle,
                    fallback: target.fallbackTitle,
                    child: Builder(builder: _buildSettings),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildSettings(BuildContext context) {
    final comicId = widget.comicId;
    final sourceKey = widget.comicSource;
    final key = "$comicId@$sourceKey";
    final isEnabledSpecificSettings =
        comicId != null &&
        appdata.settings.isComicSpecificSettingsEnabled(comicId, sourceKey);
    final useDeviceSpecificSettings =
        !isEnabledSpecificSettings &&
        appdata.settings.isDeviceSpecificSettingsEnabled();
    final selectedSection =
        widget.section ??
        _settingsSectionForTitle(
          widget.translationOnly ? 8 : 1,
          _SettingsJumpScope.targetOf(context),
        );
    final readingMode = SelectSetting(
      title: "Reading mode".tl,
      settingKey: "readerMode",
      optionTranslation: {
        "galleryLeftToRight": "Gallery (Left to Right)".tl,
        "galleryRightToLeft": "Gallery (Right to Left)".tl,
        "galleryTopToBottom": "Gallery (Top to Bottom)".tl,
        "continuousLeftToRight": "Continuous (Left to Right)".tl,
        "continuousRightToLeft": "Continuous (Right to Left)".tl,
        "continuousTopToBottom": "Continuous (Top to Bottom)".tl,
      },
      onChanged: () {
        _writeEffectiveSetting('adaptiveReading', false);
        setState(() {});
        var readerMode = _effectiveSetting('readerMode');
        if (readerMode?.toLowerCase().startsWith('continuous') ?? false) {
          _writeEffectiveSetting('readerScreenPicNumberForLandscape', 1);
          widget.onChanged?.call('readerScreenPicNumberForLandscape');
          _writeEffectiveSetting('readerScreenPicNumberForPortrait', 1);
          widget.onChanged?.call('readerScreenPicNumberForPortrait');
        }
        widget.onChanged?.call("readerMode");
      },
      comicId: isEnabledSpecificSettings ? widget.comicId : null,
      comicSource: isEnabledSpecificSettings ? widget.comicSource : null,
      useDeviceSettings: useDeviceSpecificSettings,
    );
    const guideButtonStyle = ButtonStyle(
      minimumSize: WidgetStatePropertyAll(Size(48, 32)),
      padding: WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      ),
      tapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
    );
    final legacyPage = _SettingsPageView(
      title: widget.translationOnly ? 'AI Translation' : 'Reading settings',
      description: widget.translationOnly
          ? 'Translation services, languages, models and performance'
          : 'Page layout, gestures and reading display',
      section: selectedSection,
      showHeader: !widget.showSearch,
      intro: Material(
        color: isMiuixStyle
            ? Colors.transparent
            : context.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(isMiuixStyle ? 24 : 10),
        child: Column(
          children: [
            if (widget.translationOnly &&
                selectedSection == null &&
                TranslationGuidePage.showAutomatically)
              Material(
                key: const ValueKey('translation-guide-card'),
                color: context.colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(isMiuixStyle ? 20 : 10),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 12, 0),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    children: [
                      Text(
                        'First time translating a comic?'.tl,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: context.colorScheme.onPrimaryContainer,
                        ),
                      ),
                      Wrap(
                        spacing: 4,
                        children: [
                          FilledButton(
                            style: guideButtonStyle,
                            onPressed: _openTranslationGuide,
                            child: Text('Tutorial'.tl),
                          ),
                          Tooltip(
                            message: 'Hide translation guide'.tl,
                            child: TextButton(
                              key: const ValueKey('hide-translation-guide'),
                              style: guideButtonStyle,
                              onPressed: () =>
                                  _setTranslationGuideVisible(false),
                              child: Text('Skip'.tl),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            SwitchListTile(
              dense: true,
              title: Text(
                (comicId != null
                        ? 'Enable comic specific settings'
                        : 'Enable device specific settings')
                    .tl,
                style: const TextStyle(fontSize: 13),
              ),
              subtitle: Text(
                (isEnabledSpecificSettings
                        ? 'Editing settings for this comic'
                        : useDeviceSpecificSettings
                        ? 'Editing settings for this device'
                        : 'Editing global settings')
                    .tl,
                style: const TextStyle(fontSize: 12),
              ),
              value: comicId != null
                  ? isEnabledSpecificSettings
                  : useDeviceSpecificSettings,
              onChanged: (enabled) {
                setState(() {
                  if (comicId != null && sourceKey != null) {
                    appdata.settings.setEnabledComicSpecificSettings(
                      comicId,
                      sourceKey,
                      enabled,
                    );
                  } else {
                    appdata.settings.setEnabledDeviceSpecificSettings(enabled);
                  }
                });
                appdata.saveData();
                widget.onChanged?.call('enabled');
              },
            ),
            if (isEnabledSpecificSettings ||
                (comicId == null && useDeviceSpecificSettings))
              TextButton.icon(
                icon: const Icon(Icons.restart_alt, size: 16),
                label: Text(
                  (isEnabledSpecificSettings
                          ? 'Clear specific reader settings for this comic'
                          : 'Clear specific reader settings for this device')
                      .tl,
                ),
                onPressed: () {
                  setState(() {
                    if (isEnabledSpecificSettings) {
                      appdata.settings.resetComicReaderSettings(key);
                    } else {
                      appdata.settings.resetDeviceReaderSettings();
                    }
                  });
                  appdata.saveData();
                  widget.onChanged?.call('enabled');
                },
              ),
          ],
        ),
      ),
      onOpenSection: (section) async {
        await _pushSettingsRoute(
          context,
          () => ReaderSettings(
            section: section,
            translationOnly: widget.translationOnly,
            comicId: widget.comicId,
            comicSource: widget.comicSource,
            onChanged: widget.onChanged,
            currentPageImage: widget.currentPageImage,
            currentReadingMode: widget.currentReadingMode,
          ),
        );
        refreshSettings();
      },
      sections: [
        if (!widget.translationOnly) ...[
          _SettingsSection(
            title: 'Reading mode',
            icon: Icons.menu_book_outlined,
            common: true,
            children: [
              _SwitchSetting(
                title: 'Adaptive reading mode'.tl,
                subtitle:
                    'Detect page layout from several body images. Strips scroll vertically; uncertain layouts keep the selected mode. Selecting a mode manually turns this off.'
                        .tl,
                settingKey: 'adaptiveReading',
                onChanged: () {
                  refreshSettings();
                  widget.onChanged?.call('adaptiveReading');
                },
                comicId: isEnabledSpecificSettings ? widget.comicId : null,
                comicSource: isEnabledSpecificSettings
                    ? widget.comicSource
                    : null,
                useDeviceSettings: useDeviceSpecificSettings,
              ),
              if (_effectiveSetting('adaptiveReading') == true)
                SelectSetting(
                  title: 'Paged comic reading mode'.tl,
                  settingKey: 'adaptivePagedMode',
                  optionTranslation: readingMode.optionTranslation,
                  onChanged: () {
                    refreshSettings();
                    widget.onChanged?.call('adaptivePagedMode');
                  },
                  comicId: isEnabledSpecificSettings ? widget.comicId : null,
                  comicSource: isEnabledSpecificSettings
                      ? widget.comicSource
                      : null,
                  useDeviceSettings: useDeviceSpecificSettings,
                ),
              if (selectedSection == null)
                _buildReadingModes(readingMode)
              else
                readingMode,
              _SwitchSetting(
                title: "Page animation".tl,
                settingKey: "enablePageAnimation",
                onChanged: () {
                  widget.onChanged?.call("enablePageAnimation");
                },
                comicId: isEnabledSpecificSettings ? widget.comicId : null,
                comicSource: isEnabledSpecificSettings
                    ? widget.comicSource
                    : null,
                useDeviceSettings: useDeviceSpecificSettings,
              ),
              _SwitchSetting(
                title: "Seamless chapter reading".tl,
                subtitle: "Join chapters in continuous reading modes".tl,
                settingKey: "enableContinuousChapterReading",
                onChanged: () {
                  widget.onChanged?.call("enableContinuousChapterReading");
                },
                comicId: isEnabledSpecificSettings ? widget.comicId : null,
                comicSource: isEnabledSpecificSettings
                    ? widget.comicSource
                    : null,
                useDeviceSettings: useDeviceSpecificSettings,
              ),
              if (App.isDesktop)
                _SwitchSetting(
                  title: 'Enter fullscreen when reading starts'.tl,
                  settingKey: 'autoFullscreenOnRead',
                  onChanged: () {
                    widget.onChanged?.call('autoFullscreenOnRead');
                  },
                ),
              _SwitchSetting(
                title: 'Remove from read later when reading starts'.tl,
                settingKey: 'autoRemoveFromReadLater',
                onChanged: () {
                  widget.onChanged?.call('autoRemoveFromReadLater');
                },
              ),
            ],
          ),
          _SettingsSection(
            title: 'Page layout',
            icon: Icons.auto_stories_outlined,
            subtitle:
                '${readingMode.optionTranslation[_effectiveSetting('readerMode')]} · ${'Page arrangement, spacing and wide pages'.tl}',
            children: [
              readingMode,
              if ((_effectiveSetting('readerMode') as String?)?.startsWith(
                    'gallery',
                  ) ??
                  false)
                _SliderSetting(
                  title:
                      "The number of pic in screen for landscape (Only Gallery Mode)"
                          .tl,
                  settingsIndex: "readerScreenPicNumberForLandscape",
                  interval: 1,
                  min: 1,
                  max: 5,
                  onChanged: () {
                    setState(() {});
                    widget.onChanged?.call("readerScreenPicNumberForLandscape");
                  },
                  comicId: isEnabledSpecificSettings ? widget.comicId : null,
                  comicSource: isEnabledSpecificSettings
                      ? widget.comicSource
                      : null,
                  useDeviceSettings: useDeviceSpecificSettings,
                ),
              if ((_effectiveSetting('readerMode') as String?)?.startsWith(
                    'gallery',
                  ) ??
                  false)
                _SliderSetting(
                  title:
                      "The number of pic in screen for portrait (Only Gallery Mode)"
                          .tl,
                  settingsIndex: "readerScreenPicNumberForPortrait",
                  interval: 1,
                  min: 1,
                  max: 5,
                  onChanged: () {
                    widget.onChanged?.call("readerScreenPicNumberForPortrait");
                  },
                  comicId: isEnabledSpecificSettings ? widget.comicId : null,
                  comicSource: isEnabledSpecificSettings
                      ? widget.comicSource
                      : null,
                  useDeviceSettings: useDeviceSpecificSettings,
                ),
              if (((_effectiveSetting('readerMode') as String?)?.startsWith(
                            'gallery',
                          ) ??
                          false) &&
                      ((_effectiveSetting('readerScreenPicNumberForLandscape')
                                  as int?) ??
                              1) >
                          1 ||
                  ((_effectiveSetting('readerScreenPicNumberForPortrait')
                              as int?) ??
                          1) >
                      1)
                _SwitchSetting(
                  title: "Show single image on first page".tl,
                  settingKey: "showSingleImageOnFirstPage",
                  onChanged: () {
                    widget.onChanged?.call("showSingleImageOnFirstPage");
                  },
                  comicId: isEnabledSpecificSettings ? widget.comicId : null,
                  comicSource: isEnabledSpecificSettings
                      ? widget.comicSource
                      : null,
                  useDeviceSettings: useDeviceSpecificSettings,
                ),
              if ((_effectiveSetting('readerMode') as String?)?.startsWith(
                    'gallery',
                  ) ??
                  false)
                _SwitchSetting(
                  title: "Fill screen".tl,
                  subtitle:
                      "Crop image to fill screen instead of letterboxing".tl,
                  settingKey: "galleryFillScreen",
                  onChanged: () {
                    widget.onChanged?.call("galleryFillScreen");
                  },
                  comicId: isEnabledSpecificSettings ? widget.comicId : null,
                  comicSource: isEnabledSpecificSettings
                      ? widget.comicSource
                      : null,
                  useDeviceSettings: useDeviceSpecificSettings,
                ),
              if ((_effectiveSetting('readerMode') as String?)?.startsWith(
                    'gallery',
                  ) ??
                  false)
                SelectSetting(
                  title: "Split wide pages".tl,
                  settingKey: "splitWidePages",
                  optionTranslation: {
                    "off": "Off".tl,
                    "rightFirst": "Right half first".tl,
                    "leftFirst": "Left half first".tl,
                  },
                  help:
                      "Cuts a landscape page, usually two pages scanned as one, down the middle and shows each half on a screen of its own. Only applies with one image per screen. For comics read right to left, choose \"Right half first\"."
                          .tl,
                  onChanged: () {
                    widget.onChanged?.call("splitWidePages");
                  },
                  comicId: isEnabledSpecificSettings ? widget.comicId : null,
                  comicSource: isEnabledSpecificSettings
                      ? widget.comicSource
                      : null,
                  useDeviceSettings: useDeviceSpecificSettings,
                ),
              if ((_effectiveSetting('readerMode') as String?) ==
                  'continuousTopToBottom')
                _SwitchSetting(
                  title: "Center page after turning".tl,
                  subtitle:
                      "Center a short page vertically instead of pinning it to the top"
                          .tl,
                  settingKey: "readerCenterPageOnTurn",
                  onChanged: () {
                    widget.onChanged?.call("readerCenterPageOnTurn");
                  },
                  comicId: isEnabledSpecificSettings ? widget.comicId : null,
                  comicSource: isEnabledSpecificSettings
                      ? widget.comicSource
                      : null,
                  useDeviceSettings: useDeviceSpecificSettings,
                ),
              if ((_effectiveSetting('readerMode') as String?) ==
                  'continuousTopToBottom')
                SelectSetting(
                  title: "Split wide pages".tl,
                  settingKey: "splitWidePages",
                  optionTranslation: {
                    "off": "Off".tl,
                    "rightFirst": "Right half on top".tl,
                    "leftFirst": "Left half on top".tl,
                  },
                  help:
                      "Cuts a landscape page, usually two pages scanned as one, down the middle and stacks the halves so each fills the screen width. For comics read right to left, choose \"Right half on top\"."
                          .tl,
                  onChanged: () {
                    widget.onChanged?.call("splitWidePages");
                  },
                  comicId: isEnabledSpecificSettings ? widget.comicId : null,
                  comicSource: isEnabledSpecificSettings
                      ? widget.comicSource
                      : null,
                  useDeviceSettings: useDeviceSpecificSettings,
                ),
              if ((_effectiveSetting('readerMode') as String?)?.startsWith(
                    'continuous',
                  ) ??
                  false)
                _SliderSetting(
                  title: "Spacing between pages".tl,
                  settingsIndex: "readerPageSpacing",
                  interval: 2,
                  min: 0,
                  max: 50,
                  onChanged: () {
                    widget.onChanged?.call("readerPageSpacing");
                  },
                  comicId: isEnabledSpecificSettings ? widget.comicId : null,
                  comicSource: isEnabledSpecificSettings
                      ? widget.comicSource
                      : null,
                  useDeviceSettings: useDeviceSpecificSettings,
                ),
            ],
          ),
          _SettingsSection(
            title: 'Auto turning & preload',
            icon: Icons.timer_outlined,
            subtitle: 'Automatic page turning, scrolling and image preloading',
            children: [
              readingMode,
              if ((_effectiveSetting('readerMode') as String?)?.startsWith(
                    'continuous',
                  ) ??
                  false)
                SelectSetting(
                  title: "Auto page turning mode".tl,
                  settingKey: "autoPageTurningMode",
                  optionTranslation: {
                    autoTurnModePage: "Turn pages".tl,
                    autoTurnModeScroll: "Scroll".tl,
                  },
                  onChanged: () {
                    setState(() {});
                    widget.onChanged?.call("autoPageTurningMode");
                  },
                  comicId: isEnabledSpecificSettings ? widget.comicId : null,
                  comicSource: isEnabledSpecificSettings
                      ? widget.comicSource
                      : null,
                  useDeviceSettings: useDeviceSpecificSettings,
                ),
              // In scroll mode the interval gives way to a speed.
              if (autoTurnScrolls(
                (_effectiveSetting('readerMode') as String?) ?? '',
                _effectiveSetting('autoPageTurningMode'),
              ))
                _SliderSetting(
                  title: "Auto scroll speed".tl,
                  settingsIndex: "autoScrollSpeed",
                  interval: 1,
                  min: autoScrollSpeedMin.toDouble(),
                  max: autoScrollSpeedMax.toDouble(),
                  onChanged: () {
                    widget.onChanged?.call("autoScrollSpeed");
                  },
                  comicId: isEnabledSpecificSettings ? widget.comicId : null,
                  comicSource: isEnabledSpecificSettings
                      ? widget.comicSource
                      : null,
                  useDeviceSettings: useDeviceSpecificSettings,
                )
              else
                _SliderSetting(
                  title: "Auto page turning interval".tl,
                  settingsIndex: "autoPageTurningInterval",
                  interval: 1,
                  min: autoTurnIntervalMin.toDouble(),
                  max: autoTurnIntervalMax.toDouble(),
                  onChanged: () {
                    setState(() {});
                    widget.onChanged?.call("autoPageTurningInterval");
                  },
                  comicId: isEnabledSpecificSettings ? widget.comicId : null,
                  comicSource: isEnabledSpecificSettings
                      ? widget.comicSource
                      : null,
                  useDeviceSettings: useDeviceSpecificSettings,
                ),
              if ((_effectiveSetting('readerMode') as String?)?.startsWith(
                    'continuous',
                  ) ??
                  false)
                _SliderSetting(
                  title: "Mouse scroll speed".tl,
                  settingsIndex: "readerScrollSpeed",
                  interval: 0.1,
                  min: 0.5,
                  max: 3,
                  onChanged: () {
                    widget.onChanged?.call("readerScrollSpeed");
                  },
                  comicId: isEnabledSpecificSettings ? widget.comicId : null,
                  comicSource: isEnabledSpecificSettings
                      ? widget.comicSource
                      : null,
                  useDeviceSettings: useDeviceSpecificSettings,
                ),
              _SliderSetting(
                title: "Number of images preloaded".tl,
                settingsIndex: "preloadImageCount",
                interval: 1,
                min: 1,
                max: 16,
                comicId: isEnabledSpecificSettings ? widget.comicId : null,
                comicSource: isEnabledSpecificSettings
                    ? widget.comicSource
                    : null,
                useDeviceSettings: useDeviceSpecificSettings,
              ),
            ],
          ),
          _SettingsSection(
            title: 'Gesture settings',
            icon: Icons.touch_app_outlined,
            subtitle:
                (_effectiveSetting('enableTapToTurnPages') != true
                        ? 'Off'
                        : _effectiveSetting('reverseTapToTurnPages') == true
                        ? 'Reverse tap to turn Pages'
                        : 'Tap to turn Pages')
                    .tl,
            children: [
              _PageTurnModeSetting(
                onChanged: (key) {
                  refreshSettings();
                  widget.onChanged?.call(key);
                },
                comicId: isEnabledSpecificSettings ? widget.comicId : null,
                comicSource: isEnabledSpecificSettings
                    ? widget.comicSource
                    : null,
                useDeviceSettings: useDeviceSpecificSettings,
              ),
              _SwitchSetting(
                title: 'Double tap to zoom'.tl,
                settingKey: 'enableDoubleTapToZoom',
                onChanged: () {
                  setState(() {});
                  widget.onChanged?.call('enableDoubleTapToZoom');
                },
                comicId: isEnabledSpecificSettings ? widget.comicId : null,
                comicSource: isEnabledSpecificSettings
                    ? widget.comicSource
                    : null,
                useDeviceSettings: useDeviceSpecificSettings,
              ),
              SelectSetting(
                title: 'Long press action'.tl,
                settingKey: 'longPressAction',
                optionTranslation: {
                  'menu': 'Image actions'.tl,
                  'zoom': 'Zoom image'.tl,
                  'none': 'Not enable'.tl,
                },
                help:
                    'Hold an image still for 0.7 seconds, then release to open the menu. Swipe to cancel. On desktop, right-click the image.'
                        .tl,
                onChanged: () {
                  setState(() {});
                  widget.onChanged?.call('longPressAction');
                },
                comicId: isEnabledSpecificSettings ? widget.comicId : null,
                comicSource: isEnabledSpecificSettings
                    ? widget.comicSource
                    : null,
                useDeviceSettings: useDeviceSpecificSettings,
              ),
              if (App.isMobile &&
                  _effectiveSetting('longPressAction') == 'menu')
                _SwitchSetting(
                  title: 'Vibrate on image long press'.tl,
                  subtitle:
                      'Feel a light vibration when you can release to open the menu.'
                          .tl,
                  settingKey: 'imageMenuHaptics',
                  onChanged: () => widget.onChanged?.call('imageMenuHaptics'),
                  comicId: isEnabledSpecificSettings ? widget.comicId : null,
                  comicSource: isEnabledSpecificSettings
                      ? widget.comicSource
                      : null,
                  useDeviceSettings: useDeviceSpecificSettings,
                ),
              if (_effectiveSetting('longPressAction') == 'zoom')
                SelectSetting(
                  title: "Long press zoom position".tl,
                  settingKey: "longPressZoomPosition",
                  optionTranslation: {
                    "press": "Press position".tl,
                    "center": "Screen center".tl,
                  },
                  comicId: isEnabledSpecificSettings ? widget.comicId : null,
                  comicSource: isEnabledSpecificSettings
                      ? widget.comicSource
                      : null,
                  useDeviceSettings: useDeviceSpecificSettings,
                ),
              if (App.isAndroid || App.isOhos)
                _SwitchSetting(
                  title: 'Turn page by volume keys'.tl,
                  settingKey: 'enableTurnPageByVolumeKey',
                  onChanged: () {
                    widget.onChanged?.call('enableTurnPageByVolumeKey');
                  },
                  comicId: isEnabledSpecificSettings ? widget.comicId : null,
                  comicSource: isEnabledSpecificSettings
                      ? widget.comicSource
                      : null,
                  useDeviceSettings: useDeviceSpecificSettings,
                ),
              if (_effectiveSetting('enableTapToTurnPages') == true)
                _SwitchSetting(
                  title: 'Custom tap-to-turn zones'.tl,
                  subtitle: 'Choose what tapping each screen edge does'.tl,
                  settingKey: 'enableCustomTapZones',
                  onChanged: () {
                    setState(() {});
                    widget.onChanged?.call('enableCustomTapZones');
                  },
                  comicId: isEnabledSpecificSettings ? widget.comicId : null,
                  comicSource: isEnabledSpecificSettings
                      ? widget.comicSource
                      : null,
                  useDeviceSettings: useDeviceSpecificSettings,
                ),
              if (_effectiveSetting('enableTapToTurnPages') == true &&
                  _effectiveSetting('enableCustomTapZones') == true)
                ...[
                  ('tapZoneTop', 'Top edge tap'.tl),
                  ('tapZoneBottom', 'Bottom edge tap'.tl),
                  ('tapZoneLeft', 'Left edge tap'.tl),
                  ('tapZoneRight', 'Right edge tap'.tl),
                ].map(
                  (e) => SelectSetting(
                    title: e.$2,
                    settingKey: e.$1,
                    optionTranslation: {
                      'prev': 'Previous page'.tl,
                      'next': 'Next page'.tl,
                      'none': 'No action'.tl,
                    },
                    onChanged: () {
                      widget.onChanged?.call(e.$1);
                    },
                    comicId: isEnabledSpecificSettings ? widget.comicId : null,
                    comicSource: isEnabledSpecificSettings
                        ? widget.comicSource
                        : null,
                    useDeviceSettings: useDeviceSpecificSettings,
                  ),
                ),
            ],
          ),
          _SettingsSection(
            title: 'Display settings',
            icon: Icons.contrast,
            subtitle:
                '${'Night mode'.tl}: ${(appdata.settings['readerNightMode'] == true ? 'On' : 'Off').tl}',
            children: [
              SelectSetting(
                title: "Reading background color".tl,
                settingKey: "readerBackgroundColor",
                optionTranslation: {
                  "system": "Follow theme".tl,
                  "white": "White".tl,
                  "gray": "Gray".tl,
                  "black": "Black".tl,
                  "sepia": "Sepia".tl,
                  "green": "Eye-care green".tl,
                },
                onChanged: () {
                  widget.onChanged?.call("readerBackgroundColor");
                },
                comicId: isEnabledSpecificSettings ? widget.comicId : null,
                comicSource: isEnabledSpecificSettings
                    ? widget.comicSource
                    : null,
                useDeviceSettings: useDeviceSpecificSettings,
              ),
              _SwitchSetting(
                title: "Night mode".tl,
                subtitle:
                    "Dim the page with a warm overlay to reduce eye strain".tl,
                settingKey: "readerNightMode",
                enabled:
                    appdata.settings['readerNightModeFollowSystem'] != true,
                onChanged: () {
                  setState(() {});
                  widget.onChanged?.call("readerNightMode");
                },
              ),
              _SwitchSetting(
                title: "Follow system dark mode".tl,
                subtitle:
                    "Turn night mode on/off automatically with the system theme"
                        .tl,
                settingKey: "readerNightModeFollowSystem",
                onChanged: () {
                  if (appdata.settings['readerNightModeFollowSystem'] == true) {
                    final isDark =
                        View.of(
                          context,
                        ).platformDispatcher.platformBrightness ==
                        Brightness.dark;
                    appdata.settings['readerNightMode'] = isDark;
                    appdata.saveData();
                    widget.onChanged?.call("readerNightMode");
                  }
                  setState(() {});
                  widget.onChanged?.call("readerNightModeFollowSystem");
                },
              ),
              if (appdata.settings['readerNightMode'] == true ||
                  appdata.settings['readerNightModeFollowSystem'] == true)
                SelectSetting(
                  title: "Night mode color".tl,
                  settingKey: "readerNightModeColor",
                  optionTranslation: {
                    "warm": "Warm".tl,
                    "black": "Black".tl,
                    "red": "Dim red".tl,
                  },
                  onChanged: () {
                    widget.onChanged?.call("readerNightModeColor");
                  },
                ),
              if (appdata.settings['readerNightMode'] == true ||
                  appdata.settings['readerNightModeFollowSystem'] == true)
                _SliderSetting(
                  title: "Night mode intensity".tl,
                  settingsIndex: "readerNightModeIntensity",
                  interval: 0.05,
                  min: 0.1,
                  max: 0.85,
                  onChanged: () {
                    widget.onChanged?.call("readerNightModeIntensity");
                  },
                ),
              _SwitchSetting(
                title: "Display time & battery info in reader".tl,
                settingKey: "enableClockAndBatteryInfoInReader",
                onChanged: () {
                  widget.onChanged?.call("enableClockAndBatteryInfoInReader");
                },
                comicId: isEnabledSpecificSettings ? widget.comicId : null,
                comicSource: isEnabledSpecificSettings
                    ? widget.comicSource
                    : null,
                useDeviceSettings: useDeviceSpecificSettings,
              ),
              _SwitchSetting(
                title: "Show system status bar".tl,
                settingKey: "showSystemStatusBar",
                onChanged: () {
                  widget.onChanged?.call("showSystemStatusBar");
                },
                comicId: isEnabledSpecificSettings ? widget.comicId : null,
                comicSource: isEnabledSpecificSettings
                    ? widget.comicSource
                    : null,
                useDeviceSettings: useDeviceSpecificSettings,
              ),
              if (App.isMobile)
                _SwitchSetting(
                  title: "Keep screen on while reading".tl,
                  settingKey: "readerKeepScreenOn",
                  onChanged: () {
                    widget.onChanged?.call("readerKeepScreenOn");
                  },
                  comicId: isEnabledSpecificSettings ? widget.comicId : null,
                  comicSource: isEnabledSpecificSettings
                      ? widget.comicSource
                      : null,
                  useDeviceSettings: useDeviceSpecificSettings,
                ),
              _SwitchSetting(
                title: "Show Page Number".tl,
                settingKey: "showPageNumberInReader",
                onChanged: () {
                  widget.onChanged?.call("showPageNumberInReader");
                },
                comicId: isEnabledSpecificSettings ? widget.comicId : null,
                comicSource: isEnabledSpecificSettings
                    ? widget.comicSource
                    : null,
                useDeviceSettings: useDeviceSpecificSettings,
              ),
              _SwitchSetting(
                title: "Show Chapter Comments".tl,
                settingKey: "showChapterComments",
                onChanged: _onShowChapterCommentsChanged,
                comicId: isEnabledSpecificSettings ? widget.comicId : null,
                comicSource: isEnabledSpecificSettings
                    ? widget.comicSource
                    : null,
                useDeviceSettings: useDeviceSpecificSettings,
              ),
              _SliderSetting(
                title: "Comment font size".tl,
                settingsIndex: "commentsFontSize",
                interval: 1,
                min: 12,
                max: 24,
                onChanged: () {
                  widget.onChanged?.call("commentsFontSize");
                },
              ),
              if (_isChapterCommentsAtEndSupported())
                _SwitchSetting(
                  title: "Show Comments at Chapter End".tl,
                  settingKey: "showChapterCommentsAtEnd",
                  onChanged: () {
                    widget.onChanged?.call("showChapterCommentsAtEnd");
                  },
                  comicId: isEnabledSpecificSettings ? widget.comicId : null,
                  comicSource: isEnabledSpecificSettings
                      ? widget.comicSource
                      : null,
                  useDeviceSettings: useDeviceSpecificSettings,
                ),
            ],
          ),
          _SettingsSection(
            title: 'Image processing / enhancement',
            icon: Icons.auto_fix_high,
            subtitle: 'Image size, clarity and custom processing',
            children: [
              _SwitchSetting(
                title: 'Limit image width'.tl,
                subtitle: 'When using Continuous(Top to Bottom) mode'.tl,
                settingKey: 'limitImageWidth',
                onChanged: () {
                  setState(() {});
                  widget.onChanged?.call('limitImageWidth');
                },
                comicId: isEnabledSpecificSettings ? widget.comicId : null,
                comicSource: isEnabledSpecificSettings
                    ? widget.comicSource
                    : null,
                useDeviceSettings: useDeviceSpecificSettings,
              ),
              if (_effectiveSetting('limitImageWidth') == true)
                _SliderSetting(
                  title: "Image width (% of screen height)".tl,
                  settingsIndex: 'imageWidthPercent',
                  interval: 5,
                  min: 40,
                  max: 150,
                  onChanged: () {
                    widget.onChanged?.call('imageWidthPercent');
                  },
                  comicId: isEnabledSpecificSettings ? widget.comicId : null,
                  comicSource: isEnabledSpecificSettings
                      ? widget.comicSource
                      : null,
                  useDeviceSettings: useDeviceSpecificSettings,
                ),
              _CallbackSetting(
                title: "Custom Image Processing".tl,
                callback: () => context.to(() => _CustomImageProcessing()),
                actionTitle: "Edit".tl,
              ),
              _SwitchSetting(
                title: "Image enhancement".tl,
                subtitle:
                    "Sharpen blurry images or adjust clarity at render time".tl,
                settingKey: "enableReaderImageEnhance",
                onChanged: () {
                  setState(() {});
                  widget.onChanged?.call("enableReaderImageEnhance");
                },
              ),
              if (appdata.settings['enableReaderImageEnhance'] == true) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: ImageEnhancePreview(
                    pageImage: widget.currentPageImage,
                  ),
                ),
                _SliderSetting(
                  title: "Sharpen strength".tl,
                  settingsIndex: "readerImageEnhanceStrength",
                  interval: 0.1,
                  min: 0.0,
                  max: ImageEnhanceShader.maxStrength,
                  onChanged: () {
                    widget.onChanged?.call("readerImageEnhanceStrength");
                  },
                ),
                _SliderSetting(
                  title: "Clarity".tl,
                  settingsIndex: "readerImageEnhanceClarity",
                  interval: 0.1,
                  min: 0.0,
                  max: 1.0,
                  onChanged: () {
                    widget.onChanged?.call("readerImageEnhanceClarity");
                  },
                ),
                _SliderSetting(
                  title: "Contrast".tl,
                  settingsIndex: "readerImageEnhanceContrast",
                  interval: 0.1,
                  min: 0.0,
                  max: 1.0,
                  onChanged: () {
                    widget.onChanged?.call("readerImageEnhanceContrast");
                  },
                ),
                _SliderSetting(
                  title: "Color vibrance".tl,
                  settingsIndex: "readerImageEnhanceVibrance",
                  interval: 0.1,
                  min: 0.0,
                  max: 1.0,
                  onChanged: () {
                    widget.onChanged?.call("readerImageEnhanceVibrance");
                  },
                ),
              ],
            ],
          ),
          _SettingsSection(
            title: 'Favorites settings',
            icon: Icons.favorite_border,
            subtitle: 'Quick image collection and chapter covers',
            children: [
              _SwitchSetting(
                title: "Also collect chapter cover when collecting image".tl,
                settingKey: "autoFavoriteCover",
                onChanged: () {
                  widget.onChanged?.call("autoFavoriteCover");
                },
                comicId: isEnabledSpecificSettings ? widget.comicId : null,
                comicSource: isEnabledSpecificSettings
                    ? widget.comicSource
                    : null,
                useDeviceSettings: useDeviceSpecificSettings,
              ),
              SelectSetting(
                title: "Quick collect image".tl,
                settingKey: "quickCollectImage",
                optionTranslation: {
                  "No": "Not enable".tl,
                  "DoubleTap": "Double Tap".tl,
                  "Swipe": "Swipe".tl,
                },
                onChanged: () {
                  widget.onChanged?.call("quickCollectImage");
                },
                help:
                    "Swipe left or right when reading vertically, or up or down when reading horizontally, to collect or uncollect the current image. Start away from the screen edges while not zoomed."
                        .tl,
                comicId: isEnabledSpecificSettings ? widget.comicId : null,
                comicSource: isEnabledSpecificSettings
                    ? widget.comicSource
                    : null,
                useDeviceSettings: useDeviceSpecificSettings,
              ),
            ],
          ),
          _SettingsSection(
            title: 'E-ink screen',
            icon: Icons.chrome_reader_mode_outlined,
            subtitle: 'Refresh and page-turn effects for e-ink displays',
            children: [
              _SwitchSetting(
                title: "Full refresh on page turn".tl,
                subtitle:
                    "Briefly fill the screen with a solid color after turning a page to clear ghosting. Gallery modes only"
                        .tl,
                settingKey: "einkFullRefresh",
                onChanged: () => setState(() {}),
              ),
              if (appdata.settings['einkFullRefresh'] == true) ...[
                SelectSetting(
                  title: "Refresh color".tl,
                  settingKey: "einkRefreshColor",
                  optionTranslation: {
                    "white": "White".tl,
                    "black": "Black".tl,
                    "blackThenWhite": "Black, then white".tl,
                  },
                ),
                _SliderSetting(
                  title: "Refresh every N pages".tl,
                  settingsIndex: "einkRefreshInterval",
                  interval: 1,
                  min: 1,
                  max: 10,
                ),
                _SliderSetting(
                  title: "Refresh duration (ms)".tl,
                  settingsIndex: "einkRefreshDuration",
                  interval: 50,
                  min: 50,
                  max: 1000,
                ),
              ],
              if (EinkPanel.rippleSupported) ...[
                _SwitchSetting(
                  title: "Ripple page turn".tl,
                  subtitle:
                      "Use the system ripple effect when turning pages by tap or key in gallery modes. Replaces the page animation"
                          .tl,
                  settingKey: "einkRipplePageTurn",
                  onChanged: () => setState(() {}),
                ),
                if (appdata.settings['einkRipplePageTurn'] == true)
                  SelectSetting(
                    title: "Ripple speed".tl,
                    settingKey: "einkRippleSpeed",
                    optionTranslation: {
                      "slower": "Slower".tl,
                      "standard": "Standard".tl,
                      "faster": "Faster".tl,
                    },
                  ),
              ],
            ],
          ),
          _SettingsSection(
            title: 'Related settings',
            icon: Icons.translate,
            common: true,
            children: [
              _CallbackSetting(
                title: 'AI Translation'.tl,
                subtitle: _activeProviderSubtitle(),
                actionTitle: 'Manage'.tl,
                callback: () => context.to(
                  () => Material(
                    child: ReaderSettings(
                      translationOnly: true,
                      comicId: widget.comicId,
                      comicSource: widget.comicSource,
                      onChanged: widget.onChanged,
                      currentReadingMode: widget.currentReadingMode,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ] else ...[
          _SettingsSection(
            title: 'Translation preferences',
            icon: Icons.translate,
            common: true,
            children: [
              // Translation is per-comic on purpose (it spends tokens): the
              // switch only appears when a specific comic is in context (opened
              // from the reader / detail page), and toggles that comic alone.
              if (widget.comicId != null && widget.comicSource != null)
                ListTile(
                  title: Text("Translate pages while reading".tl),
                  subtitle: Text(
                    "Applies to this comic only. The original shows until a page finishes translating."
                        .tl,
                  ),
                  trailing: Switch(
                    value: ImageTranslationService.isEnabledForComic(
                      widget.comicId!,
                      widget.comicSource!,
                    ),
                    onChanged: (v) async {
                      final changed =
                          await TranslationGuidePage.requestComicChange(
                            context,
                            widget.comicId!,
                            widget.comicSource!,
                            v,
                            onLanguageChanged: widget.onChanged,
                          );
                      if (!mounted) return;
                      refreshSettings();
                      if (changed) {
                        widget.onChanged?.call("enableImageTranslation");
                      }
                    },
                  ),
                )
              else
                ListTile(
                  title: Text("Translate pages while reading".tl),
                  subtitle: Text(
                    "Enable this per comic from its detail page or the in-reader settings."
                        .tl,
                  ),
                  enabled: false,
                ),
              for (final target in [false, true])
                _translationLanguageField(
                  target: target,
                  comicId: comicId,
                  comicSource: sourceKey,
                  onChanged: (key) {
                    refreshSettings();
                    widget.onChanged?.call(key);
                  },
                ),
              SelectSetting(
                title: "Translation scope".tl,
                settingKey: TranslationConfig.scopeKeyName,
                help:
                    "All text includes captions and sound effects. Dialogue only translates text inside speech bubbles."
                        .tl,
                optionTranslation: {
                  "all": "All text".tl,
                  "dialogue": "Dialogue only".tl,
                },
                onChanged: () {
                  setState(() {});
                  widget.onChanged?.call(TranslationConfig.scopeKeyName);
                },
                comicId: isEnabledSpecificSettings ? widget.comicId : null,
                comicSource: isEnabledSpecificSettings
                    ? widget.comicSource
                    : null,
                useDeviceSettings: useDeviceSpecificSettings,
              ),
              SelectSetting(
                title: "Performance mode".tl,
                settingKey: TranslationPerformanceConfig.settingKey,
                optionTranslation: {
                  "saver": "Save resources (low memory)".tl,
                  "balanced": "Balanced (recommended)".tl,
                  "fast": "Fast (more battery)".tl,
                  "custom": "Custom".tl,
                },
                onChanged: () {
                  _setTranslationPreset(
                    '${appdata.settings[TranslationPerformanceConfig.settingKey]}',
                  );
                },
              ),
            ],
          ),
          _SettingsSection(
            title: 'Translation services',
            icon: Icons.cloud_outlined,
            common: true,
            children: [
              _CallbackSetting(
                title: "LLM providers".tl,
                subtitle: _activeProviderSubtitle(),
                actionTitle: "Manage".tl,
                callback: () async {
                  await context.to(() => const LlmProvidersPage());
                  if (mounted) setState(() {});
                },
              ),
              _CallbackSetting(
                title: "Test translation".tl,
                subtitle: "Check the endpoint with a sample line".tl,
                actionTitle: "Test".tl,
                callback: () =>
                    _testTranslationService(context, _effectiveTargetLang()),
              ),
            ],
          ),
          _SettingsSection(
            title: 'Models & languages',
            icon: Icons.language,
            common: true,
            children: [
              _CallbackSetting(
                title: "Custom languages".tl,
                subtitle: _customLanguageCount() == 0
                    ? "Add source or target languages that are not in the list"
                          .tl
                    : "@count added".tlParams({
                        'count': _customLanguageCount(),
                      }),
                actionTitle: "Manage".tl,
                callback: () => _openModelSettings(languages: true),
              ),
              _CallbackSetting(
                title: "Model management".tl,
                subtitle: TranslationModels.isReadyFor(_effectiveSourceLang())
                    ? "Models ready".tl
                    : "Models not downloaded".tl,
                actionTitle: "Manage".tl,
                callback: _openModelSettings,
              ),
              _CallbackSetting(
                title: "Translation prompt".tl,
                subtitle: LlmPromptStore.isCustom ? "Custom".tl : "Built-in".tl,
                actionTitle: "Edit".tl,
                callback: () async {
                  await context.to(() => const TranslationPromptPage());
                  if (mounted) setState(() {});
                },
              ),
            ],
          ),
          _SettingsSection(
            title: 'Advanced translation settings',
            icon: Icons.tune,
            subtitle: 'OCR acceleration, text removal and concurrency',
            children: [
              TranslationAccelerationSetting(
                selected: TranslationAcceleration.selected,
                onChanged: (mode) async {
                  await TranslationAcceleration.select(mode);
                  if (mounted) setState(() {});
                },
              ),
              SelectSetting(
                title: "Text removal".tl,
                settingKey: "imageTranslationInpaintMode",
                help:
                    "Smart erase reconstructs the background around the original strokes. Color patch fills those strokes with a nearby background color."
                        .tl,
                optionTranslation: {
                  "smart": "Smart erase".tl,
                  "patch": "Color patch".tl,
                },
                onChanged: () {
                  setState(() {});
                  widget.onChanged?.call("imageTranslationInpaintMode");
                },
                comicId: isEnabledSpecificSettings ? widget.comicId : null,
                comicSource: isEnabledSpecificSettings
                    ? widget.comicSource
                    : null,
                useDeviceSettings: useDeviceSpecificSettings,
              ),
              _SliderSetting(
                title: "Pages per pre-translation request".tl,
                settingsIndex: "imageTranslationPreBatchPages",
                interval: 1,
                min: 1,
                max: App.isDesktop ? 20 : 8,
                onChanged: () {
                  _markTranslationCustom("imageTranslationPreBatchPages");
                },
              ),
              _SliderSetting(
                title: "OCR parallelism (0 = auto)".tl,
                settingsIndex: "imageTranslationOcrWorkers",
                interval: 1,
                min: 0,
                max: App.isDesktop ? 6 : 2,
                onChanged: () {
                  _markTranslationCustom("imageTranslationOcrWorkers");
                },
              ),
              _SliderSetting(
                title: "Image download concurrency".tl,
                settingsIndex: "imageTranslationImageConcurrency",
                interval: 1,
                min: 1,
                max: App.isDesktop ? 6 : 3,
                onChanged: () {
                  _markTranslationCustom("imageTranslationImageConcurrency");
                },
              ),
              _SliderSetting(
                title: "Translation request concurrency".tl,
                settingsIndex: "imageTranslationLlmConcurrency",
                interval: 1,
                min: 1,
                max: App.isDesktop ? 4 : 3,
                onChanged: () {
                  _markTranslationCustom("imageTranslationLlmConcurrency");
                },
              ),
            ],
          ),
          _SettingsSection(
            title: 'Help & cleanup',
            icon: Icons.help_outline,
            subtitle: 'Translation help and stored results',
            children: [
              _CallbackSetting(
                title: "How AI translation works".tl,
                subtitle: "Setup and usage in plain language".tl,
                actionTitle: "Help".tl,
                callback: _openTranslationGuide,
              ),
              SwitchListTile(
                title: Text('Show translation guide automatically'.tl),
                subtitle: Text(
                  'On this device. You can always open the guide from Help & cleanup.'
                      .tl,
                ),
                value: TranslationGuidePage.showAutomatically,
                onChanged: _setTranslationGuideVisible,
              ),
              _CallbackSetting(
                title: "Clear translation results".tl,
                subtitle:
                    "Deletes all stored page translations and rendered images. Language and glossary learned per comic are kept."
                        .tl,
                actionTitle: "Clear".tl,
                // Confirm first: every cleared page costs tokens to translate
                // again, and the button sits next to ones that only navigate.
                callback: () => showConfirmDialog(
                  context: App.rootContext,
                  title: "Clear translation results".tl,
                  content:
                      "Deletes every stored page translation and rendered image. Translating them again will spend API tokens. Devices syncing translations over WebDAV delete them too."
                          .tl,
                  btnColor: context.colorScheme.error,
                  onConfirm: () async {
                    var removed = await ImageTranslationService.instance
                        .clearAllTranslationCache();
                    // Also drop the pre-translation status the chapter picker
                    // reads from, so cleared results leave no stale ticks.
                    PreTranslationTaskManager.instance.clearAllChapterStatus();
                    if (context.mounted) {
                      context.showMessage(
                        message: "Translation results cleared".tl,
                      );
                    }
                    Log.info(
                      'Image Translation',
                      'Cleared $removed translated pages by user',
                    );
                  },
                ),
              ),
            ],
          ),
        ],
      ],
    );
    return legacyPage;
  }

  Widget _buildReadingModes(SelectSetting setting) => Padding(
    padding: const EdgeInsets.all(14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SettingLabel(
          title: 'Reading mode'.tl,
          keys: const ['readerMode'],
          comicId: setting.comicId,
          sourceKey: setting.comicSource,
          useDeviceSettings: setting.useDeviceSettings,
          onReset: () {
            refreshSettings();
            setting.onChanged?.call();
          },
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) => Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final entry in setting.optionTranslation.entries)
                SizedBox(
                  width: (constraints.maxWidth - 16) / 3,
                  child: _ReadingModeTile(
                    mode: entry.key,
                    label: entry.value,
                    selected: _effectiveSetting('readerMode') == entry.key,
                    onTap: () {
                      _writeEffectiveSetting('readerMode', entry.key);
                      setting.onChanged?.call();
                      appdata.saveData();
                    },
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _ReadingModeTile extends StatelessWidget {
  const _ReadingModeTile({
    required this.mode,
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String mode;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final continuous = mode.startsWith('continuous');
    final vertical = mode.endsWith('TopToBottom');
    final direction = vertical
        ? Icons.arrow_downward
        : mode.endsWith('RightToLeft')
        ? Icons.arrow_back
        : Icons.arrow_forward;
    final miuix = isMiuixStyle;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = selected ? colors.primary : colors.onSurfaceVariant;
    Widget sheet() => Container(
      width: vertical ? 32 : 18,
      height: vertical ? 23 : 38,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        border: Border.all(color: ink.withValues(alpha: 0.65)),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Column(
        children: [
          Expanded(
            child: ColoredBox(
              color: ink.withValues(alpha: 0.14),
              child: const SizedBox.expand(),
            ),
          ),
          const SizedBox(height: 3),
          Expanded(
            flex: 2,
            child: ColoredBox(
              color: ink.withValues(alpha: 0.22),
              child: const SizedBox.expand(),
            ),
          ),
        ],
      ),
    );
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: miuix
            ? selected
                  ? colors.primary.withValues(alpha: dark ? 0.22 : 0.10)
                  : dark
                  ? Colors.white.withValues(alpha: 0.055)
                  : Colors.white.withValues(alpha: 0.72)
            : selected
            ? colors.primaryContainer.withValues(alpha: 0.45)
            : colors.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(miuix ? 18 : 10),
          side: BorderSide(
            color: miuix
                ? selected
                      ? colors.primary.withValues(alpha: 0.65)
                      : dark
                      ? Colors.white.withValues(alpha: 0.08)
                      : colors.outlineVariant.withValues(alpha: 0.45)
                : selected
                ? colors.primary
                : colors.outlineVariant,
            width: miuix ? (selected ? 1.0 : 0.8) : 1.0,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
              child: Column(
                children: [
                  SizedBox(
                    height: 48,
                    child: ClipRect(
                      child: OverflowBox(
                        maxHeight: vertical ? 55 : 48,
                        child: Flex(
                          direction: vertical ? Axis.vertical : Axis.horizontal,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            sheet(),
                            SizedBox(
                              width: continuous ? 2 : 4,
                              height: continuous ? 2 : 4,
                            ),
                            sheet(),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          (continuous ? 'Continuous' : 'Gallery').tl,
                          style: TextStyle(fontSize: 12, color: ink),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      const SizedBox(width: 3),
                      Icon(direction, size: 12, color: ink),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CustomImageProcessing extends StatefulWidget {
  const _CustomImageProcessing();

  @override
  State<_CustomImageProcessing> createState() => __CustomImageProcessingState();
}

class __CustomImageProcessingState extends State<_CustomImageProcessing> {
  var current = '';

  @override
  void initState() {
    super.initState();
    current = appdata.settings['customImageProcessing'];
  }

  @override
  void dispose() {
    appdata.settings['customImageProcessing'] = current;
    appdata.saveData();
    super.dispose();
  }

  int resetKey = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: Appbar(
        title: Text("Custom Image Processing".tl),
        actions: [
          TextButton(
            onPressed: () {
              current = defaultCustomImageProcessing;
              appdata.settings['customImageProcessing'] = current;
              resetKey++;
              setState(() {});
            },
            child: Text("Reset".tl),
          ),
        ],
      ),
      body: Column(
        children: [
          _SwitchSetting(
            title: "Enable".tl,
            settingKey: "enableCustomImageProcessing",
          ),
          Expanded(
            child: Container(
              margin: EdgeInsets.all(8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: context.colorScheme.outlineVariant),
              ),
              child: SizedBox.expand(
                child: CodeEditor(
                  key: ValueKey(resetKey),
                  initialValue: appdata.settings['customImageProcessing'],
                  onChanged: (value) {
                    current = value;
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ===== Miuix / HyperOS settings =====
//
// The legacy material tree above is kept untouched for non-Miuix themes. The
// helpers below render every Miuix settings page (Reading settings and the
// Settings destinations) through the same glass chrome: a circular back
// button, the destination title in the top bar, and grouped glass cards built
// from the existing setting rows / callbacks.

ThemeData _miuixReaderTheme(BuildContext context) {
  final base = Theme.of(context);
  final colors = base.colorScheme;
  final dark = base.brightness == Brightness.dark;
  final titleStyle = base.textTheme.bodyMedium?.copyWith(
    fontSize: 15,
    fontWeight: FontWeight.w500,
    color: colors.onSurface,
    height: 1.25,
  );
  final subtitleStyle = base.textTheme.bodySmall?.copyWith(
    fontSize: 12.5,
    color: colors.onSurfaceVariant,
    height: 1.4,
  );
  final rounded = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(18),
  );
  return base.copyWith(
    splashFactory: NoSplash.splashFactory,
    splashColor: Colors.transparent,
    highlightColor: colors.primary.withValues(alpha: 0.06),
    hoverColor: colors.primary.withValues(alpha: 0.05),
    listTileTheme: ListTileThemeData(
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
      minTileHeight: 58,
      minVerticalPadding: 8,
      horizontalTitleGap: 10,
      iconColor: colors.onSurfaceVariant,
      textColor: colors.onSurface,
      titleTextStyle: titleStyle,
      subtitleTextStyle: subtitleStyle,
      shape: rounded,
      tileColor: Colors.transparent,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return colors.outline;
        if (states.contains(WidgetState.selected)) return Colors.white;
        return dark ? const Color(0xFFD1D1D6) : Colors.white;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return dark
              ? Colors.white.withValues(alpha: 0.10)
              : colors.outlineVariant.withValues(alpha: 0.6);
        }
        if (states.contains(WidgetState.selected)) return colors.primary;
        return dark ? const Color(0xFF39393D) : const Color(0xFFE3E3E8);
      }),
      trackOutlineColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return Colors.transparent;
        return dark
            ? Colors.white.withValues(alpha: 0.10)
            : colors.outlineVariant.withValues(alpha: 0.65);
      }),
      trackOutlineWidth: const WidgetStatePropertyAll(0.8),
      materialTapTargetSize: MaterialTapTargetSize.padded,
    ),
    sliderTheme: base.sliderTheme.copyWith(
      activeTrackColor: colors.primary,
      inactiveTrackColor: dark
          ? Colors.white.withValues(alpha: 0.14)
          : colors.outlineVariant.withValues(alpha: 0.55),
      thumbColor: colors.primary,
      overlayColor: colors.primary.withValues(alpha: 0.12),
      trackHeight: 5,
      thumbShape: const RoundSliderThumbShape(
        enabledThumbRadius: 8,
        elevation: 2,
        pressedElevation: 3,
      ),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 20),
      showValueIndicator: ShowValueIndicator.never,
    ),
    dividerTheme: DividerThemeData(
      color: (dark ? Colors.white : colors.outlineVariant).withValues(
        alpha: dark ? 0.07 : 0.45,
      ),
      thickness: 0.6,
      space: 1,
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: colors.primary,
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        minimumSize: const Size(44, 40),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        tapTargetSize: MaterialTapTargetSize.padded,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        overlayColor: colors.primary.withValues(alpha: 0.08),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: colors.onSurfaceVariant,
        minimumSize: const Size(44, 44),
        tapTargetSize: MaterialTapTargetSize.padded,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        overlayColor: colors.primary.withValues(alpha: 0.08),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: colors.primary,
        foregroundColor: colors.onPrimary,
        elevation: 0,
        minimumSize: const Size(48, 40),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    ),
    popupMenuTheme: base.popupMenuTheme.copyWith(
      color: dark ? const Color(0xFF2A2B2F) : Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shadowColor: Colors.black.withValues(alpha: 0.22),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      textStyle: base.textTheme.bodyMedium?.copyWith(
        fontSize: 14,
        color: colors.onSurface,
      ),
    ),
    bottomSheetTheme: base.bottomSheetTheme.copyWith(
      backgroundColor: dark ? const Color(0xFF1C1C1E) : const Color(0xFFF7F7FA),
      modalBackgroundColor: dark
          ? const Color(0xFF1C1C1E)
          : const Color(0xFFF7F7FA),
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    dialogTheme: base.dialogTheme.copyWith(
      backgroundColor: dark ? const Color(0xFF242428) : Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      titleTextStyle: base.textTheme.titleLarge?.copyWith(
        fontSize: 19,
        fontWeight: FontWeight.w600,
        color: colors.onSurface,
      ),
      contentTextStyle: base.textTheme.bodyMedium?.copyWith(
        fontSize: 14,
        height: 1.5,
        color: colors.onSurfaceVariant,
      ),
    ),
  );
}

/// Glass surface behind the reader settings content. When hosted in a side
/// sheet the rounded corner matches the one used by the sheet itself; full
/// pages and narrow phone layouts stay square so nothing is clipped away.
class _MiuixReaderSurface extends StatelessWidget {
  const _MiuixReaderSurface({required this.child, this.inSheet = false});

  final Widget child;
  final bool inSheet;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final tokens = MiuixTokens.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final radius = inSheet && width > 420 ? 28.0 : 0.0;
    if (isLiquidGlassStyle) {
      // Clean solid page background so glass controls refract and text is clear.
      return ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: ColoredBox(
          color: theme.scaffoldBackgroundColor,
          child: Material(color: Colors.transparent, child: child),
        ),
      );
    }
    final baseColors = dark
        ? <Color>[
            Color.alphaBlend(
              tokens.glassTint.withValues(alpha: 0.82),
              const Color(0xFF141519),
            ),
            Color.alphaBlend(
              tokens.glassTintStrong.withValues(alpha: 0.88),
              const Color(0xFF0D0E10),
            ),
          ]
        : <Color>[
            Colors.white.withValues(alpha: 0.94),
            const Color(0xFFF1F2F6).withValues(alpha: 0.96),
          ];
    return BlurEffect(
      borderRadius: BorderRadius.circular(radius),
      blur: 26,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: baseColors,
          ),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(-0.8, -1.0),
              radius: 1.5,
              colors: dark
                  ? [
                      tokens.glassRefraction.withValues(alpha: 0.20),
                      tokens.glassRefraction.withValues(alpha: 0.04),
                      Colors.transparent,
                    ]
                  : [
                      Colors.white.withValues(alpha: 0.90),
                      tokens.glassRefraction.withValues(alpha: 0.05),
                      Colors.transparent,
                    ],
              stops: const [0.0, 0.45, 1.0],
            ),
          ),
          child: Material(color: Colors.transparent, child: child),
        ),
      ),
    );
  }
}

/// Height of the Miuix settings top bar (back button + title).
const double _kMiuixSettingsHeaderExtent = 56.0;

/// Puts a settings header over a gradient-blur band matching the main page,
/// with the scrollable body flowing behind it so scrolling never hits a hard
/// edge under the bar.
class _MiuixGradientHeaderScaffold extends StatelessWidget {
  const _MiuixGradientHeaderScaffold({
    required this.header,
    required this.body,
    required this.headerExtent,
  });

  final Widget header;
  final Widget body;
  final double headerExtent;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final topInset = media.padding.top;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      children: [
        Positioned.fill(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: body,
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: MiuixGradientTopBar(
            color: dark ? const Color(0xFF141519) : Colors.white,
            topInset: topInset,
            extent: headerExtent,
            childHeight: headerExtent,
            child: header,
          ),
        ),
      ],
    );
  }
}

/// Miuix settings page shell with the same rolling large-title header as the
/// main pages.
///
/// At rest the title is large and left-aligned in a 56dp title band directly
/// below the circular back button. Scrolling the body up shrinks and moves the
/// title into the centre of the action row while the gradient band follows
/// the canonical [MiuixHeaderController] progress. The body starts below the
/// expanded title band, so the top bar's blur never covers the first rows.
class _MiuixRollingSettingsScaffold extends StatefulWidget {
  const _MiuixRollingSettingsScaffold({
    required this.title,
    required this.body,
    this.onBack,
    this.backTooltip = 'Back',
    this.trailing,
    this.heroTag,
  });

  final String title;
  final Widget body;
  final VoidCallback? onBack;
  final String backTooltip;
  final Widget? trailing;
  final Object? heroTag;

  @override
  State<_MiuixRollingSettingsScaffold> createState() =>
      _MiuixRollingSettingsScaffoldState();
}

class _MiuixRollingSettingsScaffoldState
    extends State<_MiuixRollingSettingsScaffold> {
  final MiuixHeaderController _collapse = MiuixHeaderController();

  @override
  void dispose() {
    _collapse.dispose();
    super.dispose();
  }

  Widget _buildHeader(BuildContext context) {
    const barHeight = MiuixGradientBarDefaults.barHeight;
    const titleExtent = MiuixRollingHeaderDefaults.titleExtent;
    final colors = Theme.of(context).colorScheme;
    final safe = MediaQuery.paddingOf(context);
    final systemScaler = MediaQuery.textScalerOf(context);
    final titleScaler = TextScaler.linear(
      math.min(
        systemScaler.scale(MiuixRollingHeaderDefaults.titleFontSize) /
            MiuixRollingHeaderDefaults.titleFontSize,
        1.3,
      ),
    );
    final style = TextStyle(
      color: colors.onSurface,
      fontSize: MiuixRollingHeaderDefaults.titleFontSize,
      fontWeight: FontWeight.w700,
      height: 1.15,
      letterSpacing: -0.3,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final maxTitleWidth = math.max(
          0.0,
          width - safe.left - safe.right - 48,
        );
        final painter = TextPainter(
          text: TextSpan(text: widget.title, style: style),
          maxLines: 1,
          ellipsis: '…',
          textDirection: Directionality.of(context),
          textScaler: titleScaler,
          locale: Localizations.maybeLocaleOf(context),
        )..layout(maxWidth: maxTitleWidth);
        final titleSize = painter.size;
        final expandedCenter = Offset(
          24 + safe.left + titleSize.width / 2,
          barHeight + titleExtent / 2,
        );
        final collapsedCenter = Offset(width / 2, barHeight / 2);
        const collapsedFontScale =
            MiuixRollingHeaderDefaults.collapsedTitleFontSize /
            MiuixRollingHeaderDefaults.titleFontSize;
        final leftReserve = 60 + safe.left;
        final rightReserve = 16 + safe.right;
        final collapsedWidthLimit = math.max(
          0.0,
          width - 2 * math.max(leftReserve, rightReserve),
        );
        final collapsedScale = titleSize.width <= 0
            ? collapsedFontScale
            : math.min(
                collapsedFontScale,
                collapsedWidthLimit / titleSize.width,
              );
        return AnimatedBuilder(
          animation: _collapse.visuals,
          builder: (context, _) {
            final t = _collapse.collapseProgress;
            final overscroll = _collapse.overscrollOffset;
            final center =
                Offset.lerp(expandedCenter, collapsedCenter, t)! +
                Offset(0, overscroll);
            final scale = 1 - (1 - collapsedScale) * t;
            return Stack(
              children: [
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: barHeight,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      10 + safe.left,
                      6,
                      14 + safe.right,
                      6,
                    ),
                    child: Row(
                      children: [
                        if (widget.onBack != null)
                          _MiuixReaderRoundButton(
                            icon: Icons.arrow_back_rounded,
                            tooltip: widget.backTooltip,
                            onTap: widget.onBack!,
                          ),
                        const Spacer(),
                        if (widget.trailing != null) widget.trailing!,
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  top: 0,
                  child: IgnorePointer(
                    child: Transform.translate(
                      offset: center,
                      child: FractionalTranslation(
                        translation: const Offset(-0.5, -0.5),
                        child: RepaintBoundary(
                          child: Transform.scale(
                            scale: scale,
                            alignment: Alignment.center,
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: maxTitleWidth,
                              ),
                              child: MediaQuery(
                                data: MediaQuery.of(
                                  context,
                                ).copyWith(textScaler: titleScaler),
                                child: widget.heroTag == null
                                    ? Text(
                                        widget.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        softWrap: false,
                                        style: style,
                                      )
                                    : MiuixSharedHero(
                                        tag: widget.heroTag!,
                                        borderRadius: 0,
                                        backgroundColor: Colors.transparent,
                                        child: Text(
                                          widget.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          softWrap: false,
                                          style: style,
                                        ),
                                      ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final topInset = media.padding.top;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      children: [
        Positioned.fill(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: MiuixRollingHeaderScope(
              collapse: _collapse,
              pageIndex: 0,
              child: MiuixRollingHeaderScrollListener(child: widget.body),
            ),
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: AnimatedBuilder(
            animation: _collapse.visuals,
            builder: (context, child) {
              return MiuixGradientTopBar(
                color: dark ? const Color(0xFF141519) : Colors.white,
                topInset: topInset,
                extent:
                    MiuixGradientBarDefaults.barHeight +
                    _collapse.contentTopInset,
                overhang: 0,
                progress: _collapse.blurProgress,
                childHeight:
                    MiuixGradientBarDefaults.barHeight +
                    MiuixRollingHeaderDefaults.titleExtent,
                child: child!,
              );
            },
            child: _buildHeader(context),
          ),
        ),
      ],
    );
  }
}

/// Rounded grouped card used for every settings block in the Miuix panel.
class _MiuixReaderGlassCard extends StatelessWidget {
  const _MiuixReaderGlassCard({
    required this.child,
    this.padding = const EdgeInsets.symmetric(vertical: 4),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final tokens = MiuixTokens.of(context);
    if (isLiquidGlassStyle) {
      // Matte solid grouped card per the Liquid Glass contract:
      // glass switches/sliders inside keep full refraction and never nest blur.
      final colors = theme.colorScheme;
      final cardColor = dark
          ? colors.surfaceContainerLow
          : colors.surface;
      return Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          color: cardColor,
          border: Border.all(
            color: dark
                ? Colors.white.withValues(alpha: 0.06)
                : Colors.black.withValues(alpha: 0.05),
            width: 0.8,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          color: Colors.transparent,
          child: Padding(
            padding: EdgeInsets.symmetric(
              vertical: (padding.resolve(Directionality.of(context)).vertical / 2)
                  .clamp(4.0, 10.0),
              horizontal: 14,
            ),
            child: child,
          ),
        ),
      );
    }
    final borderRadius = BorderRadius.circular(26);
    return Container(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        color: dark
            ? const Color(0xFF2A2C32).withValues(alpha: 0.62)
            : Colors.white.withValues(alpha: 0.82),
        border: Border.all(
          color: dark
              ? Colors.white.withValues(alpha: 0.09)
              : Colors.white.withValues(alpha: 0.95),
          width: 0.8,
        ),
        boxShadow: [
          BoxShadow(
            color: dark
                ? Colors.black.withValues(alpha: 0.20)
                : tokens.glassShadow.withValues(alpha: 0.06),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: dark
                ? [
                    Colors.white.withValues(alpha: 0.065),
                    Colors.white.withValues(alpha: 0.015),
                  ]
                : [
                    Colors.white.withValues(alpha: 0.35),
                    Colors.white.withValues(alpha: 0.0),
                  ],
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class _MiuixReaderRoundButton extends StatelessWidget {
  const _MiuixReaderRoundButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    if (isLiquidGlassStyle) {
      return Tooltip(
        message: tooltip,
        child: GlassIconButton(
          icon: Icon(icon, size: 21, color: colors.onSurface),
          onPressed: onTap,
          size: 44,
          iconSize: 21,
          quality: liquidGlassControlQuality(context),
        ),
      );
    }
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: onTap,
            child: Ink(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: dark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.white.withValues(alpha: 0.82),
                border: Border.all(
                  color: dark
                      ? Colors.white.withValues(alpha: 0.10)
                      : Colors.white.withValues(alpha: 0.95),
                  width: 0.8,
                ),
                boxShadow: [
                  BoxShadow(
                    color: dark
                        ? Colors.black.withValues(alpha: 0.25)
                        : colors.primary.withValues(alpha: 0.06),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Center(
                child: Icon(icon, size: 21, color: colors.onSurface),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MiuixReaderTopBar extends StatelessWidget {
  const _MiuixReaderTopBar({
    required this.title,
    this.onBack,
    this.backTooltip = 'Back',
  });

  final String title;
  final VoidCallback? onBack;
  final String backTooltip;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox(
      height: _kMiuixSettingsHeaderExtent,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 6, 14, 6),
        child: Row(
          children: [
            if (onBack != null) ...[
              _MiuixReaderRoundButton(
                icon: Icons.arrow_back_rounded,
                tooltip: backTooltip,
                onTap: onBack!,
              ),
              const SizedBox(width: 8),
            ] else
              const SizedBox(width: 6),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 23,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                  height: 1.2,
                  color: colors.onSurface,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiuixReaderSearchField extends StatelessWidget {
  const _MiuixReaderSearchField({
    required this.controller,
    required this.hintText,
    required this.onChanged,
  });

  final TextEditingController controller;
  final String hintText;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final tokens = MiuixTokens.of(context);
    return Container(
      height: 48,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: dark
            ? Colors.white.withValues(alpha: 0.075)
            : Colors.white.withValues(alpha: 0.80),
        border: Border.all(
          color: dark
              ? Colors.white.withValues(alpha: 0.10)
              : tokens.glassOutline.withValues(alpha: 0.45),
          width: 0.8,
        ),
        boxShadow: [
          BoxShadow(
            color: dark
                ? Colors.black.withValues(alpha: 0.18)
                : colors.primary.withValues(alpha: 0.05),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          const SizedBox(width: 16),
          Icon(Icons.search_rounded, size: 20, color: colors.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              textInputAction: TextInputAction.search,
              style: TextStyle(fontSize: 15, color: colors.onSurface),
              cursorColor: colors.primary,
              decoration: InputDecoration(
                hintText: hintText,
                hintStyle: TextStyle(
                  fontSize: 15,
                  color: colors.onSurfaceVariant.withValues(alpha: 0.8),
                ),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                isCollapsed: true,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
          ListenableBuilder(
            listenable: controller,
            builder: (context, _) => controller.text.isEmpty
                ? const SizedBox(width: 16)
                : IconButton(
                    icon: Icon(
                      Icons.cancel_rounded,
                      size: 19,
                      color: colors.onSurfaceVariant.withValues(alpha: 0.8),
                    ),
                    tooltip: 'Clear'.tl,
                    onPressed: () {
                      controller.clear();
                      onChanged('');
                    },
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 44,
                      height: 44,
                    ),
                  ),
          ),
          const SizedBox(width: 4),
        ],
      ),
    );
  }
}

class _MiuixReaderSectionHeader extends StatelessWidget {
  const _MiuixReaderSectionHeader({required this.title, this.icon});

  final String title;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 16, 10, 8),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(
              icon,
              size: 15,
              color: colors.onSurfaceVariant.withValues(alpha: 0.9),
            ),
            const SizedBox(width: 6),
          ],
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.2,
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiuixReaderIconBadge extends StatelessWidget {
  const _MiuixReaderIconBadge({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: colors.primary.withValues(alpha: dark ? 0.20 : 0.10),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Icon(icon, size: 19, color: colors.primary),
    );
  }
}

bool _miuixReaderIsRowWidget(Widget widget) {
  return widget is ListTile ||
      widget is SwitchListTile ||
      widget is _SwitchSetting ||
      widget is SelectSetting ||
      widget is _SliderSetting ||
      widget is _CallbackSetting ||
      widget is _PageTurnModeSetting ||
      widget is TranslationAccelerationSetting;
}

List<Widget> _miuixReaderRows(BuildContext context, List<Widget> children) {
  final theme = Theme.of(context);
  final dark = theme.brightness == Brightness.dark;
  final dividerColor = (dark ? Colors.white : theme.colorScheme.outlineVariant)
      .withValues(alpha: dark ? 0.07 : 0.45);
  final rows = <Widget>[];
  for (var i = 0; i < children.length; i++) {
    if (i > 0 &&
        _miuixReaderIsRowWidget(children[i - 1]) &&
        _miuixReaderIsRowWidget(children[i])) {
      rows.add(
        Divider(
          height: 1,
          thickness: 0.6,
          indent: 18,
          endIndent: 18,
          color: dividerColor,
        ),
      );
    }
    rows.add(children[i]);
  }
  return rows;
}

class _MiuixReaderSettingsView extends StatelessWidget {
  const _MiuixReaderSettingsView({
    required this.title,
    required this.sections,
    required this.onOpenSection,
    this.description,
    this.section,
    this.intro,
    this.showHeader = true,
  });

  final String title;
  final String? description;
  final List<_SettingsSection> sections;
  final ValueChanged<String> onOpenSection;
  final String? section;
  final Widget? intro;
  final bool showHeader;

  @override
  Widget build(BuildContext context) {
    final theme = _miuixReaderTheme(context);
    return Theme(
      data: theme,
      child: Builder(
        builder: (context) {
          final colors = Theme.of(context).colorScheme;
          final selected = sections
              .where((item) => item.title == section)
              .firstOrNull;
          final detail = selected != null && !selected.common ? selected : null;
          final panel = context
              .findAncestorStateOfType<_ReaderSettingsPanelState>();
          final back = _miuixReaderBack(context, panel?.close);
          final showTopBar = showHeader && back != null;
          final showBigTitle = detail != null
              ? !showTopBar
              : (showHeader && back == null);
          final subtitle = detail?.subtitle ?? description;
          final children = <Widget>[];

          if (showBigTitle) {
            children.add(
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 10, 6, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      (detail?.title ?? title).tl,
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.4,
                        height: 1.2,
                        color: colors.onSurface,
                      ),
                    ),
                    if (subtitle != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          subtitle.tl,
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.4,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
            children.add(const SizedBox(height: 14));
          } else if (showTopBar && subtitle != null) {
            children.add(
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 2, 6, 0),
                child: Text(
                  subtitle.tl,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.4,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            );
            children.add(const SizedBox(height: 10));
          } else {
            children.add(const SizedBox(height: 8));
          }

          if (intro != null) {
            children.add(
              _MiuixReaderGlassCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: intro!,
              ),
            );
            children.add(const SizedBox(height: 16));
          }

          if (detail != null) {
            children.add(
              _MiuixReaderGlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: _miuixReaderRows(context, detail.children),
                ),
              ),
            );
          } else {
            for (final item in sections.where((item) => item.common)) {
              if (item.children.isEmpty) continue;
              children.add(
                _MiuixReaderSectionHeader(
                  title: item.title.tl,
                  icon: item.icon,
                ),
              );
              children.add(
                _MiuixReaderGlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: _miuixReaderRows(context, item.children),
                  ),
                ),
              );
            }
            final more = sections
                .where((item) => !item.common && item.listed)
                .toList();
            if (more.isNotEmpty) {
              children.add(
                _MiuixReaderSectionHeader(
                  title: 'More settings'.tl,
                  icon: Icons.widgets_outlined,
                ),
              );
              children.add(
                _MiuixReaderGlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: _miuixReaderRows(context, [
                      for (final item in more)
                        ListTile(
                          leading: _MiuixReaderIconBadge(icon: item.icon),
                          title: Text(item.title.tl),
                          subtitle: item.subtitle == null
                              ? null
                              : Text(
                                  item.subtitle!.tl,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                ),
                          trailing: Icon(
                            Icons.chevron_right_rounded,
                            size: 20,
                            color: colors.onSurfaceVariant.withValues(
                              alpha: 0.75,
                            ),
                          ),
                          onTap: () => onOpenSection(item.title),
                        ),
                    ]),
                  ),
                ),
              );
            }
          }

          final topInset = MediaQuery.paddingOf(context).top;
          final expandedHeader =
              MiuixGradientBarDefaults.barHeight +
              MiuixRollingHeaderDefaults.titleExtent;
          final contentTop = topInset + (showTopBar ? expandedHeader : 0.0) + 4;
          final scrollView = SmoothCustomScrollView(
            scrollbarTopPadding: 0,
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(12, contentTop, 12, 24),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: children,
                  ),
                ),
              ),
            ],
          );
          if (showTopBar) {
            final sharedTitle = detail?.title ?? title;
            final sharedIndex = _settingsCategories.indexOf(sharedTitle);
            final page = _MiuixReaderSurface(
              child: _MiuixRollingSettingsScaffold(
                title: sharedTitle.tl,
                heroTag: sharedIndex < 0
                    ? null
                    : MiuixSharedTags.settingsCategory(sharedIndex),
                onBack: back,
                backTooltip: 'Back'.tl,
                body: scrollView,
              ),
            );
            return page;
          }
          if (!showHeader) {
            // Rendered inside the search scaffold, which already paints the
            // glass surface and its own top bar.
            return scrollView;
          }
          return _MiuixReaderSurface(child: scrollView);
        },
      ),
    );
  }
}
