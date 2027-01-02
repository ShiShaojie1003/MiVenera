import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_miuix/miuix.dart' as miuix;
import 'package:venera/foundation/appdata.dart';
import 'package:venera/pages/categories_page.dart';
import 'package:venera/pages/comic_details_page/comic_page.dart';
import 'package:venera/pages/random_comic_draw_dialog.dart';
import 'package:venera/pages/search_page.dart';
import 'package:venera/pages/settings/settings_page.dart';
import 'package:venera/pages/tasks_page.dart';
import 'package:venera/theme/miuix/miuix_motion.dart';
import 'package:venera/theme/miuix/miuix_motion_coordinator.dart';
import 'package:venera/theme/miuix/miuix_page_transitions.dart';
import 'package:venera/theme/miuix/miuix_search_pull_geometry.dart';
import 'package:venera/theme/miuix/miuix_shared_motion.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/translations.dart';

import '../components/components.dart';
import '../foundation/app.dart';
import 'explore_page.dart';
import 'favorites/favorites_page.dart';
import 'home_page.dart';

class MainPage extends StatefulWidget {
  const MainPage({super.key});

  /// Position of the favorites tab; also the stored `initialPage` value.
  static const favoritesIndex = 1;

  @override
  State<MainPage> createState() => _MainPageState();
}

class _MainPageState extends State<MainPage> with TickerProviderStateMixin {
  late final NaviObserver _observer;

  /// App-wide coordinator (root [MiuixMotionScope]) or a locally owned one for
  /// harnesses that pump [MainPage] without the app shell.
  MiuixMotionCoordinator? _scopeMotion;
  MiuixMotionCoordinator? _ownedMotion;

  MiuixMotionCoordinator get _motion =>
      _scopeMotion ?? (_ownedMotion ??= MiuixMotionCoordinator(vsync: this));

  static const _searchRouteLabel = 'SearchPage';

  GlobalKey<NavigatorState>? _navigatorKey;

  /// Whether the global search route is currently mounted over the shell.
  /// The toolbar search button is hidden for the whole presentation so the
  /// closing capsule can land on its slot without showing a duplicate circle.
  bool _searchPresented = false;

  final GlobalKey<NaviPaneState> _naviPaneKey = GlobalKey<NaviPaneState>();

  final _homeController = HomePageController();
  final _syncController = HomeSyncController();

  // Pages are constructed on demand: `NaviPane` calls `pageBuilder` only the
  // first time a tab is visited, then keeps that page mounted offstage. This
  // avoids building the heavy home/favorites/explore/categories subtrees at
  // startup and keeps each page's state when switching back to it.
  Widget _buildPage(int page) {
    return switch (page) {
      MainPage.favoritesIndex => const FavoritesPage(
        key: PageStorageKey('favorites'),
      ),
      2 => const ExplorePage(key: PageStorageKey('explore')),
      3 => const CategoriesPage(key: PageStorageKey('categories')),
      _ => HomePage(controller: _homeController),
    };
  }

  void to(
    Widget Function() widget, {
    bool preventDuplicate = false,
    PageTransitionsBuilder? transition,
    Duration? transitionDuration,
    Duration? reverseTransitionDuration,
    String? label,
  }) async {
    if (preventDuplicate) {
      var page = widget();
      if ("/${page.runtimeType}" == _observer.routes.last.toString()) return;
    }
    _navigatorKey!.currentContext!.to(
      widget,
      transition: transition,
      transitionDuration: transitionDuration,
      reverseTransitionDuration: reverseTransitionDuration,
      label: label,
    );
  }

  void back() {
    _navigatorKey!.currentContext!.pop();
  }

  /// Opens the global search page from the toolbar action.
  ///
  /// A tap uses the regular shared-Hero flight (it naturally starts at 0), so
  /// no handoff token is needed.
  void _openSearch() {
    if (!mounted) return;
    if (_observer.routes.isNotEmpty &&
        _observer.routes.last.toString() == '/$_searchRouteLabel') {
      _motion.abortHandoff(MiuixMotionChannel.globalSearch);
      return;
    }
    _pushSearch(null);
  }

