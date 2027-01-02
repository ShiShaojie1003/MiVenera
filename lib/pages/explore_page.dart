import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart' as fm;
import 'package:venera/components/components.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/foundation/comic_source/comic_source.dart';
import 'package:venera/foundation/global_state.dart';
import 'package:venera/foundation/res.dart';
import 'package:venera/pages/comic_source_page.dart';
import 'package:venera/pages/settings/settings_page.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/ext.dart';
import 'package:venera/utils/translations.dart';

/// Solid matte content card for Liquid Glass explore states.
///
/// Explore empty/loading/error states are content, not chrome: Liquid Glass
/// keeps them flat and opaque instead of paying for a blur pass.
Widget _exploreMatteSurface(
  BuildContext context, {
  required double radius,
  required EdgeInsetsGeometry padding,
  required Widget child,
}) {
  final scheme = Theme.of(context).colorScheme;
  final dark = scheme.brightness == Brightness.dark;
  return DecoratedBox(
    key: const ValueKey('explore-liquid-matte-surface'),
    decoration: BoxDecoration(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: dark
            ? Colors.white.withValues(alpha: 0.14)
            : const Color(0xFF1C1C1E).withValues(alpha: 0.09),
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: dark ? 0.34 : 0.10),
          blurRadius: 18,
          offset: const Offset(0, 6),
          spreadRadius: -4,
        ),
      ],
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Padding(padding: padding, child: child),
    ),
  );
}

/// Frosted glass card used to host empty, loading and error states on Miuix.
Widget _exploreGlassCard(
  BuildContext context,
  Widget child, {
  EdgeInsetsGeometry margin = const EdgeInsets.all(24),
}) {
  return Center(
    child: Padding(
      padding: margin,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Theme(
          // [NetworkError] paints an opaque Material; keep it transparent so
          // the shared canvas and rounded glass surface show through.
          data: Theme.of(context).copyWith(canvasColor: Colors.transparent),
          child: isLiquidGlassStyle
              ? _exploreMatteSurface(
                  context,
                  radius: 28,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 20,
                  ),
                  child: SizedBox(width: double.infinity, child: child),
                )
              : AppGlassSurface(
                  radius: 28,
                  blur: 20,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 20,
                  ),
                  child: SizedBox(width: double.infinity, child: child),
                ),
        ),
      ),
    ),
  );
}

class ExplorePage extends StatefulWidget {
  const ExplorePage({super.key});

  @override
  State<ExplorePage> createState() => _ExplorePageState();
}

/// Height of the overlaid tab pill row (matches [AppTabBar]'s row height).
const double _kExploreTabBarHeight = 48;

/// Top inset for Explore tab content on Miuix. The page's MediaQuery top
/// padding already includes the shared title row when the Miuix overlay header
/// is active, so the first item starts below the glass pills while scrolled
/// items continue underneath the pills and the shared blur band.
double _exploreContentTopInset(BuildContext context) =>
    MediaQuery.paddingOf(context).top + _kExploreTabBarHeight;

/// Transparent leading sliver reserving the overlaid pill row on Miuix, so
/// content starts below it yet can scroll behind it (and the shared gradient
/// header blurs it).
///
/// A freshly created filter tab starts at offset zero while the shared header
/// may already be collapsed; [MiuixHeaderPendingInset] removes that pending
/// collapse distance so the first item stays glued to the capsule bottom.
Widget _exploreTopInsetSliver(BuildContext context) {
  return SliverToBoxAdapter(
    child: MiuixHeaderPendingInset(
      builder: (context, pending) =>
          SizedBox(height: _exploreContentTopInset(context) - pending),
    ),
  );
}

/// Moves the overlaid pill row up with the shared rolling header's collapse
/// progress in the same frame as the drag. Only the scroll view's own top
/// inset is reserved by [_exploreTopInsetSliver], so the content top stays
/// glued to the bottom of the pills while they travel and then keeps scrolling
/// underneath them and the shared blur band.
///
/// Plain Miuix without the overlay header and MaterialDesign keep the static
/// in-column layout untouched.
Widget _exploreCollapsingTabBar(BuildContext context, Widget tabBar) {
  return MiuixCollapsingHeaderBar(
    key: const ValueKey('explore-collapsing-tab-bar'),
    child: tabBar,
  );
}

