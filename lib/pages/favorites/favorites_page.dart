import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_reorderable_grid_view/entities/reorderable_animation_config.dart';
import 'package:flutter_reorderable_grid_view/widgets/reorderable_builder.dart';
import 'package:flutter_miuix/miuix.dart' as fm;
import 'package:venera/components/components.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/foundation/comic_collection_store.dart';
import 'package:venera/foundation/comic_source/comic_source.dart';
import 'package:venera/foundation/comic_type.dart';
import 'package:venera/foundation/consts.dart';
import 'package:venera/foundation/favorites.dart';
import 'package:venera/foundation/favorites_meta.dart';
import 'package:venera/foundation/history.dart';
import 'package:venera/foundation/history_tasks.dart';
import 'package:venera/foundation/local.dart';
import 'package:venera/foundation/log.dart';
import 'package:venera/foundation/related_source_tasks.dart';
import 'package:venera/foundation/res.dart';
import 'package:venera/network/download.dart';
import 'package:venera/network/cache.dart';
import 'package:venera/pages/comic_details_page/comic_page.dart';
import 'package:venera/pages/reader/reader.dart';
import 'package:venera/pages/settings/settings_page.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/ext.dart';
import 'package:venera/utils/io.dart';
import 'package:venera/utils/opencc.dart';
import 'package:venera/utils/tags_translation.dart';
import 'package:venera/utils/translations.dart';

part 'favorite_actions.dart';
part 'folder_actions.dart';
part 'folder_widgets.dart';
part 'miuix_favorites_bar.dart';
part 'side_bar.dart';
part 'local_favorites_page.dart';
part 'local_favorites_page/actions.dart';
part 'local_favorites_page/reorder_comics_page.dart';
part 'local_favorites_page/select_update_page_num.dart';
part 'local_favorites_page/filter_dialog.dart';
part 'network_favorites_page.dart';

const _kLeftBarWidth = 280.0;

/// The folder list docks beside the content only when the content keeps at
/// least this much width; otherwise it opens as a drawer.
const _kMinDockedContentWidth = 600.0;

class FavoritesPage extends StatefulWidget {
  const FavoritesPage({super.key});

  @override
  State<FavoritesPage> createState() => _FavoritesPageState();
}

/// The local "All" entry, exposed for tests.
@visibleForTesting
const localAllFolderLabel = _localAllFolderLabel;

/// Restores the persisted favorites selection.
///
/// A stale local folder (deleted on this or another device) falls back to
/// "unselected", but the "All" entry is a sentinel rather than a real folder
/// table, so it never appears in [LocalFavoritesManager.folderNames] and must
/// be exempt from that check.
@visibleForTesting
({String? folder, bool isNetwork}) restoreFavoriteFolder(
  dynamic persisted,
  bool Function(String folder) localFolderExists,
) {
  if (persisted is! Map) return (folder: null, isNetwork: false);
  var name = persisted['name'];
  var folder = name is String ? name : null;
  var isNetwork = persisted['isNetwork'] == true;
  if (folder != null &&
      !isNetwork &&
      folder != _localAllFolderLabel &&
      !localFolderExists(folder)) {
    return (folder: null, isNetwork: false);
  }
  return (folder: folder, isNetwork: isNetwork);
}

/// Where the folder list sits for the current window width.
class _FavoritesLayout extends InheritedWidget {
  const _FavoritesLayout({
    required this.docked,
    required this.canDock,
    required super.child,
  });

  /// Shown beside the content.
  final bool docked;

  /// The window leaves room for it beside the content; when it doesn't, the
  /// list opens as a drawer instead.
  final bool canDock;

  static _FavoritesLayout? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_FavoritesLayout>();

  static bool isDocked(BuildContext context) => of(context)?.docked ?? false;

  @override
  bool updateShouldNotify(_FavoritesLayout oldWidget) =>
      docked != oldWidget.docked || canDock != oldWidget.canDock;
}

class _FavoritesPageState extends State<FavoritesPage> {
  String? folder;

