part of 'favorites_page.dart';

/// Height of the glass filter row shown beneath the shared Miuix title bar.
/// It sits inside the extra 56px of the shared gradient band.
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
/// the names do not fit; the trailing page action (normally a single "More"
/// button) stays fixed at the right edge. Opening the full folder list lives
/// inside that "More" menu, so there is no second row of round controls.
class _MiuixFavoritesBar extends StatelessWidget {
  const _MiuixFavoritesBar({
    required this.favPage,
    this.actions = const <Widget>[],
  });

  final _FavoritesPageState favPage;

  /// Circular glass buttons shown before the fixed folder-list button.
  final List<Widget> actions;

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
    return SizedBox(
      height: _kMiuixFavoritesBarHeight,
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.only(left: 12 + padding.left, right: 4),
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
            ),
          ),
          for (final action in actions) ...[const SizedBox(width: 6), action],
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

/// Pins the glass filter bar under the shared title while the content scrolls.
/// The sliver extent contains the top safe-area/header inset so the bar sits
/// immediately below the shared 56px title row, inside the gradient band.
class _MiuixFavoritesBarDelegate extends SliverPersistentHeaderDelegate {
  const _MiuixFavoritesBarDelegate({
    required this.favPage,
    required this.actions,
    required this.topInset,
  });

  final _FavoritesPageState favPage;
  final List<Widget> actions;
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
    return Padding(
      padding: EdgeInsets.only(top: topInset),
      child: _MiuixFavoritesBar(favPage: favPage, actions: actions),
    );
  }

  @override
  bool shouldRebuild(covariant _MiuixFavoritesBarDelegate oldDelegate) {
    return true;
  }
}

/// Sliver form of the glass filter bar, for the favorites scroll views.
Widget _miuixFavoritesBarSliver(
  BuildContext context, {
  required _FavoritesPageState favPage,
  List<Widget> actions = const <Widget>[],
}) {
  return SliverPersistentHeader(
    pinned: true,
    delegate: _MiuixFavoritesBarDelegate(
      favPage: favPage,
      actions: actions,
      topInset: MediaQuery.paddingOf(context).top,
    ),
  );
}

/// Non-scroll form of the glass filter bar, for loading/error columns.
Widget _miuixFavoritesBarHost(
  BuildContext context, {
  required _FavoritesPageState favPage,
  List<Widget> actions = const <Widget>[],
}) {
  return Padding(
    padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
    child: _MiuixFavoritesBar(favPage: favPage, actions: actions),
  );
}

/// The overview "More" menu: creating/sorting folders and opening the folder
/// list. This is the only secondary action entry of the overview page.
Future<void> _showMiuixOverviewMenu(
  BuildContext context,
  _FavoritesPageState favPage,
) async {
  await showAppGlassActionMenu(
    context: context,
    semanticLabel: 'more'.tl,
    entries: [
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
      MenuEntry(
        icon: Icons.format_list_bulleted_rounded,
        text: "Folders".tl,
        onClick: favPage.showFolderSelector,
      ),
    ],
  );
}

/// Shows the standard [MenuEntry] list as the compact glass popup menu on
/// Miuix. Entries keep their original handlers, so Material and Miuix share
/// behavior. A "Folders" item is appended so the folder list stays reachable
/// without its own round button in the bar.
Future<void> _showMiuixOverflowMenu(
  BuildContext context,
  List<MenuEntry> entries,
) async {
  final favPage = context.findAncestorStateOfType<_FavoritesPageState>();
  await showAppGlassActionMenu(
    context: context,
    semanticLabel: 'more'.tl,
    entries: [
      ...entries,
      if (favPage != null)
        MenuEntry(
          icon: Icons.format_list_bulleted_rounded,
          text: "Folders".tl,
          onClick: favPage.showFolderSelector,
        ),
    ],
  );
}

/// The single trailing "More" button of a network favorites page. Tapping it
/// opens [_showMiuixOverflowMenu] with the page's regular entries; the folder
/// list entry is appended there.
Widget _miuixFavoritesMoreButton(
  BuildContext context,
  List<MenuEntry> entries,
) {
  return AppGlassCircleButton(
    key: const ValueKey('miuix_favorites_more_button'),
    icon: Icons.more_horiz,
    tooltip: 'more'.tl,
    size: 40,
    iconSize: 20,
    onPressed: () => _showMiuixOverflowMenu(context, entries),
  );
}