class _ExplorePageState extends State<ExplorePage>
    with TickerProviderStateMixin, AutomaticKeepAliveClientMixin<ExplorePage> {
  late TabController controller;

  bool showFB = true;

  double location = 0;

  late List<String> pages;

  late List<TabPageSelectorItem> selectorItems;

  List<Widget>? _tabPages;
  bool _tabPagesMiuix = false;
  List<String>? _tabPagesSource;

  List<Widget> _tabPageChildren() {
    if (_tabPages == null ||
        _tabPagesMiuix != isMiuixStyle ||
        !pages.isEqualTo(_tabPagesSource!)) {
      _tabPagesMiuix = isMiuixStyle;
      _tabPagesSource = List<String>.of(pages);
      _tabPages = [for (final page in pages) buildBody(page)];
    }
    return _tabPages!;
  }

  void onSettingsChanged() {
    var explorePages = List<String>.from(appdata.settings["explore_pages"]);
    var all = ComicSource.all()
        .map((e) => e.explorePages)
        .expand((e) => e.map((e) => e.title))
        .toList();
    explorePages = explorePages.where((e) => all.contains(e)).toList();
    if (!pages.isEqualTo(explorePages)) {
      var oldController = controller;
      var newController = TabController(
        length: explorePages.length,
        vsync: this,
        animationDuration: const Duration(milliseconds: 200),
      );
      final newSelectorItems = _buildSelectorItems(explorePages);
      setState(() {
        pages = explorePages;
        selectorItems = newSelectorItems;
        controller = newController;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        oldController.dispose();
      });
    }
  }

  List<TabPageSelectorItem> _buildSelectorItems(List<String> items) {
    // Resolve sources once per settings change instead of scanning every
    // source for every page on every build of the page.
    final byTitle = <String, ComicSource>{};
    for (final source in ComicSource.all()) {
      for (final entry in source.explorePages) {
        byTitle[entry.title] = source;
      }
    }
    return [
      for (final page in items)
        if (byTitle[page] case final source?)
          TabPageSelectorItem(
            label: source.name,
            subtitle: page.ts(source.key) == source.name
                ? null
                : page.ts(source.key),
            searchTerms: '${source.key} $page',
          ),
    ];
  }

  /// Keeps the refresh FAB and the shell's floating bottom capsule on the
  /// exact same visibility signal. Explore scrolls inside a horizontal tab
  /// pager, so its vertical notifications never reach the shell at depth 0.
  void _syncBottomBarVisibility(bool visible) {
    if (!mounted) return;
    if (showFB != visible) {
      setState(() => showFB = visible);
    }
    naviPane?.setMiuixBottomBarVisible(visible, pageContext: context);
  }

  void onNaviItemTapped(int index) {
    if (index != 2) return;
    // Re-tapping the visible Explore tab scrolls the current source to top.
    // Entering Explore from another tab keeps the scroll offset, and the shell
    // resets its bottom capsule to visible; keep the refresh FAB in sync by
    // restoring it as well so both follow the same visible/hidden state.
    if (naviPane?.currentPage == 2) {
      int page = controller.index;
      String currentPageId = pages[page];
      GlobalState.find<_SingleExplorePageState>(currentPageId).toTop();
    } else if (!showFB) {
      setState(() => showFB = true);
    }
  }

  void addPage() {
    showPopUpWidget(App.rootContext, setExplorePagesWidget());
  }

  NaviPaneState? naviPane;

  @override
  void initState() {
    pages = List<String>.from(appdata.settings["explore_pages"]);
    var all = ComicSource.all()
        .map((e) => e.explorePages)
        .expand((e) => e.map((e) => e.title))
        .toList();
    pages = pages.where((e) => all.contains(e)).toList();
    selectorItems = _buildSelectorItems(pages);
    controller = TabController(
      length: pages.length,
      vsync: this,
      animationDuration: const Duration(milliseconds: 200),
    );
    appdata.settings.addListener(onSettingsChanged);
    NaviPane.of(context).addNaviItemTapListener(onNaviItemTapped);
    super.initState();
  }

  @override
  void didChangeDependencies() {
    naviPane = NaviPane.of(context);
    super.didChangeDependencies();
  }

  @override
  void dispose() {
    controller.dispose();
    appdata.settings.removeListener(onSettingsChanged);
    naviPane?.removeNaviItemTapListener(onNaviItemTapped);
    super.dispose();
  }

  void refresh() {
    int page = controller.index;
    String currentPageId = pages[page];
    GlobalState.find<_SingleExplorePageState>(currentPageId).refresh();
  }

  Widget buildFAB() {
    if (isMiuixStyle) {
      return AppGlassCircleButton(
        key: const Key("FAB"),
        icon: Icons.refresh,
        tooltip: "Refresh".tl,
        onPressed: refresh,
        size: 56,
        iconSize: 24,
        blur: 20,
      );
    }
    return Material(
      color: Colors.transparent,
      child: FloatingActionButton(
        key: const Key("FAB"),
        onPressed: refresh,
        tooltip: "Refresh".tl,
        elevation: 1,
        hoverElevation: 2,
        backgroundColor: context.colorScheme.surfaceContainerHigh,
        foregroundColor: context.colorScheme.onSurfaceVariant,
        child: const Icon(Icons.refresh),
      ),
    );
  }

  Widget buildBody(String i) {
    final page = _SingleExplorePage(i, key: PageStorageKey(i));
    return isMiuixStyle
        ? Material(type: MaterialType.transparency, child: page)
        : Material(child: page);
  }

  Widget buildEmpty() {
    var msg = "No Explore Pages".tl;
    msg += '\n';
    VoidCallback onTap;
    if (ComicSource.isEmpty) {
      msg += "Please add some sources".tl;
      onTap = () {
        context.to(() => ComicSourcePage());
      };
    } else {
      msg += "Please check your settings".tl;
      onTap = addPage;
    }
    final error = NetworkError(
      message: msg,
      retry: onTap,
      withAppbar: false,
      buttonText: "Manage".tl,
    );
    if (!isMiuixStyle) {
      return error;
    }
    final overlay = isUnderMiuixOverlayHeader(context);
    // The shared blurred header covers the status bar, the title row and the
    // extra 52px band reserved for this page's tab bar.
    return _exploreGlassCard(
      context,
      error,
      margin: overlay
          ? EdgeInsets.fromLTRB(
              24,
              context.padding.top + 52 + 8,
              24,
              context.padding.bottom + 8,
            )
          : const EdgeInsets.all(24),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final miuix = isMiuixStyle;
    final showsMiuixMore = miuix && fm.MiuixTheme.maybeOf(context) != null;
    if (showsMiuixMore) {
      MiuixRollingHeaderScope.registerOverflowEntries(
        context,
        pages.isEmpty
            ? const <MenuEntry>[]
            : [
                MenuEntry(
                  icon: Icons.format_list_bulleted_rounded,
                  text: 'Select Source'.tl,
                  onClick: () => showTabPageSelector(
                    context,
                    controller: controller,
                    items: selectorItems,
                    onManage: addPage,
                  ),
                ),
              ],
      );
    }
    if (pages.isEmpty) {
      return buildEmpty();
    }

    final bar = AppTabBar(
      key: PageStorageKey(pages.toString()),
      tabs: List.generate(
        pages.length,
        (index) => Tab(
          text: selectorItems[index].subtitle ?? selectorItems[index].label,
          key: Key(pages[index]),
        ),
      ),
      controller: controller,
      trailing: showsMiuixMore
          ? null
          : TabPageSelectorButton(
              controller: controller,
              items: selectorItems,
              onManage: addPage,
            ),
    );
    Widget barSurface = miuix
        ? Material(type: MaterialType.transparency, child: bar)
        : Material(child: bar);
    Widget tabBar = barSurface.paddingTop(context.padding.top);

    // On Miuix the top padding is intentionally kept on the tab view: each
    // tab's scroll view reads it to inset its first item below the shared
    // title row and the overlaid pill row, while scrolled content passes
    // underneath both and is blurred by the shared gradient header band.
    // Legacy MaterialDesign keeps the original clipped layout and removes it.
    final tabView = NotificationListener<ScrollNotification>(
      onNotification: (notifications) {
        if (notifications.metrics.axis == Axis.horizontal) {
          _syncBottomBarVisibility(true);
          // Keep horizontal pager notifications bubbling so the shell knows
          // a filter swipe owns the gesture and does not also switch the
          // main bottom tab.
          return false;
        }

        var current = notifications.metrics.pixels;
        var overflow = notifications.metrics.outOfRange;
        if (current > location && current != 0 && showFB) {
          _syncBottomBarVisibility(false);
        } else if ((current < location - 50 || current == 0) && !showFB) {
          _syncBottomBarVisibility(true);
        }
        if ((current > location || current < location - 50) && !overflow) {
          location = current;
        }
        return false;
      },
      child: MediaQuery.removePadding(
        context: context,
        removeTop: !miuix,
        child: MiuixFilterPager(
          child: TabBarView(
            key: const PageStorageKey('explore_tab_pager'),
            controller: controller,
            children: _tabPageChildren(),
          ),
        ),
      ),
    );

    final fab = Positioned(
      right: 16,
      bottom:
          16 +
          (miuix && isUnderMiuixOverlayHeader(context)
              ? context.padding.bottom
              : 0),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 150),
        reverseDuration: const Duration(milliseconds: 150),
        child: showFB ? buildFAB() : const SizedBox(),
        transitionBuilder: (widget, animation) {
          var tween = Tween<Offset>(
            begin: const Offset(0, 1),
            end: const Offset(0, 0),
          );
          return SlideTransition(
            position: tween.animate(animation),
            child: widget,
          );
        },
      ),
    );

    if (!miuix) {
      return Stack(
        children: [
          Positioned.fill(
            child: Column(
              children: [
                tabBar,
                Expanded(child: tabView),
              ],
            ),
          ),
          fab,
        ],
      );
    }

    // Miuix: the pill row floats above the tab view at the bottom of the
    // shared gradient header band. The tab view fills the pane, so its items
    // scroll behind the title and the pills and are progressively blurred and
    // tinted by the shared MiuixGradientTopBar instead of being clipped at an
    // opaque strip under the pills.
    return Stack(
      children: [
        Positioned.fill(child: tabView),
        Positioned(
          top: context.padding.top,
          left: 0,
          right: 0,
          child: _exploreCollapsingTabBar(context, barSurface),
        ),
        fab,
      ],
    );
  }

  @override
  bool get wantKeepAlive => true;
}

