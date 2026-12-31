import 'dart:convert';
import 'dart:async';
import 'dart:math' as math;
import 'dart:ffi' show Abi;
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_reorderable_grid_view/widgets/reorderable_builder.dart';
import 'package:url_launcher/url_launcher_string.dart';
import 'package:uuid/uuid.dart';
import 'package:venera/components/app_slider_theme.dart';
import 'package:venera/components/components.dart';
import 'package:venera/components/liquid_glass/liquid_glass_page_transition.dart';
import 'package:venera/components/miuix_gradient_bar.dart';
import 'package:venera/components/app_update_dialog.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/app_page_route.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/foundation/app_update.dart';
import 'package:venera/foundation/update_delta.dart';
import 'package:venera/foundation/update_manifest.dart';
import 'package:venera/foundation/github_update.dart';
import 'package:venera/foundation/guide_document.dart';
import 'package:venera/foundation/auto_page_turning.dart';
import 'package:venera/foundation/battery_optimization.dart';
import 'package:venera/foundation/cache_manager.dart';
import 'package:venera/foundation/comic_source/comic_source.dart';
import 'package:venera/foundation/download_network_guard.dart';
import 'package:venera/foundation/eink_screen.dart';
import 'package:venera/foundation/favorites.dart';
import 'package:venera/foundation/home_layout.dart';
import 'package:venera/foundation/image_enhance_shader.dart';
import 'package:venera/foundation/image_translation/llm_translator.dart';
import 'package:venera/foundation/image_translation/opencode_go.dart';
import 'package:venera/foundation/image_translation/script_translator.dart';
import 'package:venera/foundation/image_translation/pre_translation_tasks.dart';
import 'package:venera/foundation/image_translation/translation_acceleration.dart';
import 'package:venera/foundation/image_translation/translation_config.dart';
import 'package:venera/foundation/image_translation/translation_models.dart';
import 'package:venera/foundation/image_translation/translation_performance_config.dart';
import 'package:venera/foundation/image_translation/translation_service.dart';
import 'package:venera/foundation/image_translation/translation_sources.dart';
import 'package:venera/foundation/image_translation/translation_worker.dart';
import 'package:venera/foundation/image_translation/translation_targets.dart';
import 'package:venera/foundation/import_tasks.dart';
import 'package:venera/foundation/js_engine.dart';
import 'package:venera/foundation/launcher_icon.dart';
import 'package:venera/foundation/local.dart';
import 'package:venera/foundation/log.dart';
import 'package:venera/foundation/session_guard.dart';
import 'package:venera/foundation/native_diagnostics.dart';
import 'package:venera/foundation/portable_storage.dart';
import 'package:venera/foundation/shortcuts.dart';
import 'package:venera/foundation/tray.dart';
import 'package:venera/network/app_dio.dart';
import 'package:venera/network/app_dio_io.dart';
import 'package:venera/network/app_update_download.dart';
import 'package:venera/theme/app_theme_color.dart';
import 'package:venera/theme/color_picker.dart';
import 'package:venera/theme/custom_font.dart';
import 'package:venera/theme/miuix/miuix_shared_motion.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/pages/app_lock_setup.dart';
import 'package:venera/pages/comic_source_page.dart';
import 'package:venera/pages/crash_history_page.dart';
import 'package:venera/pages/diagnostics_page.dart';
import 'package:venera/pages/follow_updates_page.dart';
import 'package:venera/pages/disclaimer.dart';
import 'package:venera/pages/guide_page.dart';
import 'package:venera/pages/settings/image_enhance_preview.dart';
import 'package:venera/pages/settings/sync_config_qr.dart';
import 'package:venera/pages/settings/translation_acceleration_setting.dart';
import 'package:venera/pages/webdav_libraries_page.dart';
import 'package:venera/utils/app_lock.dart';
import 'package:venera/utils/data.dart';
import 'package:venera/utils/data_sync.dart';
import 'package:venera/utils/io.dart';
import 'package:venera/utils/platform_abi.dart';
import 'package:venera/utils/sync_config_transfer.dart';
import 'package:venera/utils/sync_skip.dart';
import 'package:venera/utils/translations.dart';

