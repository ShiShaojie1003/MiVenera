part of 'favorites_page.dart';

const _localAllFolderLabel = '^_^[%local_all%]^_^';

/// Sort choice stored in implicit data. Each folder may override the
/// global value; a folder without an override follows it.
@visibleForTesting
abstract final class FavoriteFolderSort {
  static const globalKey = "local_favorites_sort";
  static const folderKey = "local_favorites_folder_sort";

  static LocalSortType read(Map<String, dynamic> data, String folder) {
    var map = data[folderKey];
    var value = map is Map ? map[folder] : null;
    return LocalSortType.fromString(value ?? data[globalKey] ?? "default");
  }

  static void setFolder(
    Map<String, dynamic> data,
    String folder,
    LocalSortType type,
  ) {
    _map(data)[folder] = type.value;
  }

  /// Applies [type] everywhere, dropping every folder override.
  static void setGlobal(Map<String, dynamic> data, LocalSortType type) {
    data[globalKey] = type.value;
    data.remove(folderKey);
  }

  /// Returns whether [data] changed.
  static bool rename(Map<String, dynamic> data, String before, String after) {
    var map = _map(data);
    if (!map.containsKey(before)) return false;
    map[after] = map.remove(before);
    return true;
  }

  /// Returns whether [data] changed.
  static bool remove(Map<String, dynamic> data, String folder) {
    return _map(data).remove(folder) != null;
  }

  static Map<String, dynamic> _map(Map<String, dynamic> data) {
    var stored = data[folderKey];
    if (stored is Map<String, dynamic>) return stored;
    var map = stored is Map
        ? Map<String, dynamic>.from(stored)
        : <String, dynamic>{};
    data[folderKey] = map;
    return map;
  }
}

/// If the number of comics in a folder exceeds this limit, it will be
/// fetched asynchronously.
const _asyncDataFetchLimit = 500;

/// Prepares keyword variants once, then matches each word across comic fields.
List<FavoriteItem> searchLocalFavorites(
  List<FavoriteItem> comics,
  String keyword,
) {
  if (keyword.trim().isEmpty) return comics;
  final hasUpper = keyword.contains(RegExp(r'[A-Z]'));
  final translateTags = App.locale.languageCode != 'en';
  final terms = keyword
      .trim()
      .split(RegExp(r'\s+'))
      .where((word) => word.isNotEmpty)
      .map(
        (word) => {
          word,
          if (OpenCC.hasChineseSimplified(word))
            OpenCC.simplifiedToTraditional(word),
          if (OpenCC.hasChineseTraditional(word))
            OpenCC.traditionalToSimplified(word),
        },
      )
      .toList();

  bool matches(Set<String> variants, String text, {bool exact = false}) {
    final value = hasUpper ? text : text.toLowerCase();
    return variants.any((word) => exact ? value == word : value.contains(word));
  }

  return comics
      .where(
        (comic) => terms.every((variants) {
          if (matches(variants, comic.title) ||
              (comic.subtitle != null && matches(variants, comic.subtitle!))) {
            return true;
          }
          if (comic.tags.any(
            (tag) =>
                matches(variants, tag, exact: true) ||
                (tag.contains(':') &&
                    matches(variants, tag.split(':')[1], exact: true)) ||
                (translateTags &&
                    matches(variants, tag.translateTagsToCN, exact: true)),
          )) {
            return true;
          }
          return matches(variants, comic.author, exact: true);
        }),
      )
      .toList();
}

class _LocalFavoritesPage extends StatefulWidget {
  const _LocalFavoritesPage({
    required this.folder,
    this.onBarVisibilityChanged,
    super.key,
  });

  final String folder;

  /// Set while this folder page is hosted in the Liquid Glass folder pager
  /// whose single capsule bar floats above the pages. Reports whether the
  /// page wants that bar visible (hidden during search / multi-select, when
  /// the page's own compact mode bar takes its place).
  final ValueChanged<bool>? onBarVisibilityChanged;

  @override
  State<_LocalFavoritesPage> createState() => _LocalFavoritesPageState();
}