class _SingleExplorePage extends StatefulWidget {
  const _SingleExplorePage(this.title, {super.key});

  final String title;

  @override
  State<_SingleExplorePage> createState() => _SingleExplorePageState();
}

class _SingleExplorePageState extends AutomaticGlobalState<_SingleExplorePage>
    with AutomaticKeepAliveClientMixin<_SingleExplorePage> {
  late final ExplorePageData data;

  late final String comicSourceKey;

  bool _wantKeepAlive = true;

  var scrollController = ScrollController();

  VoidCallback? refreshHandler;

  void onSettingsChanged() {
    var explorePages = appdata.settings["explore_pages"];
    if (!explorePages.contains(widget.title)) {
      _wantKeepAlive = false;
      updateKeepAlive();
    }
  }

  @override
  void initState() {
    super.initState();
    for (var source in ComicSource.all()) {
      for (var d in source.explorePages) {
        if (d.title == widget.title) {
          data = d;
          comicSourceKey = source.key;
          appdata.settings.addListener(onSettingsChanged);
          return;
        }
      }
    }
    throw "Explore Page ${widget.title} Not Found!";
  }

  @override
  void dispose() {
    appdata.settings.removeListener(onSettingsChanged);
    scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (data.loadMultiPart != null) {
      return _MultiPartExplorePage(
        key: const PageStorageKey("comic_list"),
        data: data,
        controller: scrollController,
        comicSourceKey: comicSourceKey,
        refreshHandlerCallback: (c) {
          refreshHandler = c;
        },
      );
    } else if (data.loadPage != null || data.loadNext != null) {
      return MiuixRollingHeaderScrollListener(
        child: ComicList(
          enablePageStorage: true,
          loadPage: data.loadPage,
          loadNext: data.loadNext,
          key: const PageStorageKey("comic_list"),
          controller: scrollController,
          leadingSliver: isMiuixStyle ? _exploreTopInsetSliver(context) : null,
          scrollbarTopPadding: isMiuixStyle
              ? _exploreContentTopInset(context)
              : 0,
          refreshHandlerCallback: (c) {
            refreshHandler = c;
          },
        ),
      );
    } else if (data.loadMixed != null) {
      return _MixedExplorePage(
        data,
        comicSourceKey,
        key: const PageStorageKey("comic_list"),
        controller: scrollController,
        refreshHandlerCallback: (c) {
          refreshHandler = c;
        },
      );
    } else {
      return const Center(child: Text("Empty Page"));
    }
  }

  @override
  Object? get key => widget.title;

  @override
  void refresh() {
    refreshHandler?.call();
  }

  @override
  bool get wantKeepAlive => _wantKeepAlive;

  void toTop() {
    if (scrollController.hasClients) {
      scrollController.animateTo(
        scrollController.position.minScrollExtent,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeInOut,
      );
    }
  }
}