part 'reader.dart';
part 'translation_guide.dart';
part 'translation_models_settings.dart';
part 'llm_providers_settings.dart';
part 'translation_script_settings.dart';
part 'translation_prompt_settings.dart';
part 'translation_languages_settings.dart';
part 'explore_settings.dart';
part 'setting_components.dart';
part 'appearance_customization.dart';
part 'keyboard_shortcuts_settings.dart';
part 'home_layout.dart';
part 'local_favorites.dart';
part 'app.dart';
part 'data_sync.dart';
part 'cache_directory_settings.dart';
part 'portable_mode_setting.dart';
part 'about.dart';
part 'changelog_page.dart';
part 'network.dart';
part 'debug.dart';
part 'logs_page.dart';
part 'settings_search.dart';
part 'settings_scope.dart';
part 'settings_focus.dart';
part 'settings_layout.dart';

// Keep the original numeric destinations for existing callers and search.
const _settingsCategories = <String>[
  'Appearance & layout',
  'Reading settings',
  'Library & favorites',
  'Sync & data',
  'Browsing & filters',
  'Network',
  'Debug',
  'About & help',
  'AI Translation',
  'Downloads & storage',
  'Privacy & device',
];
const _settingsCategoryIcons = <IconData>[
  Icons.palette_outlined,
  Icons.menu_book_outlined,
  Icons.favorite_border,
  Icons.cloud_outlined,
  Icons.explore_outlined,
  Icons.public,
  Icons.bug_report_outlined,
  Icons.info_outline,
  Icons.translate,
  Icons.download_outlined,
  Icons.shield_outlined,
];
const _settingsDescriptions = [
  'Theme, language and home layout',
  'Page layout, gestures and reading display',
  'Favorite folders and collection behavior',
  'WebDAV, automatic backups and data transfer',
  'Comic lists, sources and content filters',
  'Proxy and DNS connections',
  'Logs and troubleshooting tools',
  'Version, updates and help',
  'Translation services, languages, models and performance',
  'Downloads, folders and cache',
  'App lock, background behavior and shortcuts',
];
const _settingsClusters = <(String, List<int>)>[
  ('Reading experience', [0, 1, 8]),
  ('Content & data', [2, 4, 9, 3]),
  ('More', [5, 10, 7]),
];

class SettingsPage extends StatefulWidget {
  const SettingsPage({this.initialPage = -1, super.key});
  final int initialPage;
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  int currentPage = -1;
  String? _focusTitle;
  String? _focusFallback;
  final _searchController = TextEditingController();
  final _searchFocus = FocusNode();
  String _searchQuery = '';
  bool enableTwoViews = false;
  ColorScheme get colors => context.colorScheme;