  /// Opens search after the top-edge pull preview was handed off.
  void _openSearchFromPull() {
    if (!mounted || _homeController.isEditing) {
      _motion.abortHandoff(MiuixMotionChannel.globalSearch);
      return;
    }
    final coordinator = _motion;
    final token = coordinator.pendingHandoff(MiuixMotionChannel.globalSearch);
    if (_observer.routes.isNotEmpty &&
        _observer.routes.last.toString() == '/$_searchRouteLabel') {
      coordinator.abortHandoff(MiuixMotionChannel.globalSearch);
      return;
    }
    _pushSearch(token);
  }

  Rect _fallbackSearchButtonRect() {
    final size = MediaQuery.sizeOf(context);
    final padding = MediaQuery.paddingOf(context);
    return Rect.fromLTWH(
      size.width - 16.0 - padding.right - 42.0,
      padding.top + 7.0,
      42.0,
      42.0,
    );
  }

  void _pushSearch(MotionHandoffToken? token) {
    if (!mounted) {
      token?.coordinator.abortHandoff(MiuixMotionChannel.globalSearch);
      return;
    }
    final navState = _naviPaneKey.currentState;
    final closeTarget =
        navState?.searchButtonGlobalRect ?? _fallbackSearchButtonRect();
    Rect? openOrigin;
    final configuration = token?.configuration;
    if (configuration is MiuixSearchPullGeometry) {
      openOrigin = navState?.globalizePaneRect(configuration.currentFieldRect);
    }
    openOrigin ??= closeTarget;
    if (!_searchPresented) {
      setState(() => _searchPresented = true);
    }
    _navigatorKey!.currentContext!.to(
      () => token == null
          ? const SearchPage(useSharedHero: false)
          : MiuixSearchHandoff(
              token: token,
              child: const SearchPage(useSharedHero: false),
            ),
      transition: MiuixSearchPageTransitionsBuilder(
        originRect: openOrigin,
        // The closing capsule always shrinks into the original circular
        // toolbar button, regardless of whether the page opened from a pull
        // preview or a tap.
        closeTargetRect: closeTarget,
        onClosed: () {
          if (!mounted) return;
          if (_searchPresented) {
            setState(() => _searchPresented = false);
          }
        },
      ),
      transitionDuration: MiuixMotion.searchPageOpen,
      reverseTransitionDuration: MiuixMotion.searchPageClose,
      label: _searchRouteLabel,
    );
  }

  @override
  void initState() {
    _observer = NaviObserver();
    _navigatorKey = GlobalKey();
    App.mainNavigatorKey = _navigatorKey;
    index = int.tryParse(appdata.settings['initialPage'].toString()) ?? 0;
    _homeController.addListener(_onHomeStateChanged);
    _syncController.addListener(_onHomeStateChanged);
    super.initState();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scopeMotion = MiuixMotionScope.maybeOf(context);
  }

  @override
  void dispose() {
    _ownedMotion?.dispose();
    _ownedMotion = null;
    _homeController.removeListener(_onHomeStateChanged);
    _syncController.removeListener(_onHomeStateChanged);
    _homeController.dispose();
    _syncController.dispose();
    super.dispose();
  }