class _MixedExplorePage extends StatefulWidget {
  const _MixedExplorePage(
    this.data,
    this.sourceKey, {
    super.key,
    this.controller,
    required this.refreshHandlerCallback,
  });

  final ExplorePageData data;

  final String sourceKey;

  final ScrollController? controller;

  final void Function(VoidCallback c) refreshHandlerCallback;

  @override
  State<_MixedExplorePage> createState() => _MixedExplorePageState();
}

class _MixedExplorePageState
    extends MultiPageLoadingState<_MixedExplorePage, Object> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    widget.refreshHandlerCallback(refresh);
  }

  void refresh() {
    reset();
  }

  Iterable<Widget> buildSlivers(BuildContext context, List<Object> data) sync* {
    List<Comic> cache = [];
    for (var part in data) {
      if (part is ExplorePagePart) {
        if (cache.isNotEmpty) {
          yield SliverGridComics(comics: (cache));
          yield const SliverToBoxAdapter(child: Divider());
          cache.clear();
        }
        yield* _buildExplorePagePart(context, part, widget.sourceKey);
        yield const SliverToBoxAdapter(child: Divider());
      } else {
        cache.addAll(part as List<Comic>);
      }
    }
    if (cache.isNotEmpty) {
      yield SliverGridComics(comics: (cache));
    }
  }

  @override
  Widget buildContent(BuildContext context, List<Object> data) {
    return MiuixRollingHeaderScrollListener(
      child: SmoothCustomScrollView(
        key: const PageStorageKey('mixed_explore_scroll'),
        controller: widget.controller,
        scrollbarTopPadding: isMiuixStyle
            ? _exploreContentTopInset(context)
            : 0,
        slivers: [
          if (isMiuixStyle) _exploreTopInsetSliver(context),
          ...buildSlivers(context, data),
          const SliverListLoadingIndicator(),
        ],
      ),
    );
  }

  @override
  Future<Res<List<Object>>> loadData(int page) async {
    var res = await widget.data.loadMixed!(page);
    if (res.error) {
      return res;
    }
    for (var element in res.data) {
      if (element is! ExplorePagePart && element is! List<Comic>) {
        return const Res.error("function loadMixed return invalid data");
      }
    }
    return res;
  }
}