  @override
  void initState() {
    super.initState();
    currentPage =
        widget.initialPage >= 0 &&
            widget.initialPage < _settingsCategories.length
        ? widget.initialPage
        : -1;
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      // Use the pane width for foldables and constrained windows.
      enableTwoViews = constraints.maxWidth > 600;
      if (enableTwoViews && currentPage == -1) currentPage = 1;
      return buildSettings();
    },
  );

  Widget buildSettings() => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.keyK, control: true):
          _searchFocus.requestFocus,
      const SingleActivator(LogicalKeyboardKey.keyK, meta: true):
          _searchFocus.requestFocus,
    },
    child: Material(
      color: colors.surface,
      child: enableTwoViews
          ? Row(
              children: [
                SizedBox(width: 232, child: buildLeft()),
                VerticalDivider(
                  width: 1,
                  thickness: 0.7,
                  color: colors.outlineVariant,
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final width =
                          constraints.maxWidth -
                          MediaQuery.paddingOf(context).horizontal;
                      final background = width >= 700
                          ? colors.surface
                          : colors.surfaceContainerLow;
                      return Theme(
                        data: Theme.of(context).copyWith(
                          canvasColor: background,
                          scaffoldBackgroundColor: background,
                          appBarTheme: Theme.of(
                            context,
                          ).appBarTheme.copyWith(backgroundColor: background),
                        ),
                        child: Material(
                          color: background,
                          child: SafeArea(
                            bottom: false,
                            child: _searchQuery.trim().isEmpty
                                ? buildRight()
                                : _buildSettingsSearchResults(
                                    context,
                                    _searchQuery,
                                    _openSettingsResult,
                                  ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            )
          : buildLeft(),
    ),
  );

  Widget buildSearchField() => Padding(
    padding: EdgeInsets.fromLTRB(
      enableTwoViews ? 12 : (isMiuixStyle ? 16 : 20),
      isMiuixStyle && !enableTwoViews ? 8 : 4,
      enableTwoViews ? 12 : (isMiuixStyle ? 16 : 20),
      0,
    ),
    child: TextField(
      controller: _searchController,
      focusNode: _searchFocus,
      style: const TextStyle(fontSize: 14),
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: 'Search settings'.tl,
        prefixIcon: const Icon(Icons.search, size: 20),
        filled: true,
        fillColor: isMiuixStyle && !enableTwoViews
            ? colors.surfaceContainerLow
            : colors.surfaceContainerHighest,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(
            isMiuixStyle ? (enableTwoViews ? 16 : 22) : 10,
          ),
          borderSide: enableTwoViews
              ? BorderSide(color: colors.outlineVariant)
              : (isMiuixStyle
                    ? BorderSide(
                        color: colors.outlineVariant.withValues(alpha: 0.45),
                        width: 0.7,
                      )
                    : BorderSide.none),
        ),
        suffixIcon: _searchQuery.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear'.tl,
                icon: const Icon(Icons.close, size: 18),
                onPressed: () {
                  _searchController.clear();
                  setState(() => _searchQuery = '');
                },
              ),
      ),
      onChanged: (value) => setState(() => _searchQuery = value),
    ),
  );

  Widget buildLeft() {
    if (isMiuixStyle && !enableTwoViews) {
      final media = MediaQuery.of(context);
      final topInset = media.padding.top;
      const headerExtent = 52.0 + 64.0;
      final header = Column(
        children: [
          SizedBox(
            height: 52,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned(
                  left: 4,
                  child: IconButton(
                    tooltip: 'Back'.tl,
                    icon: const Icon(Icons.arrow_back_ios_new_rounded),
                    iconSize: 20,
                    onPressed: context.pop,
                  ),
                ),
                Text(
                  'Settings'.tl,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: colors.onSurface,
                    letterSpacing: 0.2,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 64,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: buildSearchField(),
            ),
          ),
        ],
      );
      final body = _searchQuery.trim().isNotEmpty
          ? _buildSettingsSearchResults(
              context,
              _searchQuery,
              _openSettingsResult,
              topPadding: topInset + headerExtent + 6,
            )
          : buildCategories(topPadding: topInset + headerExtent + 8);
      return Material(
        color: colors.surface,
        child: Stack(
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
                color: colors.surface,
                topInset: topInset,
                extent: headerExtent,
                childHeight: headerExtent,
                child: header,
              ),
            ),
          ],
        ),
      );
    }
    final content = SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              8,
              enableTwoViews ? 8 : 0,
              16,
              enableTwoViews ? 8 : 0,
            ),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Back'.tl,
                  icon: const Icon(Icons.arrow_back),
                  onPressed: context.pop,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Settings'.tl,
                    style: TextStyle(
                      fontSize: enableTwoViews ? 22 : 24,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          buildSearchField(),
          Expanded(
            child: !enableTwoViews && _searchQuery.trim().isNotEmpty
                ? _buildSettingsSearchResults(
                    context,
                    _searchQuery,
                    _openSettingsResult,
                  )
                : buildCategories(),
          ),
        ],
      ),
    );
    if (!isMiuixStyle) {
      return Material(color: colors.surfaceContainerLow, child: content);
    }
    // HyperOS uses a flat canvas so the grouped cards carry the hierarchy.
    // Keep a Material ancestor so list tiles (e.g. search results) paint their
    // ink effects instead of asserting under a bare ColoredBox.
    return Material(color: colors.surface, child: content);
  }

  Widget buildCategories({double? topPadding}) {
    if (isMiuixStyle && !enableTwoViews) {
      return _buildMiuixCategories(topPadding: topPadding ?? 10);
    }
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        enableTwoViews ? 12 : 20,
        0,
        enableTwoViews ? 12 : 20,
        24,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (title, ids) in _settingsClusters) ...[
            Padding(
              padding: EdgeInsets.fromLTRB(
                8,
                !enableTwoViews && title == _settingsClusters.first.$1 ? 8 : 20,
                8,
                9,
              ),
              child: Text(
                title.tl,
                style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
              ),
            ),
            Material(
              color: enableTwoViews ? Colors.transparent : colors.surface,
              borderRadius: BorderRadius.circular(12),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var i = 0; i < ids.length; i++) ...[
                    if (!enableTwoViews && i > 0)
                      Divider(
                        height: 1,
                        thickness: 0.6,
                        indent: 48,
                        color: colors.outlineVariant,
                      ),
                    _categoryTile(ids[i]),
                  ],
                ],
              ),
            ),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 28, 8, 8),
            child: Text(
              'Venera ${App.version}',
              style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }

  /// Grouped large-radius cards modelled after HyperOS / Miuix settings.
  ///
  /// Each cluster sits on the flat canvas as one continuous rounded card with
  /// no dividers. Rows keep both title and supporting description, and the
  /// whole list remains a single scroll view for small screens and large text.
  Widget _buildMiuixCategories({double topPadding = 10}) {
    final cardColor = colors.surfaceContainerLow;
    return ListView(
      padding: EdgeInsets.fromLTRB(16, topPadding, 16, 36),
      children: [
        for (
          var clusterIndex = 0;
          clusterIndex < _settingsClusters.length;
          clusterIndex++
        ) ...[
          Padding(
            padding: EdgeInsets.fromLTRB(8, clusterIndex == 0 ? 2 : 22, 8, 8),
            child: Text(
              _settingsClusters[clusterIndex].$1.tl,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: colors.onSurfaceVariant.withValues(alpha: 0.82),
                letterSpacing: 0.1,
              ),
            ),
          ),
          Material(
            color: cardColor,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              children: [
                for (final id in _settingsClusters[clusterIndex].$2)
                  _buildMiuixCategoryRow(id),
              ],
            ),
          ),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 26, 8, 8),
          child: Text(
            'Venera ${App.version}',
            style: TextStyle(
              fontSize: 12,
              color: colors.onSurfaceVariant.withValues(alpha: 0.75),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMiuixCategoryRow(int id) {
    return Semantics(
      button: true,
      label: _settingsCategories[id].tl,
      child: InkWell(
        key: ValueKey('settings-category-$id'),
        onTap: () => _openSettingsCategory(id),
        borderRadius: BorderRadius.circular(18),
        hoverColor: colors.onSurface.withValues(alpha: 0.05),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 68),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 11, 12, 11),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      MiuixSharedHero(
                        tag: MiuixSharedTags.settingsCategory(id),
                        borderRadius: 0,
                        backgroundColor: Colors.transparent,
                        child: Text(
                          _settingsCategories[id].tl,
                          style: TextStyle(
                            fontSize: 16,
                            height: 1.22,
                            fontWeight: FontWeight.w600,
                            color: colors.onSurface,
                          ),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _settingsDescriptions[id].tl,
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.28,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 22,
                  color: colors.onSurfaceVariant.withValues(alpha: 0.62),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _categoryTile(int id) {
    final selected =
        enableTwoViews && id == (currentPage == 6 ? 7 : currentPage);
    final miuix = isMiuixStyle;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: enableTwoViews ? 2 : 0),
      child: ListTile(
        key: ValueKey('settings-category-$id'),
        dense: enableTwoViews,
        minTileHeight: enableTwoViews ? 44 : 68,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(miuix ? 14 : 9),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12),
        selected: selected,
        selectedColor: miuix ? colors.primary : null,
        selectedTileColor: colors.primaryContainer.withValues(
          alpha: miuix ? 0.72 : 0.45,
        ),
        hoverColor: miuix ? colors.primary.withValues(alpha: 0.08) : null,
        leading: Icon(_settingsCategoryIcons[id], size: 21),
        minLeadingWidth: 21,
        horizontalTitleGap: 11,
        title: Text(
          _settingsCategories[id].tl,
          style: TextStyle(
            fontSize: 14,
            fontWeight: selected && miuix ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
        subtitle: enableTwoViews
            ? null
            : Text(
                _settingsDescriptions[id].tl,
                style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
              ),
        trailing: enableTwoViews
            ? null
            : const Icon(Icons.chevron_right, size: 18),
        onTap: () => _openSettingsCategory(id),
      ),
    );
  }

  void _clearSearch() {
    _searchController.clear();
    _searchFocus.unfocus();
    _searchQuery = '';
  }

  final _rightNavigator = GlobalKey<NavigatorState>();

  /// Replaces the wide-settings detail stack with a side-push transition
  /// instead of recreating the navigator key with a zero-duration route.
  void _replaceWideDestination({
    required int pageIndex,
    String? focusTitle,
    String? fallbackTitle,
  }) {
    final navigator = _rightNavigator.currentState;
    if (navigator == null) return;
    navigator.pushAndRemoveUntil(
      AppPageRoute(
        builder: (_) => _SettingsDetailPage(
          pageIndex: pageIndex,
          focusTitle: focusTitle,
          fallbackTitle: fallbackTitle,
        ),
      ),
      (_) => false,
    );
  }

  void _openSettingsCategory(int id) {
    if (enableTwoViews) {
      setState(() {
        _clearSearch();
        currentPage = id;
        _focusTitle = null;
        _focusFallback = null;
      });
      _replaceWideDestination(pageIndex: id);
    } else {
      _pushSettingsRoute(context, () => _SettingsDetailPage(pageIndex: id));
    }
  }

  void _openSettingsResult(_SettingsSearchEntry entry) {
    if (enableTwoViews) {
      setState(() {
        _clearSearch();
        currentPage = entry.category;
        _focusTitle = entry.targetTitle;
        _focusFallback = entry.fallbackTitle;
      });
      _replaceWideDestination(
        pageIndex: entry.category,
        focusTitle: entry.targetTitle,
        fallbackTitle: entry.fallbackTitle,
      );
    } else {
      _searchFocus.unfocus();
      _pushSettingsRoute(
        context,
        () => _SettingsDetailPage(
          pageIndex: entry.category,
          focusTitle: entry.targetTitle,
          fallbackTitle: entry.fallbackTitle,
        ),
      );
    }
  }

  Widget buildRight() {
    return NavigatorPopHandler(
      // Esc steps back one page. Android's back gesture is left as it was:
      // nested navigators there risk a double pop (#101).
      enabled: App.isDesktop,
      onPopWithResult: (_) => _rightNavigator.currentState?.maybePop(),
      child: Navigator(
        key: _rightNavigator,
        onGenerateRoute: (settings) => AppPageRoute(
          settings: settings,
          builder: (_) => _SettingsDetailPage(
            pageIndex: currentPage,
            focusTitle: _focusTitle,
            fallbackTitle: _focusFallback,
          ),
        ),
      ),
    );
  }
}

class _SettingsDetailPage extends StatelessWidget {
  const _SettingsDetailPage({
    required this.pageIndex,
    this.focusTitle,
    this.fallbackTitle,
  });

  final int pageIndex;
  final String? focusTitle;
  final String? fallbackTitle;

  @override
  Widget build(BuildContext context) {
    final page = _buildPage();
    return Material(
      child: focusTitle == null
          ? page
          : _SettingsDestination(
              title: focusTitle!,
              fallback: fallbackTitle,
              child: page,
            ),
    );
  }

  Widget _buildPage() {
    return switch (pageIndex) {
      0 => const AppSettings(),
      1 => const ReaderSettings(),
      2 => const LocalFavoritesSettings(),
      3 => const DataSyncSettings(),
      4 => const ExploreSettings(),
      5 => const NetworkSettings(),
      6 => const DebugPage(),
      7 => const AboutSettings(),
      8 => const ReaderSettings(translationOnly: true),
      9 => const DataSyncSettings(storageOnly: true),
      10 => const AppSettings(deviceOnly: true),
      _ => throw UnimplementedError(),
    };
  }
}