  bool isNetwork = false;

  /// Local folders whose subfolders the folder list shows.
  final expandedFolders = <String>{};

  /// Hidden by the user. Only applies where the list fits beside the content;
  /// a narrow window always uses the drawer.
  bool sidebarHidden = false;

  /// Fractional page index of the local folder pager. The Liquid Glass capsule
  /// row listens to this so its indicator follows a horizontal folder swipe in
  /// the same frame as the folder page, matching Discover/Categories.
  final ValueNotifier<double> folderPagePosition = ValueNotifier(0.0);

  /// Whether each top-level folder page wants the fixed folder bar shown.
  /// Local folder pages hide it while searching or multi-selecting, when the
  /// page's own compact mode bar takes its place. Missing entries default to
  /// visible (the overview always shows the bar).
  final Map<String, bool> _folderBarVisibility = {};

  PageController? _folderPageController;
  int? _folderPageCount;

  /// Reports a folder page's bar visibility so the fixed bar follows the
  /// searching / multi-select state of the active page.
  void _setFolderBarVisible(String folder, bool visible) {
    if (!mounted) return;
    if ((_folderBarVisibility[folder] ?? true) == visible) return;
    setState(() => _folderBarVisibility[folder] = visible);
  }

  @override
  void initState() {
    var restored = restoreFavoriteFolder(
      appdata.implicitData['favoriteFolder'],
      LocalFavoritesManager().existsFolder,
    );
    folder = restored.folder;
    isNetwork = restored.isNetwork;
    var expanded = appdata.implicitData['favoriteExpandedFolders'];
    if (expanded is List) {
      expandedFolders.addAll(expanded.whereType<String>());
    }
    sidebarHidden = appdata.implicitData['favoriteSidebarHidden'] == true;
    if (folder != null && !isNetwork) _revealFolder(folder!);
    final roots = _miuixFavoriteRoots();
    if (!isNetwork && (folder == null || roots.contains(folder))) {
      folderPagePosition.value =
          (folder == null ? 0 : roots.indexOf(folder!) + 1).toDouble();
    }
    super.initState();
  }

  @override
  void dispose() {
    _folderPageController?.removeListener(_handleFolderPageScroll);
    _folderPageController?.dispose();
    folderPagePosition.dispose();
    super.dispose();
  }

  void _handleFolderPageScroll() {
    final controller = _folderPageController;
    if (!mounted || controller == null || !controller.hasClients) return;
    final page = controller.page;
    if (page == null) return;
    if ((page - folderPagePosition.value).abs() > 0.0001) {
      folderPagePosition.value = page;
    }
  }

  /// The continuous position is only meaningful while the local folder pager
  /// owns the current view; network and nested-folder pages use a single body.
  ValueListenable<double>? get folderPageContinuousPosition {
    final roots = _miuixFavoriteRoots();
    final canPage =
        isLiquidGlassStyle &&
        !isNetwork &&
        (folder == null || roots.contains(folder));
    return canPage && _folderPageController != null ? folderPagePosition : null;
  }