Iterable<Widget> _buildExplorePagePart(
  BuildContext context,
  ExplorePagePart part,
  String sourceKey,
) sync* {
  Widget buildTitle(ExplorePagePart part) {
    final miuix = isMiuixStyle;
    return SliverToBoxAdapter(
      child: SizedBox(
        height: 56,
        child: Padding(
          padding: EdgeInsets.only(left: 16, right: miuix ? 12 : 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  part.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ts.s18.copyWith(
                    fontWeight: miuix ? FontWeight.w700 : FontWeight.w600,
                  ),
                ),
              ),
              if (part.viewMore != null)
                if (miuix)
                  AppGlassChip(
                    label: "View more".tl,
                    height: 34,
                    blur: 14,
                    padding: const EdgeInsets.only(
                      left: 14,
                      right: 8,
                      top: 4,
                      bottom: 4,
                    ),
                    trailing: Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: AppGlassColors.of(context).foreground,
                    ),
                    onTap: () {
                      var context = App.mainNavigatorKey!.currentContext!;
                      part.viewMore!.jump(context);
                    },
                  )
                else
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      foregroundColor: context.colorScheme.onSurfaceVariant,
                    ),
                    onPressed: () {
                      var context = App.mainNavigatorKey!.currentContext!;
                      part.viewMore!.jump(context);
                    },
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text("View more".tl),
                        const SizedBox(width: 4),
                        const Icon(Icons.chevron_right_rounded, size: 18),
                      ],
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }

  Widget buildComics(ExplorePagePart part) {
    return SliverGridComics(comics: part.comics);
  }

  yield buildTitle(part);
  yield buildComics(part);
}

