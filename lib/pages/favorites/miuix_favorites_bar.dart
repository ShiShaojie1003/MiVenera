part of 'favorites_page.dart';

/// Height of the glass filter row shown beneath the shared Miuix header's
/// rolling title band. It sits inside the extra 56px of the shared gradient
/// band.
const double _kMiuixFavoritesBarHeight = 48;

/// Top-level local folders shown as filter chips, in the folder-tree order.
List<String> _miuixFavoriteRoots() {
  return LocalFavoritesManager().folderTree.childrenOf(null);
}

/// The horizontal row of glass filter chips used by every favorites view in
/// the Miuix (HyperOS) style.
///
/// The first chip, "All", returns to the favorites overview. The remaining
/// chips open the top-level local folders. The chip row scrolls sideways when
/// the names do not fit. The page's "More" button lives in the shared top bar
/// beside Search, so the row has no trailing round controls other than the
/// folder-list restore button on wide windows whose sidebar was hidden.
class _MiuixFavoritesBar extends StatelessWidget {
  const _MiuixFavoritesBar({required this.favPage});

  final _FavoritesPageState favPage;

  @override
  Widget build(BuildContext context) {
    final roots = _miuixFavoriteRoots();
    final isOverview = !favPage.isNetwork && favPage.folder == null;
    final padding = MediaQuery.paddingOf(context);
    final layout = _FavoritesLayout.of(context);
    // On windows wide enough for the docked folder list, the docked sidebar
    // carries its own hide button; once hidden, bring it back from the bar
    // (the glass folder button opens the selector drawer instead).
    final showSidebarButton =
        (layout?.canDock ?? false) && !(layout?.docked ?? false);
    final selectedIndex = isOverview
        ? 0
        : (favPage.folder == null ? 0 : roots.indexOf(favPage.folder!) + 1);
    final filterControl = isLiquidGlassStyle
        ? Align(
            alignment: Alignment.centerLeft,
            child: AppLiquidSegmentedTabs(
              key: const ValueKey('liquid-glass-favorites-segmented-control'),
              segments: [
                AppLiquidSegment(label: "All".tl, id: 'all'),
                for (final root in roots)
                  AppLiquidSegment(label: _localFolderTitle(root), id: root),
              ],
              selectedIndex: selectedIndex.clamp(0, roots.length).toInt(),
              continuousPosition: favPage.folderPageContinuousPosition,
              onSelected: (index) {
                if (index == 0) {
                  favPage.setFolder(false, null);
                } else if (index - 1 < roots.length) {
                  favPage.setFolder(false, roots[index - 1]);
                }
              },
              height: _kMiuixFavoritesBarHeight,
            ),
          )
        : SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            // The enclosing Padding supplies the safe-area, leading inset and
            // trailing gap for both the legacy chips and the segmented control.
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                AppGlassChip(
                  key: const ValueKey('miuix_favorites_chip_all'),
                  label: "All".tl,
                  height: 38,
                  selected: isOverview,
                  onTap: () => favPage.setFolder(false, null),
                ),
                for (final root in roots) ...[
                  const SizedBox(width: 8),
                  AppGlassChip(
                    key: ValueKey('miuix_favorites_chip_$root'),
                    label: _localFolderTitle(root),
                    height: 38,
                    selected: !favPage.isNetwork && favPage.folder == root,
                    onTap: () => favPage.setFolder(false, root),
                  ),
                ],
              ],
            ),
          );
    return SizedBox(
      height: _kMiuixFavoritesBarHeight,
      child: Row(
        children: [
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(left: 12 + padding.left, right: 4),
              child: filterControl,
            ),
          ),
          if (showSidebarButton) ...[
            const SizedBox(width: 6),
            AppGlassCircleButton(
              key: const ValueKey('miuix_favorites_sidebar_button'),
              icon: Icons.menu_open_rounded,
              tooltip: "Show folder list".tl,
              size: 40,
              iconSize: 20,
              onPressed: () => favPage.setSidebarHidden(false),
            ),
          ],
          SizedBox(width: 12 + padding.right),
        ],
      ),
    );
  }
}

/// Pins the glass filter bar directly below the shared action row and rolling
/// title while the content scrolls. The sliver extent contains the top safe
/// area plus the shared header height, so the bar sits inside the gradient
/// band right under the title.
///
/// The pinned extent stays at the expanded header height: when the page is
/// scrolled by `collapse * titleExtent` the bar travels up by the same amount,
/// so it stays glued to the bottom of the rolling header and to the top of the
/// scrolling content while the page scrolls under both.
class _MiuixFavoritesBarDelegate extends SliverPersistentHeaderDelegate {
  const _MiuixFavoritesBarDelegate({
    required this.favPage,
    required this.topInset,
  });