  void _onHomeStateChanged() {
    if (!mounted) return;
    // A descendant (HomePage) may report state from its build/initState; defer
    // the rebuild so we never call setState during the build phase.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    } else {
      setState(() {});
    }
  }

  var index = 0;

  @override
  Widget build(BuildContext context) {
    // Mirrors the condition NaviPane uses before drawing its Miuix overlay so
    // plain MaterialApp harnesses keep the legacy header and behavior.
    final miuixChrome =
        isMiuixStyle && miuix.MiuixTheme.maybeOf(context) != null;
    final editingHome = _homeController.isEditing;
    return NaviPane(
      key: _naviPaneKey,
      initialPage: index,
      observer: _observer,
      navigatorKey: _navigatorKey!,
      paneItems: [
        PaneItemEntry(
          label: 'Home'.tl,
          icon: Icons.home_outlined,
          activeIcon: Icons.home,
        ),
        PaneItemEntry(
          label: 'Favorites'.tl,
          icon: Icons.local_activity_outlined,
          activeIcon: Icons.local_activity,
        ),
        PaneItemEntry(
          label: 'Explore'.tl,
          icon: Icons.explore_outlined,
          activeIcon: Icons.explore,
        ),
        PaneItemEntry(
          label: 'Categories'.tl,
          icon: Icons.category_outlined,
          activeIcon: Icons.category,
        ),
      ],
      onPageChanged: (i) {
        setState(() {
          index = i;
        });
      },
      // Pages with a floating 48dp pill row (Favorites, Explore, Categories)
      // reserve that row below the title. The shared gradient band ends at
      // the pill top so its blur/tint can never cover the interactive chips.
      miuixHeaderExtent: (page) => switch (page) {
        0 => 0,
        _ => 48,
      },
      onTopPullSearch: _openSearchFromPull,
      suppressSearchAction: _searchPresented,
      motion: _motion,
      paneActions: [
        if (index != 0 || isMiuixStyle)
          PaneActionEntry(
            icon: Icons.search,
            label: "Search".tl,
            onTap: _openSearch,
          ),
        // Home used to keep edit and sync inside its glass search header.
        // In Miuix those controls move into the shared overflow menu.
        if (miuixChrome && index == 0) ...[
          PaneActionEntry(
            icon: editingHome ? Icons.check_rounded : Icons.tune_rounded,
            label: editingHome ? 'Done'.tl : 'Edit Home'.tl,
            miuixOverflow: true,
            onTap: _homeController.toggleEditMode,
          ),
          if (_syncController.isConfigured)
            PaneActionEntry(
              icon: _syncController.hasError ? Icons.sync_problem : Icons.sync,
              label: _syncController.isSyncing
                  ? 'Syncing Data'.tl
                  : _syncController.hasError
                  ? 'Sync failed'.tl
                  : _syncController.hasPendingChanges
                  ? 'Changes pending upload'.tl
                  : 'Sync Data'.tl,
              miuixOverflow: true,
              onTap: _syncController.sync,
            ),
          if (_homeController.holiday != null)
            PaneActionEntry(
              icon: Icons.card_giftcard_rounded,
              label: 'Open holiday card'.tl,
              miuixOverflow: true,
              onTap: _homeController.openHolidayCard,
            ),
        ],
        // The favorites page contributes its folder actions to this shared
        // overflow menu, so every main tab keeps the same single More button
        // beside Search.
        PaneActionEntry(
          icon: Icons.style_outlined,
          label: 'Draw a comic'.tl,
          miuixOverflow: true,
          onTap: () async {
            final comic = await showRandomComicDrawDialog(context);
            if (!mounted || comic == null) return;
            final coverImage = findImageProvider(comic);
            MiuixComicCoverFlight.precacheUnawaited(context, coverImage);
            to(
              () => ComicPage(
                id: comic.id,
                sourceKey: comic.sourceKey,
                cover: comic.cover,
                title: comic.title,
                coverImage: coverImage,
              ),
            );
          },
        ),
        PaneActionEntry(
          icon: Icons.assignment_outlined,
          label: "Tasks".tl,
          miuixOverflow: true,
          onTap: () {
            to(() => const TasksPage(), preventDuplicate: true);
          },
        ),
        PaneActionEntry(
          icon: Icons.settings,
          label: "Settings".tl,
          miuixOverflow: true,
          miuixInstantDismiss: true,
          onTap: () {
            to(
              () => const SettingsPage(),
              preventDuplicate: true,
              transitionDuration: isMiuixStyle
                  ? MiuixMotion.settingsPush
                  : null,
              reverseTransitionDuration: isMiuixStyle
                  ? MiuixMotion.settingsPop
                  : null,
            );
          },
        ),
      ],
      pageBuilder: _buildPage,
    );
  }
}