class _LocalFavoritesPageState extends State<_LocalFavoritesPage>
    with SelectionMixin<_LocalFavoritesPage, Comic>, _LocalFavoritesActions {
  @override
  late _FavoritesPageState favPage;

  @override
  late List<FavoriteItem> comics;

  var filteredComics = <FavoriteItem>[];

  @override
  String? networkSource;
  @override
  String? networkFolder;

  @override
  var selectedLocalFolders = <String>{};

  /// Last bar visibility reported to [widget.onBarVisibilityChanged].
  bool? _reportedFixedBarVisible;

  /// Keeps the host's fixed capsule bar in sync with this page's search /
  /// multi-select mode. Called right after the mode changes so the bar hides
  /// and returns in the same frame as the page's compact mode bar.
  void _syncFixedBarVisibility() {
    if (!mounted) return;
    final report = widget.onBarVisibilityChanged;
    if (report == null) return;
    final visible = !searchMode && !multiSelectMode;
    if (_reportedFixedBarVisible == visible) return;
    _reportedFixedBarVisible = visible;
    report(visible);
  }

  @override
  void exitSelectMode() {
    super.exitSelectMode();
    _syncFixedBarVisibility();
  }

  @override
  late List<String> added = [];

  String keyword = "";

  bool searchMode = false;

  int? lastSelectedIndex;

  @override
  List<Comic> get selectableItems => visibleComics;

  @override
  bool get isAllFolder => widget.folder == _localAllFolderLabel;

  @override
  LocalFavoritesManager get manager => LocalFavoritesManager();

  /// Shared by every folder: list the comics of subfolders too.
  late bool includeSubfolders;

  /// Comics come from several folders: "All", or a folder with its
  /// subfolders. Actions that need one owning folder are hidden then.
  @override
  bool get isAggregated =>
      isAllFolder ||
      (includeSubfolders && manager.folderTree.hasChildren(widget.folder));

  /// The folders the shown comics come from.
  @override
  List<String> get scopeFolders {
    if (isAllFolder) return manager.folderNames;
    return [
      widget.folder,
      if (includeSubfolders) ...manager.folderTree.descendantsOf(widget.folder),
    ];
  }

  void setIncludeSubfolders(bool value) {
    setState(() => includeSubfolders = value);
    appdata.implicitData['local_favorites_include_subfolders'] = value;
    appdata.writeImplicitData();
    updateComics();
  }

  bool isLoading = false;
  bool _reloadAfterLoad = false;

  late String readFilterSelect;
  late String downloadFilterSelect;
  late Set<String> sourceFilterSelect;
  late Set<String> tagFilterSelect;
  late Set<String> authorFilterSelect;
  late bool tagMatchAll;
  late bool authorMatchAll;
  late LocalSortType favSortType;

  var searchResults = <FavoriteItem>[];

  void updateSearchResult() {
    setState(() {
      searchResults = searchLocalFavorites(comics, keyword);
    });
  }

  bool _leavingMissingFolder = false;

  @override
  void updateComics() {
    if (isLoading) {
      _reloadAfterLoad = true;
      return;
    }
    if (!isAllFolder && !manager.existsFolder(widget.folder)) {
      // Gone through a sync or a restore. A rename or delete made here moves
      // the page itself first, so only leave if nothing else did.
      if (!_leavingMissingFolder) {
        _leavingMissingFolder = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _leavingMissingFolder = false;
          if (mounted &&
              favPage.folder == widget.folder &&
              !favPage.isNetwork &&
              !manager.existsFolder(widget.folder)) {
            favPage.setFolder(false, null);
          }
        });
      }
      return;
    }
    if (isAggregated) {
      var folders = scopeFolders;
      var total = 0;
      for (var f in folders) {
        total += manager.folderComics(f);
      }
      if (total < _asyncDataFetchLimit) {
        comics = manager.getComicsIn(folders);
        updateFilteredComics();
      } else {
        isLoading = true;
        manager
            .getComicsInAsync(folders)
            .minTime(const Duration(milliseconds: 200))
            .then(_finishLoadingComics);
      }
    } else {
      var folderComics = manager.folderComics(widget.folder);
      if (folderComics < _asyncDataFetchLimit) {
        comics = manager.getFolderComics(widget.folder);
        updateFilteredComics();
      } else {
        isLoading = true;
        manager
            .getFolderComicsAsync(widget.folder)
            .minTime(const Duration(milliseconds: 200))
            .then(_finishLoadingComics);
      }
    }
    setState(() {});
  }

  void _finishLoadingComics(List<FavoriteItem> value) {
    if (!mounted) return;
    isLoading = false;
    if (_reloadAfterLoad) {
      _reloadAfterLoad = false;
      updateComics();
      return;
    }
    setState(() {
      comics = value;
      updateFilteredComics();
    });
  }

  @override
  List<FavoriteItem> filterComics(List<FavoriteItem> curComics) {
    return curComics.where((comic) {
      if (sourceFilterSelect.isNotEmpty &&
          !sourceFilterSelect.contains(comic.sourceKey)) {
        return false;
      }
      if (tagFilterSelect.isNotEmpty) {
        final comicTags = _resolveTags(comic).toSet();
        if (tagMatchAll) {
          for (var t in tagFilterSelect) {
            if (!comicTags.contains(t)) return false;
          }
        } else {
          if (!tagFilterSelect.any((t) => comicTags.contains(t))) return false;
        }
      }
      if (authorFilterSelect.isNotEmpty) {
        final comicAuthors = _resolveAuthors(comic).toSet();
        if (authorMatchAll) {
          for (var a in authorFilterSelect) {
            if (!comicAuthors.contains(a)) return false;
          }
        } else {
          if (!authorFilterSelect.any((a) => comicAuthors.contains(a))) {
            return false;
          }
        }
      }
      if (downloadFilterSelect != downloadFilterList[0]) {
        final isDownloaded = LocalManager().isDownloaded(comic.id, comic.type);
        if (downloadFilterSelect == "Downloaded" && !isDownloaded) {
          return false;
        }
        if (downloadFilterSelect == "Not Downloaded" && isDownloaded) {
          return false;
        }
      }
      var history = HistoryManager().find(
        comic.id,
        ComicType.fromKey(comic.sourceKey),
      );
      if (readFilterSelect == "UnCompleted") {
        return history == null || history.page != history.maxPage;
      } else if (readFilterSelect == "Completed") {
        return history != null && history.page == history.maxPage;
      }
      return true;
    }).toList();
  }

  /// Returns the comic's pure content tags. Prefers the new dedicated
  /// `tags` column (already prefix-stripped during favoriting); falls back
  /// to classifying the legacy mixed string list for rows that haven't been
  /// re-favorited since the schema upgrade.
  List<String> _resolveTags(FavoriteItem comic) {
    if (comic.tags.any((t) => t.contains(':'))) {
      // Legacy row — classify on the fly.
      return splitFavoriteTags(comic.tags).tags;
    }
    return comic.tags;
  }

  List<String> _resolveAuthors(FavoriteItem comic) {
    if (comic.authors.isNotEmpty) return comic.authors;
    // Legacy row — classify on the fly.
    return splitFavoriteTags(comic.tags).authors;
  }

  @override
  void updateFilteredComics() {
    filteredComics = filterComics(comics);
    _applySorting();
    // `searchResults` is a cached field, so a data change while searching (e.g.
    // a swipe-cancel or menu delete) must refresh it too — otherwise the
    // dismissed row lingers in the search view as a ghost.
    if (searchMode) {
      updateSearchResult();
    }
  }

  void _applySorting() {
    if (favSortType == LocalSortType.defaultSort) return;
    filteredComics.sort((a, b) {
      switch (favSortType) {
        case LocalSortType.name:
          return a.name.compareTo(b.name);
        case LocalSortType.nameDesc:
          return b.name.compareTo(a.name);
        case LocalSortType.timeDesc:
          return b.time.compareTo(a.time);
        case LocalSortType.timeAsc:
          return a.time.compareTo(b.time);
        case LocalSortType.author:
          return a.author.compareTo(b.author);
        case LocalSortType.lastRead:
          var historyA = HistoryManager().find(a.id, a.type);
          var historyB = HistoryManager().find(b.id, b.type);
          var timeA = historyA?.time ?? DateTime.fromMillisecondsSinceEpoch(0);
          var timeB = historyB?.time ?? DateTime.fromMillisecondsSinceEpoch(0);
          return timeB.compareTo(timeA);
        case LocalSortType.defaultSort:
        case LocalSortType.sizeAsc:
        case LocalSortType.sizeDesc:
          return 0;
      }
    });
  }

  void _showFilterDialog() {
    showDialog(
      context: context,
      builder: (context) {
        return _LocalFavoritesFilterDialog(
          initReadFilterSelect: readFilterSelect,
          initDownloadFilterSelect: downloadFilterSelect,
          initSourceFilterSelect: sourceFilterSelect,
          initTagFilterSelect: tagFilterSelect,
          initAuthorFilterSelect: authorFilterSelect,
          initTagMatchAll: tagMatchAll,
          initAuthorMatchAll: authorMatchAll,
          sourceFilterValues: sourceFilterValues,
          sourceFilterLabel: sourceFilterLabel,
          tagFilterValues: tagFilterValues,
          authorFilterValues: authorFilterValues,
          updateConfig:
              (
                readFilter,
                downloadFilter,
                sourceFilter,
                tagFilter,
                authorFilter,
                newTagMatchAll,
                newAuthorMatchAll,
              ) {
                setState(() {
                  readFilterSelect = readFilter;
                  downloadFilterSelect = downloadFilter;
                  sourceFilterSelect = sourceFilter;
                  tagFilterSelect = tagFilter;
                  authorFilterSelect = authorFilter;
                  tagMatchAll = newTagMatchAll;
                  authorMatchAll = newAuthorMatchAll;
                });
                updateComics();
              },
        );
      },
    );
  }

  void _enterSearchMode() {
    setState(() {
      keyword = "";
      searchMode = true;
      updateSearchResult();
    });
    _syncFixedBarVisibility();
  }

  void _enterMultiSelectMode() {
    if (isLoading || visibleComics.isEmpty) return;
    setState(() {
      selectedItems.clear();
      lastSelectedIndex = null;
      multiSelectMode = true;
    });
    _syncFixedBarVisibility();
  }

  List<MenuEntry> _menuEntries(BuildContext context) {
    return [
      if (networkSource != null && !isAllFolder)
        MenuEntry(icon: Icons.sync, text: "Sync".tl, onClick: _showSyncDialog),
      MenuEntry(
        icon: Icons.hub_outlined,
        text: "Auto link comic sources".tl,
        onClick: _showAutoLinkSourcesDialog,
      ),
      // Both act on this folder's own comics only.
      if (!isAggregated)
        MenuEntry(
          icon: Icons.reorder,
          text: "Reorder".tl,
          onClick: () {
            context
                .to(() {
                  return _ReorderComicsPage(widget.folder, (comics) {
                    this.comics = comics;
                  });
                })
                .then((value) {
                  if (mounted) {
                    setState(() {});
                  }
                });
          },
        ),
      if (!isAllFolder)
        MenuEntry(
          icon: Icons.upload_file,
          text: "Export".tl,
          onClick: () {
            var json = LocalFavoritesManager().folderToJson(widget.folder);
            saveFile(
              data: utf8.encode(json),
              filename: "${widget.folder}.json",
            );
          },
        ),
      if (!isAggregated)
        MenuEntry(
          icon: Icons.update,
          text: "Update Comics Info".tl,
          onClick: () => updateComicsInfo(context, widget.folder),
        ),
      if (!isAllFolder) ..._folderMenuEntries(context, favPage, widget.folder),
    ];
  }

  /// Miuix (HyperOS) first menu entries of the local page: sort, filter,
  /// search, multi-select, the folder list and the regular overflow items.
  /// They are published to the shared More menu of the top bar.
  List<MenuEntry> _miuixOverflowEntries(BuildContext context) {
    final hasComics = !(isLoading || visibleComics.isEmpty);
    return [
      MenuEntry(
        icon: Icons.sort_rounded,
        text: "Sort".tl,
        isSelected: favSortType != LocalSortType.defaultSort,
        onClick: showSortDialog,
      ),
      MenuEntry(
        icon: Icons.filter_alt_outlined,
        text: "Filter".tl,
        isSelected: hasActiveFilters,
        onClick: _showFilterDialog,
      ),
      MenuEntry(
        icon: Icons.search_rounded,
        text: "Search".tl,
        onClick: _enterSearchMode,
      ),
      // Selection needs at least one visible comic; when there is none the
      // legacy toolbar button was disabled as well, so omit it instead of
      // offering an entry that cannot do anything.
      if (hasComics)
        MenuEntry(
          icon: Icons.checklist_rounded,
          text: "Multi-Select".tl,
          onClick: _enterMultiSelectMode,
        ),
      MenuEntry(
        icon: Icons.format_list_bulleted_rounded,
        text: "Folders".tl,
        onClick: favPage.showFolderSelector,
      ),
      ..._menuEntries(context),
    ];
  }

  void showSortDialog() {
    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return ContentDialog(
              title: "Sort".tl,
              content: RadioGroup<LocalSortType>(
                groupValue: favSortType,
                onChanged: (v) {
                  setState(() {
                    favSortType = v ?? favSortType;
                  });
                },
                child: Column(
                  children: [
                    RadioListTile<LocalSortType>(
                      title: Text("Default".tl),
                      value: LocalSortType.defaultSort,
                    ),
                    RadioListTile<LocalSortType>(
                      title: Text("Name Asc".tl),
                      value: LocalSortType.name,
                    ),
                    RadioListTile<LocalSortType>(
                      title: Text("Name Desc".tl),
                      value: LocalSortType.nameDesc,
                    ),
                    RadioListTile<LocalSortType>(
                      title: Text("Newest First".tl),
                      value: LocalSortType.timeDesc,
                    ),
                    RadioListTile<LocalSortType>(
                      title: Text("Oldest First".tl),
                      value: LocalSortType.timeAsc,
                    ),
                    RadioListTile<LocalSortType>(
                      title: Text("Author".tl),
                      value: LocalSortType.author,
                    ),
                    RadioListTile<LocalSortType>(
                      title: Text("Last Read".tl),
                      value: LocalSortType.lastRead,
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    FavoriteFolderSort.setGlobal(
                      appdata.implicitData,
                      favSortType,
                    );
                    appdata.writeImplicitData();
                    Navigator.pop(context);
                    this.setState(() {
                      updateFilteredComics();
                    });
                  },
                  child: Text("Apply to All Folders".tl),
                ),
                FilledButton(
                  onPressed: () {
                    FavoriteFolderSort.setFolder(
                      appdata.implicitData,
                      widget.folder,
                      favSortType,
                    );
                    appdata.writeImplicitData();
                    Navigator.pop(context);
                    this.setState(() {
                      updateFilteredComics();
                    });
                  },
                  child: Text("Confirm".tl),
                ),
              ],
            );
          },
        );
      },
    );
  }

  List<FavoriteItem> get visibleComics {
    return searchMode ? searchResults : filteredComics;
  }

  List<String> get sourceFilterValues {
    var values = {
      ...comics.map((comic) => comic.sourceKey),
      ...sourceFilterSelect,
    }.toList();
    values.sort((a, b) => sourceFilterLabel(a).compareTo(sourceFilterLabel(b)));
    return values;
  }

  String sourceFilterLabel(String sourceKey) {
    if (sourceKey == 'local') {
      return 'Local'.tl;
    }
    if (sourceKey.startsWith('Unknown:')) {
      return sourceKey;
    }
    return ComicType.fromKey(sourceKey).comicSource?.name ?? sourceKey;
  }

  Set<String> parseSourceFilter(Object? value) {
    if (value is List) {
      return value.whereType<String>().toSet();
    }
    if (value is String && value != readFilterList[0]) {
      return {value};
    }
    return {};
  }

  /// Returns all tags appearing in current folder's comics with their counts,
  /// sorted by count desc, then name asc.
  List<MapEntry<String, int>> get tagFilterValues {
    final counts = <String, int>{};
    for (var c in comics) {
      for (var t in _resolveTags(c)) {
        if (t.isEmpty) continue;
        counts[t] = (counts[t] ?? 0) + 1;
      }
    }
    final list = counts.entries.toList();
    list.sort((a, b) {
      final c = b.value.compareTo(a.value);
      return c != 0 ? c : a.key.compareTo(b.key);
    });
    return list;
  }

  /// Returns all authors appearing in current folder's comics with their
  /// counts, sorted by count desc, then name asc.
  List<MapEntry<String, int>> get authorFilterValues {
    final counts = <String, int>{};
    for (var c in comics) {
      for (var a in _resolveAuthors(c)) {
        if (a.isEmpty) continue;
        counts[a] = (counts[a] ?? 0) + 1;
      }
    }
    final list = counts.entries.toList();
    list.sort((a, b) {
      final c = b.value.compareTo(a.value);
      return c != 0 ? c : a.key.compareTo(b.key);
    });
    return list;
  }

  Set<String> parseTagFilter(Object? value) {
    if (value is List) {
      return value.whereType<String>().toSet();
    }
    return {};
  }

  @override
  void initState() {
    readFilterSelect =
        appdata.implicitData["local_favorites_read_filter"] ??
        readFilterList[0];
    downloadFilterSelect =
        appdata.implicitData["local_favorites_download_filter"] ??
        downloadFilterList[0];
    sourceFilterSelect = parseSourceFilter(
      appdata.implicitData["local_favorites_source_filter"],
    );
    tagFilterSelect = parseTagFilter(
      appdata.implicitData["local_favorites_tag_filter"],
    );
    authorFilterSelect = parseTagFilter(
      appdata.implicitData["local_favorites_author_filter"],
    );
    tagMatchAll =
        appdata.implicitData["local_favorites_tag_match_all"] ?? false;
    authorMatchAll =
        appdata.implicitData["local_favorites_author_match_all"] ?? false;
    includeSubfolders =
        appdata.implicitData["local_favorites_include_subfolders"] == true;
    favSortType = FavoriteFolderSort.read(appdata.implicitData, widget.folder);
    favPage = context.findAncestorStateOfType<_FavoritesPageState>()!;
    if (!isAllFolder) {
      var (a, b) = LocalFavoritesManager().findLinked(widget.folder);
      networkSource = a;
      networkFolder = b;
    } else {
      networkSource = null;
      networkFolder = null;
    }
    comics = [];
    updateComics();
    LocalFavoritesManager().addListener(updateComics);
    super.initState();
  }

  @override
  void dispose() {
    super.dispose();
    LocalFavoritesManager().removeListener(updateComics);
  }

  var scrollController = ScrollController();

  List<MenuEntry> _multiSelectMenuEntries() => [
    MenuEntry(
      icon: Icons.drive_file_move,
      text: "Move to folder".tl,
      onClick: () => favoriteOption('move'),
    ),
    MenuEntry(
      icon: Icons.copy,
      text: "Copy to folder".tl,
      onClick: () => favoriteOption('add'),
    ),
    MenuEntry(
      icon: Icons.select_all,
      text: "Select All".tl,
      onClick: selectAll,
    ),
    MenuEntry(icon: Icons.deselect, text: "Deselect".tl, onClick: _cancel),
    MenuEntry(
      icon: Icons.flip,
      text: "Invert Selection".tl,
      onClick: invertSelection,
    ),
    if (!isAggregated)
      MenuEntry(
        icon: Icons.delete_outline,
        text: "Delete Comic".tl,
        color: context.colorScheme.error,
        onClick: () {
          showConfirmDialog(
            context: context,
            title: "Delete".tl,
            content: "Delete @c comics?".tlParams({"c": selectedItems.length}),
            btnColor: context.colorScheme.error,
            onConfirm: () {
              _deleteComicWithId();
            },
          );
        },
      ),
    if (!selectedItems.keys.any(
      (e) => ComicCollectionStore.isCollectionSourceKey(e.sourceKey),
    ))
      MenuEntry(
        icon: Icons.library_books_outlined,
        text: "Add to collection".tl,
        onClick: () {
          final comics = selectedItems.keys.toList();
          exitSelectMode();
          showAddToCollectionDialog(context, comics);
        },
      ),
    MenuEntry(
      icon: Icons.download,
      text: "Download".tl,
      onClick: downloadSelected,
    ),
    MenuEntry(
      icon: Icons.move_up_outlined,
      text: "Migrate Source".tl,
      onClick: () {
        showBatchSourceMigrationDialog(
          context,
          folder: isAllFolder ? "All Comics".tl : widget.folder,
          comics: selectedItems.keys.map((e) => e as FavoriteItem).toList(),
          onStarted: _cancel,
        );
      },
    ),
    if (selectedItems.length == 1)
      MenuEntry(
        icon: Icons.copy,
        text: "Copy Title".tl,
        onClick: () {
          Clipboard.setData(
            ClipboardData(text: selectedItems.keys.first.title),
          );
          context.showMessage(message: "Copied".tl);
        },
      ),
    if (selectedItems.length == 1)
      MenuEntry(
        icon: Icons.chrome_reader_mode_outlined,
        text: "Read".tl,
        onClick: () {
          final c = selectedItems.keys.first as FavoriteItem;
          App.rootContext.to(
            () => ReaderWithLoading(id: c.id, sourceKey: c.sourceKey),
          );
        },
      ),
    if (selectedItems.length == 1)
      MenuEntry(
        icon: Icons.arrow_forward_ios,
        text: "Jump to Detail".tl,
        onClick: () {
          final c = selectedItems.keys.first as FavoriteItem;
          App.mainNavigatorKey?.currentContext?.to(
            () => ComicPage(id: c.id, sourceKey: c.sourceKey),
          );
        },
      ),
  ];

  /// Compact Miuix surface used for search and multi-select modes below the
  /// shared overlay header. Replaces the legacy SliverAppbar in Miuix mode so
  /// state changes never revert to the Material header visual language.
  Widget _miuixModeBar(BuildContext context, Widget child) {
    final colors = context.colorScheme;
    return Padding(
      padding: EdgeInsets.only(
        top: MediaQuery.paddingOf(context).top,
        left: 12,
        right: 12,
        bottom: 8,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: colors.outlineVariant.withValues(alpha: 0.6),
            width: 0.7,
          ),
        ),
        child: SizedBox(height: 52, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    var title = favPage.folder ?? "Unselected".tl;
    if (title == _localAllFolderLabel) {
      title = "All".tl;
    }
    final currentComics = visibleComics;
    final isInitialLoading = isLoading && comics.isEmpty;
    final miuix = isMiuixStyle && fm.MiuixTheme.maybeOf(context) != null;
    final showMiuixBar = miuix && !searchMode && !multiSelectMode;
    final fixedBarHosted = widget.onBarVisibilityChanged != null;
    // Safety net for mode changes made by shared selection mixins whose
    // callbacks cannot report synchronously; the direct handlers below
    // already report in the same frame.
    if (fixedBarHosted && _reportedFixedBarVisible != showMiuixBar) {
      _reportedFixedBarVisible = showMiuixBar;
      final report = widget.onBarVisibilityChanged!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) report(showMiuixBar);
      });
    }
    if (miuix) {
      // While searching or multi-selecting the filter row is hidden and the
      // menu only offers the pane's own actions; otherwise the folder actions
      // live in the shared More menu of the top bar.
      MiuixRollingHeaderScope.registerOverflowEntries(
        context,
        showMiuixBar ? _miuixOverflowEntries(context) : const <MenuEntry>[],
      );
    }

    Widget body = MiuixRollingHeaderScrollListener(
      child: SmoothCustomScrollView(
        // Keep the loading viewport from overwriting the folder's saved offset.
        key: isInitialLoading ? const PageStorageKey('loading') : null,
        controller: scrollController,
        scrollbarTopPadding: fixedBarHosted
            ? context.padding.top +
                  (showMiuixBar ? _kMiuixFavoritesBarHeight : 0)
            : context.padding.top + 56,
        slivers: [
          if (showMiuixBar)
            fixedBarHosted
                ? _miuixFavoritesTopInsetSliver(context)
                : _miuixFavoritesBarSliver(context, favPage: favPage),
          if (!searchMode && !multiSelectMode && !miuix)
            SliverAppbar(
              style: context.width < changePoint
                  ? AppbarStyle.shadow
                  : AppbarStyle.blur,
              leading: favPage.folderButton(context),
              title: GestureDetector(
                onTap: favPage.onTitleTap(context),
                child: Text(title),
              ),
              actions: [
                Tooltip(
                  message: "Sort".tl,
                  child: IconButton(
                    icon: const Icon(Icons.sort),
                    color: favSortType != LocalSortType.defaultSort
                        ? context.colorScheme.primary
                        : null,
                    onPressed: showSortDialog,
                  ),
                ),
                Tooltip(
                  message: "Filter".tl,
                  child: IconButton(
                    icon: const Icon(Icons.filter_alt_outlined),
                    color: hasActiveFilters
                        ? context.colorScheme.primary
                        : null,
                    onPressed: _showFilterDialog,
                  ),
                ),
                Tooltip(
                  message: "Search".tl,
                  child: IconButton(
                    icon: const Icon(Icons.search),
                    onPressed: _enterSearchMode,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.checklist),
                  tooltip: "Multi-Select".tl,
                  onPressed: isLoading || currentComics.isEmpty
                      ? null
                      : _enterMultiSelectMode,
                ),
                MenuButton(entries: _menuEntries(context)),
              ],
            )
          else if (!miuix && multiSelectMode)
            SliverAppbar(
              style: context.width < changePoint
                  ? AppbarStyle.shadow
                  : AppbarStyle.blur,
              leading: Tooltip(
                message: "Cancel".tl,
                child: IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () {
                    exitSelectMode();
                  },
                ),
              ),
              title: Text(
                "Selected @c comics".tlParams({"c": selectedItems.length}),
              ),
              actions: [MenuButton(entries: _multiSelectMenuEntries())],
            )
          else if (!miuix && searchMode)
            SliverAppbar(
              style: context.width < changePoint
                  ? AppbarStyle.shadow
                  : AppbarStyle.blur,
              leading: Tooltip(
                message: "Cancel".tl,
                child: IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () {
                    setState(() {
                      searchMode = false;
                    });
                    _syncFixedBarVisibility();
                  },
                ),
              ),
              title: AppSearchField(
                autofocus: true,
                height: AppSearchField.toolbarHeight,
                onChanged: (v) {
                  keyword = v;
                  updateSearchResult();
                },
              ).paddingRight(8),
            ),
          if (miuix && multiSelectMode)
            SliverToBoxAdapter(
              child: _miuixModeBar(
                context,
                Row(
                  children: [
                    IconButton(
                      tooltip: "Cancel".tl,
                      icon: const Icon(Icons.close),
                      onPressed: exitSelectMode,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        "Selected @c comics".tlParams({
                          "c": selectedItems.length,
                        }),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 15),
                      ),
                    ),
                    MenuButton(entries: _multiSelectMenuEntries()),
                  ],
                ),
              ),
            ),
          if (miuix && searchMode)
            SliverToBoxAdapter(
              child: _miuixModeBar(
                context,
                Row(
                  children: [
                    IconButton(
                      tooltip: "Cancel".tl,
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        setState(() {
                          searchMode = false;
                        });
                        _syncFixedBarVisibility();
                      },
                    ),
                    Expanded(
                      child: AppSearchField(
                        autofocus: true,
                        height: AppSearchField.toolbarHeight,
                        onChanged: (v) {
                          keyword = v;
                          updateSearchResult();
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (!searchMode && !multiSelectMode) ...[
            if (!isAllFolder && parentFolder != null)
              SliverToBoxAdapter(
                child: _FolderBreadcrumb(
                  favPage: favPage,
                  folder: widget.folder,
                ),
              ),
            ...buildSubfolders(context),
            if (hasActiveFilters)
              SliverToBoxAdapter(child: buildFilterChips(context)),
          ],
          // Retain the list and its scroll extent during background refreshes.
          if (isInitialLoading)
            SliverToBoxAdapter(
              child: SizedBox(
                height: 200,
                child: const Center(child: CircularProgressIndicator()),
              ),
            )
          else if (currentComics.isEmpty && !searchMode && subfolders.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 64),
                child: Column(
                  children: [
                    Icon(
                      Icons.collections_bookmark_outlined,
                      size: 48,
                      color: context.colorScheme.outline,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      "No comics".tl,
                      style: TextStyle(
                        color: context.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            SliverGridComics(
              comics: currentComics,
              selections: selectedItems,
              enableContextMenu: !multiSelectMode,
              menuBuilder: (c) {
                return [
                  if (!isAggregated)
                    MenuEntry(
                      action: MenuAction.remove,
                      destructive: true,
                      icon: Icons.delete,
                      text: "Remove from this folder".tl,
                      onClick: () {
                        LocalFavoritesManager().deleteComicWithId(
                          widget.folder,
                          c.id,
                          (c as FavoriteItem).type,
                        );
                        _removeMissingComicsFromView([c]);
                      },
                    ),
                  MenuEntry(
                    action: MenuAction.select,
                    icon: Icons.check,
                    text: "Multi-Select".tl,
                    onClick: () {
                      setState(() {
                        if (!multiSelectMode) {
                          multiSelectMode = true;
                        }
                        if (selectedItems.containsKey(c as FavoriteItem)) {
                          selectedItems.remove(c);
                        } else {
                          selectedItems[c] = true;
                        }
                        lastSelectedIndex = currentComics.indexOf(c);
                        if (selectedItems.isEmpty) {
                          multiSelectMode = false;
                        }
                      });
                      _syncFixedBarVisibility();
                    },
                  ),
                  MenuEntry(
                    group: MenuGroup.organize,
                    icon: Icons.drive_file_move,
                    text: "Move to folder".tl,
                    onClick: () {
                      selectedItems
                        ..clear()
                        ..[c as FavoriteItem] = true;
                      favoriteOption('move');
                    },
                  ),
                  MenuEntry(
                    group: MenuGroup.organize,
                    icon: Icons.copy,
                    text: "Copy to folder".tl,
                    onClick: () {
                      selectedItems
                        ..clear()
                        ..[c as FavoriteItem] = true;
                      favoriteOption('add');
                    },
                  ),
                ];
              },
              onTapWithIndex: (c, heroID, index) {
                if (multiSelectMode) {
                  setState(() {
                    if (selectedItems.containsKey(c as FavoriteItem)) {
                      selectedItems.remove(c);
                    } else {
                      selectedItems[c] = true;
                    }
                    lastSelectedIndex = index;
                    if (selectedItems.isEmpty) {
                      multiSelectMode = false;
                    }
                  });
                  _syncFixedBarVisibility();
                } else if (appdata.settings["onClickFavorite"] ==
                    "viewDetail") {
                  final coverImage = findImageProvider(c);
                  MiuixComicCoverFlight.precacheUnawaited(context, coverImage);
                  App.mainNavigatorKey?.currentContext?.to(
                    () => ComicPage(
                      id: c.id,
                      sourceKey: c.sourceKey,
                      cover: c.cover,
                      title: c.title,
                      heroID: heroID,
                      coverImage: coverImage,
                    ),
                  );
                } else {
                  App.mainNavigatorKey?.currentContext?.to(
                    () => ReaderWithLoading(id: c.id, sourceKey: c.sourceKey),
                  );
                }
              },
              onLongPressedWithIndex: (c, heroID, index) {
                setState(() {
                  if (!multiSelectMode) {
                    multiSelectMode = true;
                    if (!selectedItems.containsKey(c as FavoriteItem)) {
                      selectedItems[c] = true;
                    }
                    lastSelectedIndex = index;
                  } else {
                    if (lastSelectedIndex != null) {
                      int start = lastSelectedIndex!;
                      int end = index;
                      if (start > end) {
                        int temp = start;
                        start = end;
                        end = temp;
                      }

                      for (int i = start; i <= end; i++) {
                        if (i == lastSelectedIndex) continue;

                        var comic = currentComics[i];
                        if (selectedItems.containsKey(comic)) {
                          selectedItems.remove(comic);
                        } else {
                          selectedItems[comic] = true;
                        }
                      }
                    }
                    lastSelectedIndex = index;
                  }
                  if (selectedItems.isEmpty) {
                    multiSelectMode = false;
                  }
                });
                _syncFixedBarVisibility();
              },
            ),
        ],
      ),
    );
    var parent = parentFolder;
    return PopScope(
      canPop: !multiSelectMode && !searchMode && parent == null,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (multiSelectMode) {
          exitSelectMode();
        } else if (searchMode) {
          setState(() {
            searchMode = false;
            keyword = "";
            updateComics();
          });
          _syncFixedBarVisibility();
        } else if (parent != null) {
          // Back goes up one folder before it leaves the page.
          favPage.setFolder(false, parent);
        }
      },
      child: body,
    );
  }

  final covers = _FolderCovers();

  String? get parentFolder =>
      isAllFolder ? null : manager.folderTree.parentOf(widget.folder);

  List<String> get subfolders =>
      isAllFolder ? const [] : manager.folderTree.childrenOf(widget.folder);

  List<Widget> buildSubfolders(BuildContext context) {
    var children = subfolders;
    if (children.isEmpty) return const [];
    return [
      SliverToBoxAdapter(
        child: _SectionTitle(
          "Subfolders".tl,
          trailing: FilterChip(
            label: Text("Include subfolder comics".tl),
            selected: includeSubfolders,
            onSelected: setIncludeSubfolders,
          ),
        ),
      ),
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
        sliver: SliverGrid(
          gridDelegate: _folderGridDelegate(context),
          delegate: SliverChildBuilderDelegate(
            (context, index) =>
                _folderCardFor(context, favPage, children[index], covers),
            childCount: children.length,
          ),
        ),
      ),
    ];
  }

  bool get hasActiveFilters =>
      readFilterSelect != readFilterList[0] ||
      downloadFilterSelect != downloadFilterList[0] ||
      sourceFilterSelect.isNotEmpty ||
      tagFilterSelect.isNotEmpty ||
      authorFilterSelect.isNotEmpty;

  /// Applies [edit] to the filters and stores them as the dialog does.
  void editFilters(VoidCallback edit) {
    setState(() {
      edit();
      updateFilteredComics();
    });
    saveLocalFavoritesFilters(
      readFilter: readFilterSelect,
      downloadFilter: downloadFilterSelect,
      sourceFilter: sourceFilterSelect,
      tagFilter: tagFilterSelect,
      authorFilter: authorFilterSelect,
      tagMatchAll: tagMatchAll,
      authorMatchAll: authorMatchAll,
    );
  }

  /// Every active filter as a chip that removes it.
  Widget buildFilterChips(BuildContext context) {
    var chips = <Widget>[];
    void add(String label, VoidCallback remove) {
      chips.add(
        InputChip(
          label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          onDeleted: () => editFilters(remove),
        ),
      );
    }

    if (readFilterSelect != readFilterList[0]) {
      add(readFilterSelect.tl, () => readFilterSelect = readFilterList[0]);
    }
    if (downloadFilterSelect != downloadFilterList[0]) {
      add(
        downloadFilterSelect.tl,
        () => downloadFilterSelect = downloadFilterList[0],
      );
    }
    for (var s in sourceFilterSelect) {
      add(
        sourceFilterLabel(s),
        () => sourceFilterSelect = {...sourceFilterSelect}..remove(s),
      );
    }
    for (var t in tagFilterSelect) {
      add(t, () => tagFilterSelect = {...tagFilterSelect}..remove(t));
    }
    for (var a in authorFilterSelect) {
      add(a, () => authorFilterSelect = {...authorFilterSelect}..remove(a));
    }
    if (chips.length > 1) {
      chips.add(
        ActionChip(
          avatar: const Icon(Icons.filter_alt_off_outlined, size: 18),
          label: Text("Clear filters".tl),
          onPressed: () => editFilters(() {
            readFilterSelect = readFilterList[0];
            downloadFilterSelect = downloadFilterList[0];
            sourceFilterSelect = {};
            tagFilterSelect = {};
            authorFilterSelect = {};
          }),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Wrap(spacing: 8, runSpacing: 8, children: chips),
    );
  }
}