  final _FavoritesPageState favPage;
  final double topInset;

  @override
  double get minExtent => topInset + _kMiuixFavoritesBarHeight;

  @override
  double get maxExtent => topInset + _kMiuixFavoritesBarHeight;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final bar = _MiuixFavoritesBar(favPage: favPage);
    return Padding(
      padding: EdgeInsets.only(top: topInset),
      child: _miuixCollapsingBar(context, bar),
    );
  }

  @override
  bool shouldRebuild(covariant _MiuixFavoritesBarDelegate oldDelegate) {
    return true;
  }
}

/// Moves [bar] up with the shared rolling header's collapse progress.
///
/// Only the Miuix overlay header moves its pill row; plain Miuix without the
/// overlay and MaterialDesign keep the bar below the static title/toolbar.
/// The collapse notifier is listened to directly (no `setState`), so every
/// drag step of the outer scroll view moves the bar in the same frame.
Widget _miuixCollapsingBar(BuildContext context, Widget bar) {
  return MiuixCollapsingHeaderBar(
    key: const ValueKey('favorites-collapsing-filter-bar'),
    child: bar,
  );
}

/// Sliver form of the glass filter bar, for the favorites scroll views.
Widget _miuixFavoritesBarSliver(
  BuildContext context, {
  required _FavoritesPageState favPage,
}) {
  return SliverPersistentHeader(
    pinned: true,
    delegate: _MiuixFavoritesBarDelegate(
      favPage: favPage,
      topInset: MediaQuery.paddingOf(context).top,
    ),
  );
}

/// Transparent leading sliver for folder pages hosted beneath the fixed
/// Liquid Glass filter bar in the folder pager.
///
/// The bar itself stays still in the pager's Stack while only its capsule
/// indicator follows the page swipe; pages reserve exactly the bar row here
/// (mirroring Explore/Categories) so their content starts below the pills and
/// can scroll behind them. [MiuixHeaderPendingInset] removes the pending
/// collapse distance when the shared header is already collapsed.
Widget _miuixFavoritesTopInsetSliver(BuildContext context) {
  return SliverToBoxAdapter(
    child: MiuixHeaderPendingInset(
      builder: (context, pending) => SizedBox(
        height:
            MediaQuery.paddingOf(context).top +
            _kMiuixFavoritesBarHeight -
            pending,
      ),
    ),
  );
}

/// Non-scroll form of the glass filter bar, for loading/error columns.
Widget _miuixFavoritesBarHost(
  BuildContext context, {
  required _FavoritesPageState favPage,
}) {
  final topInset = MediaQuery.paddingOf(context).top;
  final bar = _MiuixFavoritesBar(favPage: favPage);
  final collapse = MiuixRollingHeaderScope.collapseOf(context);
  if (collapse == null || !isUnderMiuixOverlayHeader(context)) {
    return Padding(
      padding: EdgeInsets.only(top: topInset),
      child: bar,
    );
  }
  // Keep the bar's layout origin at the resting pill top so the shared
  // collapsing header can paint its gradient backdrop from the pane's top
  // edge while translating the capsules with the collapse/overscroll state.
  return Padding(
    padding: EdgeInsets.only(top: topInset),
    child: _miuixCollapsingBar(context, bar),
  );
}

/// The overview entries of the shared More menu: creating/sorting folders and
/// opening the folder list.
List<MenuEntry> _miuixOverviewMenuEntries(_FavoritesPageState favPage) => [
  MenuEntry(
    icon: Icons.create_new_folder_outlined,
    text: "Create Folder".tl,
    onClick: () => favPage.createFolder(null),
  ),
  MenuEntry(
    icon: Icons.sort_rounded,
    text: "Sort".tl,
    onClick: () => sortFolders(),
  ),
  _miuixFoldersMenuEntry(favPage),
];

/// Entry that opens the folder list. Appended to every favorites view's
/// overflow so the folder list stays reachable without its own round button.
MenuEntry _miuixFoldersMenuEntry(_FavoritesPageState favPage) => MenuEntry(
  icon: Icons.format_list_bulleted_rounded,
  text: "Folders".tl,
  onClick: favPage.showFolderSelector,
);