class _MultiPartExplorePage extends StatefulWidget {
  const _MultiPartExplorePage({
    super.key,
    required this.data,
    required this.controller,
    required this.comicSourceKey,
    required this.refreshHandlerCallback,
  });

  final ExplorePageData data;

  final ScrollController controller;

  final String comicSourceKey;

  final void Function(VoidCallback c) refreshHandlerCallback;

  @override
  State<_MultiPartExplorePage> createState() => _MultiPartExplorePageState();
}

class _MultiPartExplorePageState extends State<_MultiPartExplorePage> {
  late final ExplorePageData data;

  List<ExplorePagePart>? parts;

  bool loading = true;

  String? message;

  Map<String, dynamic> get state => {
    "loading": loading,
    "message": message,
    "parts": parts,
  };

  bool _restored = false;

  bool _loadRequested = false;

  void restoreState(dynamic state) {
    if (state == null) return;
    loading = state["loading"];
    message = state["message"];
    parts = state["parts"];
  }

  void storeState() {
    PageStorage.of(context).writeState(context, state, identifier: _storageId);
  }

  // Persist under an explicit string identifier rather than the context-derived
  // one. The context identifier is the ancestor PageStorageKey chain, which a
  // descendant scroll view lacking its own key (e.g. the one inside
  // NetworkError) computes identically — it would then read this map as its
  // scroll offset and crash casting Map to double?. A plain string identifier
  // can never equal a Scrollable's identifier.
  Object get _storageId =>
      'explore_multipart::${widget.comicSourceKey}::${widget.data.title}';

  void refresh() {
    setState(() {
      loading = true;
      message = null;
      parts = null;
      _loadRequested = false;
    });
    storeState();
  }

  @override
  void initState() {
    super.initState();
    data = widget.data;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_restored) {
      _restored = true;
      restoreState(
        PageStorage.of(context).readState(context, identifier: _storageId),
      );
    }
    widget.refreshHandlerCallback(refresh);
  }

  void load() {
    // build() calls load() while loading; without this guard every rebuild
    // while the request was in flight started a duplicate source request and
    // made tab switches much slower on the network-heavy sources.
    if (_loadRequested) return;
    _loadRequested = true;
    data.loadMultiPart!().then((res) {
      if (!mounted) return;
      setState(() {
        loading = false;
        if (res.error) {
          message = res.errorMessage;
        } else {
          parts = res.data;
        }
      });
      storeState();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      load();
      if (!isMiuixStyle) {
        return const Center(child: CircularProgressIndicator());
      }
      const spinner = SizedBox(
        width: 26,
        height: 26,
        child: CircularProgressIndicator(strokeWidth: 2.6),
      );
      if (isLiquidGlassStyle) {
        return Center(
          child: _exploreMatteSurface(
            context,
            radius: 26,
            padding: const EdgeInsets.all(18),
            child: spinner,
          ),
        );
      }
      return Center(
        child: AppGlassSurface(
          radius: 26,
          blur: 18,
          padding: const EdgeInsets.all(18),
          child: spinner,
        ),
      );
    } else if (message != null) {
      final error = NetworkError(
        message: message!,
        retry: () {
          setState(() {
            loading = true;
            message = null;
            _loadRequested = false;
          });
        },
        withAppbar: false,
      );
      if (!isMiuixStyle) {
        return error;
      }
      return _exploreGlassCard(context, error);
    } else {
      return buildPage();
    }
  }

  Widget buildPage() {
    return MiuixRollingHeaderScrollListener(
      child: SmoothCustomScrollView(
        key: const PageStorageKey('scroll'),
        controller: widget.controller,
        scrollbarTopPadding: isMiuixStyle
            ? _exploreContentTopInset(context)
            : 0,
        slivers: [
          if (isMiuixStyle) _exploreTopInsetSliver(context),
          ..._buildPage(context),
        ],
      ),
    );
  }

  Iterable<Widget> _buildPage(BuildContext context) sync* {
    for (var part in parts!) {
      yield* _buildExplorePagePart(context, part, widget.comicSourceKey);
    }
  }
}