  void _animateFolderPageTo(int target) {
    final controller = _folderPageController;
    if (controller == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !controller.hasClients) return;
      if (controller.page?.round() == target) return;
      final reduceMotion =
          MediaQuery.maybeDisableAnimationsOf(context) ?? false;
      if (reduceMotion) {
        controller.jumpToPage(target);
      } else {
        controller.animateToPage(
          target,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  void setFolder(bool isNetwork, String? folder) {
    setState(() {
      this.isNetwork = isNetwork;
      this.folder = folder;
      if (folder != null && !isNetwork) _revealFolder(folder);
    });
    appdata.implicitData['favoriteFolder'] = {
      'name': folder,
      'isNetwork': isNetwork,
    };
    _saveLayout();
    final roots = _miuixFavoriteRoots();
    if (!isNetwork && (folder == null || roots.contains(folder))) {
      final target = folder == null ? 0 : roots.indexOf(folder) + 1;
      _animateFolderPageTo(target);
    }
  }

  /// Expands every ancestor of [folder] so the folder list shows it.
  void _revealFolder(String folder) {
    var tree = LocalFavoritesManager().folderTree;
    for (var p = tree.parentOf(folder); p != null; p = tree.parentOf(p)) {
      expandedFolders.add(p);
    }
  }

  void _saveLayout() {
    var manager = LocalFavoritesManager();
    // Keep the set while the store is down; every folder would look deleted.
    if (manager.isInitialized) {
      expandedFolders.removeWhere((f) => !manager.existsFolder(f));
    }
    appdata.implicitData['favoriteExpandedFolders'] = expandedFolders.toList();
    appdata.implicitData['favoriteSidebarHidden'] = sidebarHidden;
    appdata.writeImplicitData();
  }

  void toggleExpanded(String folder) {
    setState(() {
      if (!expandedFolders.remove(folder)) expandedFolders.add(folder);
    });
    _saveLayout();
  }

  void setSidebarHidden(bool hidden) {
    setState(() => sidebarHidden = hidden);
    _saveLayout();
  }

  /// Creates a folder under [parent] (null for the top level) and shows it in
  /// the folder list without opening it.
  Future<void> createFolder(String? parent) async {
    var created = await newFolder(
      parent: parent,
      currentFolder: isNetwork ? null : folder,
    );
    if (created == null || !mounted) return;
    setState(() => _revealFolder(created));
    _saveLayout();
  }

  Future<void> renameFolder(String name) async {
    var renamed = await _showRenameFolderDialog(name);
    if (renamed == null) return;
    FavoriteFolderSort.rename(appdata.implicitData, name, renamed);
    if (expandedFolders.remove(name)) expandedFolders.add(renamed);
    if (mounted && folder == name && !isNetwork) {
      setFolder(false, renamed);
    } else {
      _saveLayout();
    }
  }

  Future<void> moveFolder(String name) async {
    if (!await _showMoveFolderDialog(name) || !mounted) return;
    setState(() => _revealFolder(name));
    _saveLayout();
  }

  Future<void> deleteFolder(String name) async {
    var parent = LocalFavoritesManager().folderTree.parentOf(name);
    var deleted = await _showDeleteFolderDialog(name);
    if (deleted == null) return;
    for (var f in deleted) {
      FavoriteFolderSort.remove(appdata.implicitData, f);
      expandedFolders.remove(f);
    }
    if (mounted && !isNetwork && deleted.contains(folder)) {
      // Back to where the folder was, rather than to nothing.
      setFolder(false, parent);
    } else {
      if (mounted) setState(() {});
      _saveLayout();
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final canDock =
            constraints.maxWidth - _kLeftBarWidth >= _kMinDockedContentWidth;
        final docked = canDock && !sidebarHidden;
        return _FavoritesLayout(
          docked: docked,
          canDock: canDock,
          child: IconTheme(
            data: IconThemeData(color: context.colorScheme.onSurfaceVariant),
            child: MiuixDockedSidebarLayout(
              showSidebar: docked,
              sidebarWidth: _kLeftBarWidth,
              sidebar: _LeftBar(favPage: this),
              child: buildBody(),
            ),
          ),
        );
      },
    );
  }

  bool _folderSelectorOpen = false;

  void showFolderSelector() {
    if (_folderSelectorOpen) return;
    _folderSelectorOpen = true;
    final navigator = Navigator.of(App.rootContext);
    showSideBar(
      App.rootContext,
      _LeftBar(
        favPage: this,
        inDrawer: true,
        onSelected: () {
          navigator.maybePop();
        },
      ),
      width: min(_kLeftBarWidth, context.width - 16),
      side: MiuixSideSheetSide.start,
      barrierColor: Colors.black.toOpacity(0.36),
    ).whenComplete(() {
      _folderSelectorOpen = false;
    });
  }

  /// Brings the folder list back: beside the content where it fits, as a
  /// drawer otherwise.
  void showFolders(BuildContext context) {
    if (_FavoritesLayout.of(context)?.canDock ?? false) {
      setSidebarHidden(false);
    } else {
      showFolderSelector();
    }
  }

  /// The app bar's leading button: shows the folder list unless it is docked.
  Widget folderButton(BuildContext context) {
    var layout = _FavoritesLayout.of(context);
    if (layout?.docked ?? false) return const SizedBox();
    return Tooltip(
      message: layout?.canDock ?? false ? "Show folder list".tl : "Folders".tl,
      child: IconButton(
        icon: const Icon(Icons.menu),
        color: context.colorScheme.primary,
        onPressed: () => showFolders(context),
      ),
    );
  }

  VoidCallback? onTitleTap(BuildContext context) =>
      _FavoritesLayout.isDocked(context) ? null : () => showFolders(context);

  Widget _buildFolderBody({
    required bool network,
    required String? folder,
    bool hostedFixedBar = false,
  }) {
    if (!network) {
      if (folder == null) {
        return _FavoritesOverview(
          favPage: this,
          hostedFixedBar: hostedFixedBar,
        );
      }
      return _LocalFavoritesPage(
        folder: folder,
        key: PageStorageKey("local_$folder"),
        onBarVisibilityChanged: hostedFixedBar
            ? (visible) => _setFolderBarVisible(folder, visible)
            : null,
      );
    }
    final favoriteData = folder == null ? null : getFavoriteDataOrNull(folder);
    if (favoriteData == null) return _FavoritesOverview(favPage: this);
    return NetworkFavoritePage(
      favoriteData,
      key: PageStorageKey("network_$folder"),
    );
  }

  Widget buildBody() {
    final roots = _miuixFavoriteRoots();
    final canPage =
        isLiquidGlassStyle &&
        !isNetwork &&
        (folder == null || roots.contains(folder));
    if (!canPage) {
      return _buildFolderBody(network: isNetwork, folder: folder);
    }
    final entries = <String?>[null, ...roots];
    final currentIndex = folder == null ? 0 : roots.indexOf(folder!) + 1;
    var controller = _folderPageController;
    if (controller == null || _folderPageCount != entries.length) {
      final previous = controller;
      if (previous != null) {
        previous.removeListener(_handleFolderPageScroll);
        WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
      }
      controller = PageController(initialPage: currentIndex)
        ..addListener(_handleFolderPageScroll);
      _folderPageController = controller;
      _folderPageCount = entries.length;
      if ((folderPagePosition.value - currentIndex).abs() > 0.001) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) folderPagePosition.value = currentIndex.toDouble();
        });
      }
    }
    // Treat the folder pager like Explore/Categories' filter pager: a
    // horizontal swipe reveals the shared floating bottom capsule even while
    // the incoming folder is still loading its first frame.
    final pager = MiuixFilterPager(
      child: PageView.builder(
        key: const PageStorageKey('favorite_folder_pager'),
        controller: controller,
        itemCount: entries.length,
        onPageChanged: (index) {
          final target = index == 0 ? null : roots[index - 1];
          if (isNetwork || folder != target) {
            setFolder(false, target);
          }
        },
        itemBuilder: (context, index) => _buildFolderBody(
          network: false,
          folder: entries[index],
          hostedFixedBar: true,
        ),
      ),
    );
    // Like Explore/Categories, the Liquid Glass capsule row floats above the
    // pages instead of living in each page's scroll view, so swiping between
    // folders moves only the selected capsule while the bar stays still.
    final showBar =
        folder == null || (_folderBarVisibility[folder] ?? true);
    return Stack(
      children: [
        Positioned.fill(child: pager),
        if (showBar)
          Positioned(
            top: context.padding.top,
            left: 0,
            right: 0,
            child: _miuixCollapsingBar(
              context,
              _MiuixFavoritesBar(favPage: this),
            ),
          ),
      ],
    );
  }
}
