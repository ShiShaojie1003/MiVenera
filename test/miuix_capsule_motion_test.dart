import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart' as fm;
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/components.dart';
import 'package:venera/components/miuix_gradient_bar.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/foundation/comic_source/comic_source.dart';
import 'package:venera/foundation/favorites.dart';
import 'package:venera/foundation/history.dart';
import 'package:venera/foundation/res.dart';
import 'package:venera/pages/categories_page.dart';
import 'package:venera/pages/explore_page.dart';
import 'package:venera/pages/favorites/favorites_page.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/translations.dart';

/// Widget tests for the capsule (pill) rows of Favorites, Explore and
/// Categories following the shared rolling header continuously.
///
/// Expanded, the title band (56dp) sits between the action row and the pill
/// row. Scrolling the page up by 56dp collapses the title into the action row
/// while the pill row travels up by exactly the same distance, staying glued
/// under the action row and on top of the scrolling content.
const double _kTitleExtent = 56;

/// Drag steps (about 98 logical pixels in total) used to walk the page through
/// every intermediate collapse progress, starting from rest.
const List<Offset> _kDragUpSteps = [
  Offset(0, -14),
  Offset(0, -12),
  Offset(0, -12),
  Offset(0, -12),
  Offset(0, -12),
  Offset(0, -12),
  Offset(0, -12),
  Offset(0, -12),
];

const List<Offset> _kDragDownSteps = [
  Offset(0, 14),
  Offset(0, 12),
  Offset(0, 12),
  Offset(0, 12),
  Offset(0, 12),
  Offset(0, 12),
  Offset(0, 12),
  Offset(0, 12),
];

ThemeData _baseTheme() =>
    ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue));

ComicSource _fixtureSource({
  required String key,
  required String name,
  CategoryData? categoryData,
  List<ExplorePageData> explorePages = const [],
}) {
  return ComicSource(
    name,
    key,
    null, // account
    categoryData,
    null, // categoryComicsData
    null, // favoriteData
    explorePages,
    null, // searchPageData
    null, // settings
    null, // loadComicInfo
    null, // loadComicThumbnail
    null, // loadComicPages
    null, // getImageLoadingConfig
    null, // getThumbnailLoadingConfig
    '', // filePath
    '', // url
    '1', // version
    null, // commentsLoader
    null, // sendCommentFunc
    null, // chapterCommentsLoader
    null, // sendChapterCommentFunc
    null, // likeOrUnlikeComic
    null, // voteCommentFunc
    null, // likeCommentFunc
    null, // idMatcher
    null, // translations
    null, // handleClickTagEvent
    null, // onTagSuggestionSelected
    null, // linkHandler
    false, // enableTagsSuggestions
    false, // enableTagsTranslate
    null, // starRatingFunc
    null, // archiveDownloader
  );
}

/// Pumps [pages] inside the real [NaviPane] shell (mirroring MainPage) so each
/// page is wrapped in its own rolling-header scope and the shared Miuix overlay
/// header is exercised.
Future<void> _pumpNaviPane(
  WidgetTester tester, {
  required List<PaneItemEntry> items,
  required List<Widget> pages,
  required double Function(int page) headerExtent,
  bool miuix = true,
  int initialPage = 0,
  Size size = const Size(390, 844),
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);

  final navigator = GlobalKey<NavigatorState>();
  App.mainNavigatorKey = navigator;
  final base = _baseTheme();
  await tester.pumpWidget(
    MaterialApp(
      navigatorKey: App.rootNavigatorKey,
      theme: miuix ? MiuixTheme.apply(base) : base,
      builder: miuix
          ? (context, child) => fm.MiuixTheme(
              data: fm.MiuixThemeData(
                colors: hyperOsMiuixColors(
                  seed: Theme.of(context).colorScheme.primary,
                  dark: false,
                ),
                textStyles: fm.defaultTextStyles(),
                brightness: Brightness.light,
              ),
              child: child!,
            )
          : null,
      home: Material(
        type: MaterialType.transparency,
        child: NaviPane(
          navigatorKey: navigator,
          observer: NaviObserver(),
          initialPage: initialPage,
          paneItems: items,
          paneActions: const [],
          miuixHeaderExtent: headerExtent,
          pageBuilder: (index) => pages[index],
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

/// The outermost vertical scrollable inside [scope].
ScrollableState _verticalScrollable(WidgetTester tester, Finder scope) {
  final states = find
      .descendant(of: scope, matching: find.byType(Scrollable))
      .evaluate()
      .map((element) => (element as StatefulElement).state)
      .whereType<ScrollableState>()
      .where(
        (state) =>
            state.axisDirection == AxisDirection.down ||
            state.axisDirection == AxisDirection.up,
      );
  expect(
    states,
    isNotEmpty,
    reason: 'expected a vertical scrollable in $scope',
  );
  return states.first;
}

/// Drags [scrollableScope] in small steps and, after every pointer move,
/// checks that [capsuleTop] still equals the position dictated by the current
/// scroll offset (`restTop - 56 * collapse`).
Future<List<(double, double)>> _dragAndSample(
  WidgetTester tester, {
  required Finder scrollableScope,
  required double Function() capsuleTop,
  required double restTop,
  required List<Offset> steps,
}) async {
  final position = _verticalScrollable(tester, scrollableScope).position;
  final gesture = await tester.startGesture(tester.getCenter(scrollableScope));
  final samples = <(double, double)>[];
  for (final step in steps) {
    await gesture.moveBy(step);
    await tester.pump(const Duration(milliseconds: 16));
    final pixels = position.pixels;
    final progress = (pixels / _kTitleExtent).clamp(0.0, 1.0).toDouble();
    // A top overscroll moves the whole header group down with the list.
    final overscroll = pixels < 0.0 ? -pixels : 0.0;
    final expectedTop = restTop - _kTitleExtent * progress + overscroll;
    final top = capsuleTop();
    expect(
      top,
      closeTo(expectedTop, 0.05),
      reason: 'capsule row must follow the drag continuously: pixels=$pixels',
    );
    samples.add((pixels, top));
  }
  // Give the pointer a rest before lifting it so no fling is started, then let
  // the scroll view settle.
  await tester.pump(const Duration(milliseconds: 200));
  await gesture.up();
  await tester.pumpAndSettle();
  return samples;
}

/// Scrolling down auto-hides the floating bottom capsule; a short pull-down
/// brings it back without changing a header that is still collapsed.
Future<void> _revealBottomBar(WidgetTester tester, Finder scroll) async {
  await tester.drag(scroll, const Offset(0, 96));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 240));
}

void _createFavoriteFolders() {
  for (var i = 0; i < 24; i++) {
    LocalFavoritesManager().createFolder(
      'Folder ${i.toString().padLeft(2, '0')}',
    );
  }
}

Future<String> _addExploreFixture(String key) async {
  final source = _fixtureSource(
    key: key,
    name: 'Capsule Explore Source',
    explorePages: [
      ExplorePageData(
        'Paged Explore',
        ExplorePageType.multiPageComicList,
        (page) async => Res([
          for (var i = 0; i < 24; i++)
            Comic(
              'Paged Comic $page-$i',
              '',
              'paged-$page-$i',
              null,
              null,
              '',
              key,
              null,
              null,
            ),
        ]),
        null,
        null,
        null,
      ),
    ],
  );
  ComicSourceManager().add(source);
  addTearDown(() => ComicSourceManager().remove(key));
  appdata.settings['explore_pages'] = ['Paged Explore'];
  return key;
}

Future<String> _addCategoryFixture(String key) async {
  final categoryKey = '${key}_category';
  final source = _fixtureSource(
    key: key,
    name: 'Capsule Category Source',
    categoryData: CategoryData(
      title: 'Cartoon',
      categories: [
        FixedCategoryPart('Popular', [
          for (var i = 0; i < 80; i++)
            CategoryItem(
              'Tag $i',
              PageJumpTarget(key, 'category', {'category': 'Tag $i'}),
            ),
        ]),
      ],
      enableRankingPage: false,
      key: categoryKey,
      buttons: const [],
    ),
  );
  ComicSourceManager().add(source);
  addTearDown(() => ComicSourceManager().remove(key));
  appdata.settings['categories'] = [categoryKey];
  return categoryKey;
}

void main() {
  late Directory dataDir;
  late String originalDataPath;
  final manager = LocalFavoritesManager();
  final allChip = find.byKey(const ValueKey('miuix_favorites_chip_all'));
  final favoritesItem = PaneItemEntry(
    label: 'Favorites',
    icon: Icons.favorite_outline,
    activeIcon: Icons.favorite,
  );
  final exploreItem = PaneItemEntry(
    label: 'Explore',
    icon: Icons.explore_outlined,
    activeIcon: Icons.explore,
  );
  final categoriesItem = PaneItemEntry(
    label: 'Categories',
    icon: Icons.category_outlined,
    activeIcon: Icons.category,
  );
  // Mirrors the real MainPage order: Home(0), Favorites(1), Explore(2),
  // Categories(3) — ExplorePage.onNaviItemTapped relies on index 2.
  final homeItem = PaneItemEntry(
    label: 'Home',
    icon: Icons.home_outlined,
    activeIcon: Icons.home,
  );

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await AppTranslation.init();
    originalDataPath = App.dataPath;
    dataDir = Directory.systemTemp.createTempSync('venera-capsule-motion-');
    App.dataPath = dataDir.path;
    await appdata.init();
    await HistoryManager().init();
    await manager.init();
  });

  tearDownAll(() async {
    manager.close();
    HistoryManager().close();
    App.dataPath = originalDataPath;
    App.mainNavigatorKey = null;
    for (var attempt = 0; attempt < 20; attempt++) {
      try {
        dataDir.deleteSync(recursive: true);
        return;
      } on FileSystemException {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }
    dataDir.deleteSync(recursive: true);
  });

  setUp(() {
    appdata.settings['language'] = 'en-US';
    appdata.settings[kSystemStyleKey] = 'miuix';
    appdata.settings['explore_pages'] = <String>[];
    appdata.settings['categories'] = <String>[];
    for (final key in [
      'favoriteFolder',
      'favoriteExpandedFolders',
      'favoriteSidebarHidden',
    ]) {
      appdata.implicitData.remove(key);
    }
    for (final folder in manager.folderNames) {
      if (manager.existsFolder(folder)) manager.deleteFolder(folder);
    }
  });

  /// Lets the implicit-data writes the pages started finish, since their file
  /// IO is real and fake time alone never completes it.
  Future<void> settleWrites(WidgetTester tester) async {
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 25));
    }
  }

  testWidgets('favorites filter row follows the drag continuously', (
    tester,
  ) async {
    _createFavoriteFolders();
    await _pumpNaviPane(
      tester,
      items: [favoritesItem],
      pages: const [FavoritesPage()],
      headerExtent: (_) => 56,
    );
    expect(tester.takeException(), isNull);

    final page = find.byType(FavoritesPage);
    final scroll = find
        .descendant(of: page, matching: find.byType(SmoothCustomScrollView))
        .first;
    double chipTop() => tester.getRect(allChip).top;
    // The 38dp chip is vertically centred in the 48dp row.
    double rowTop() => chipTop() - 5;

    const restTop = 112.0;
    expect(rowTop(), restTop);
    expect(chipTop(), restTop + 5);

    // Dragging up walks the row through the intermediate collapse progress
    // and finally pins it directly under the action row.
    final up = await _dragAndSample(
      tester,
      scrollableScope: scroll,
      capsuleTop: rowTop,
      restTop: restTop,
      steps: _kDragUpSteps,
    );
    expect(
      up.any((sample) => sample.$1 > 0.5 && sample.$1 < _kTitleExtent - 0.5),
      isTrue,
      reason: 'the drag must pass through a mid-collapse frame: $up',
    );
    expect(up.last.$1, greaterThan(_kTitleExtent));
    expect(rowTop(), closeTo(restTop - _kTitleExtent, 0.05));
    expect(chipTop(), closeTo(restTop - _kTitleExtent + 5, 0.05));
    final position = _verticalScrollable(tester, scroll).position;
    expect(position.pixels, greaterThan(_kTitleExtent));
    expect(
      tester.getRect(find.byType(MiuixGradientTopBar)).bottom,
      closeTo(MiuixGradientBarDefaults.barHeight, 0.05),
    );

    // At exactly collapse = 1 the scrolling overview is glued to the bottom
    // of the moved row: the pinned sliver leaves no 56dp hole behind.
    position.jumpTo(_kTitleExtent);
    await tester.pump();
    expect(rowTop(), closeTo(restTop - _kTitleExtent, 0.05));
    final section = find.descendant(of: scroll, matching: find.text('Local'));
    expect(section, findsOneWidget);
    // _SectionTitle adds 12dp of top padding above its text.
    expect(
      tester.getRect(section).top - 12,
      closeTo(restTop + 48 - _kTitleExtent, 0.05),
    );

    // Dragging back down restores the expanded position continuously.
    final down = await _dragAndSample(
      tester,
      scrollableScope: scroll,
      capsuleTop: rowTop,
      restTop: restTop,
      steps: _kDragDownSteps,
    );
    expect(
      down.any((sample) => sample.$1 > 0.5 && sample.$1 < _kTitleExtent - 0.5),
      isTrue,
      reason: 'the reverse drag must pass through a mid-collapse frame: $down',
    );
    expect(_verticalScrollable(tester, scroll).position.pixels, 0);
    expect(rowTop(), restTop);

    // Collapse again and verify the moved row still receives taps at its new
    // position: tapping the "Folder 00" chip opens that folder.
    await tester.drag(scroll, const Offset(0, -100));
    await tester.pumpAndSettle();
    expect(rowTop(), closeTo(56, 0.05));
    final folderChip = find.byKey(
      const ValueKey('miuix_favorites_chip_Folder 00'),
    );
    expect(tester.getRect(folderChip).top, closeTo(61, 0.05));
    await tester.tap(folderChip);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(appdata.implicitData['favoriteFolder'], {
      'name': 'Folder 00',
      'isNetwork': false,
    });
    expect(tester.widget<AppGlassChip>(folderChip).selected, isTrue);
    await settleWrites(tester);
  });

  testWidgets('explore pill row follows the drag continuously', (tester) async {
    await _addExploreFixture('capsule_explore_drag');
    await _pumpNaviPane(
      tester,
      items: [exploreItem],
      pages: const [ExplorePage()],
      headerExtent: (_) => 52,
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);

    final comicList = find.byType(ComicList);
    final tabBar = find.descendant(
      of: find.byType(ExplorePage),
      matching: find.byType(AppTabBar),
    );
    double rowTop() => tester.getRect(tabBar).top;
    const restTop = 112.0;
    expect(rowTop(), restTop);
    expect(tester.getRect(tabBar).height, 48);

    final up = await _dragAndSample(
      tester,
      scrollableScope: comicList,
      capsuleTop: rowTop,
      restTop: restTop,
      steps: _kDragUpSteps,
    );
    expect(
      up.any((sample) => sample.$1 > 0.5 && sample.$1 < _kTitleExtent - 0.5),
      isTrue,
      reason: 'the drag must pass through a mid-collapse frame: $up',
    );
    expect(up.last.$1, greaterThan(_kTitleExtent));
    expect(rowTop(), closeTo(56, 0.05));
    expect(tester.getRect(tabBar).bottom, closeTo(104, 0.05));
    expect(
      tester.getRect(find.byType(MiuixGradientTopBar)).bottom,
      closeTo(MiuixGradientBarDefaults.barHeight, 0.05),
    );
    expect(
      _verticalScrollable(tester, comicList).position.pixels,
      greaterThan(_kTitleExtent),
    );

    final down = await _dragAndSample(
      tester,
      scrollableScope: comicList,
      capsuleTop: rowTop,
      restTop: restTop,
      steps: _kDragDownSteps,
    );
    expect(
      down.any((sample) => sample.$1 > 0.5 && sample.$1 < _kTitleExtent - 0.5),
      isTrue,
      reason: 'the reverse drag must pass through a mid-collapse frame: $down',
    );
    expect(_verticalScrollable(tester, comicList).position.pixels, 0);
    expect(rowTop(), restTop);
    expect(tester.takeException(), isNull);
  });

  testWidgets('categories pill row follows the drag continuously', (
    tester,
  ) async {
    await _addCategoryFixture('capsule_categories_drag');
    await _pumpNaviPane(
      tester,
      items: [categoriesItem],
      pages: const [CategoriesPage()],
      headerExtent: (_) => 52,
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);

    final tabBar = find.descendant(
      of: find.byType(CategoriesPage),
      matching: find.byType(AppTabBar),
    );
    final categoryScroll = find.descendant(
      of: find.byType(TabBarView),
      matching: find.byType(SingleChildScrollView),
    );
    expect(categoryScroll, findsOneWidget);
    double rowTop() => tester.getRect(tabBar).top;
    const restTop = 112.0;
    expect(rowTop(), restTop);
    expect(tester.getRect(tabBar).height, 48);

    final up = await _dragAndSample(
      tester,
      scrollableScope: categoryScroll,
      capsuleTop: rowTop,
      restTop: restTop,
      steps: _kDragUpSteps,
    );
    expect(
      up.any((sample) => sample.$1 > 0.5 && sample.$1 < _kTitleExtent - 0.5),
      isTrue,
      reason: 'the drag must pass through a mid-collapse frame: $up',
    );
    expect(up.last.$1, greaterThan(_kTitleExtent));
    expect(rowTop(), closeTo(56, 0.05));
    expect(tester.getRect(tabBar).bottom, closeTo(104, 0.05));
    expect(
      tester.getRect(find.byType(MiuixGradientTopBar)).bottom,
      closeTo(MiuixGradientBarDefaults.barHeight, 0.05),
    );
    expect(
      _verticalScrollable(tester, categoryScroll).position.pixels,
      greaterThan(_kTitleExtent),
    );

    final down = await _dragAndSample(
      tester,
      scrollableScope: categoryScroll,
      capsuleTop: rowTop,
      restTop: restTop,
      steps: _kDragDownSteps,
    );
    expect(
      down.any((sample) => sample.$1 > 0.5 && sample.$1 < _kTitleExtent - 0.5),
      isTrue,
      reason: 'the reverse drag must pass through a mid-collapse frame: $down',
    );
    expect(_verticalScrollable(tester, categoryScroll).position.pixels, 0);
    expect(rowTop(), restTop);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'switching to a collapsed tab shows its row in place first frame',
    (tester) async {
      _createFavoriteFolders();
      await _addExploreFixture('capsule_tabs_explore');
      await _addCategoryFixture('capsule_tabs_categories');
      await _pumpNaviPane(
        tester,
        items: [homeItem, favoritesItem, exploreItem, categoriesItem],
        pages: const [
          SizedBox.expand(),
          FavoritesPage(),
          ExplorePage(),
          CategoriesPage(),
        ],
        headerExtent: (page) => page == 1 ? 56 : 52,
        initialPage: 1,
      );
      expect(tester.takeException(), isNull);
      expect(appdata.settings['categories'], hasLength(1));

      // During the tab slide the incoming page is at the viewport edge (and
      // briefly offstage) on the first frame, so the finders must not skip
      // offstage layers: the position of the row is what is measured, not
      // whether the page is already painted on screen.
      double favoritesRowTop() =>
          tester
              .getRect(
                find.byKey(
                  const ValueKey('miuix_favorites_chip_all'),
                  skipOffstage: false,
                ),
              )
              .top -
          5;
      Finder exploreBar() => find.descendant(
        of: find.byType(ExplorePage, skipOffstage: false),
        matching: find.byType(AppTabBar, skipOffstage: false),
        skipOffstage: false,
      );
      Finder categoriesBar() => find.descendant(
        of: find.byType(CategoriesPage, skipOffstage: false),
        matching: find.byType(AppTabBar, skipOffstage: false),
        skipOffstage: false,
      );

      // Collapse Favorites.
      final favoritesScroll = find
          .descendant(
            of: find.byType(FavoritesPage),
            matching: find.byType(SmoothCustomScrollView),
          )
          .first;
      await tester.drag(favoritesScroll, const Offset(0, -200));
      await tester.pumpAndSettle();
      expect(favoritesRowTop(), closeTo(56, 0.05));

      // Scrolling down hides the floating bottom bar; reveal it again before
      // switching tabs through the bottom navigation.
      await _revealBottomBar(tester, favoritesScroll);
      expect(favoritesRowTop(), closeTo(56, 0.05));

      // Explore is a fresh tab, so it starts expanded and has its own collapse.
      await tester.tap(find.byIcon(Icons.explore_outlined).hitTestable());
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.getRect(exploreBar()).top, 112);
      await tester.drag(find.byType(ComicList), const Offset(0, -200));
      await tester.pumpAndSettle();
      expect(tester.getRect(exploreBar()).top, closeTo(56, 0.05));
      await _revealBottomBar(tester, find.byType(ComicList));
      expect(tester.getRect(exploreBar()).top, closeTo(56, 0.05));

      // Categories is a fresh tab too; collapse it as well.
      await tester.tap(find.byIcon(Icons.category_outlined).hitTestable());
      await tester.pumpAndSettle();
      expect(tester.getRect(categoriesBar()).top, 112);
      final categoriesScroll = find.descendant(
        of: find.byType(TabBarView),
        matching: find.byType(SingleChildScrollView),
      );
      await tester.drag(categoriesScroll, const Offset(0, -200));
      await tester.pumpAndSettle();
      expect(tester.getRect(categoriesBar()).top, closeTo(56, 0.05));
      await _revealBottomBar(tester, categoriesScroll);
      expect(tester.getRect(categoriesBar()).top, closeTo(56, 0.05));

      Future<void> expectFirstFrameCollapsed(double Function() rowTop) async {
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(rowTop(), closeTo(56, 0.05));
        await tester.pump(const Duration(milliseconds: 16));
        expect(rowTop(), closeTo(56, 0.05));
        await tester.pumpAndSettle();
        expect(rowTop(), closeTo(56, 0.05));
      }

      // Back to Favorites: the very first frame after the tap is already at the
      // retained collapsed position and never flashes back to expanded.
      await tester.tap(find.byIcon(Icons.favorite_outline).hitTestable());
      await expectFirstFrameCollapsed(favoritesRowTop);

      // Back to Explore: first frame already collapsed as well (switching to the
      // Explore tab must not reset its scroll offset; only a re-tap does).
      await tester.tap(find.byIcon(Icons.explore_outlined).hitTestable());
      await expectFirstFrameCollapsed(() => tester.getRect(exploreBar()).top);

      // Back to Categories: still collapsed on the very first frame.
      await tester.tap(find.byIcon(Icons.category_outlined).hitTestable());
      await expectFirstFrameCollapsed(
        () => tester.getRect(categoriesBar()).top,
      );
      expect(tester.takeException(), isNull);
      await settleWrites(tester);
    },
  );

  testWidgets(
    'fresh Explore source stays glued under the collapsed capsule row',
    (tester) async {
      const key = 'capsule_gap_explore';
      final source = _fixtureSource(
        key: key,
        name: 'Gap Explore Source',
        explorePages: [
          for (final label in ['A', 'B'])
            ExplorePageData(
              'Gap Explore $label',
              ExplorePageType.multiPageComicList,
              (page) async => Res([
                for (var i = 0; i < 24; i++)
                  Comic(
                    '$label Comic $page-$i',
                    '',
                    '$label-$page-$i',
                    null,
                    null,
                    '',
                    key,
                    null,
                    null,
                  ),
              ]),
              null,
              null,
              null,
            ),
        ],
      );
      ComicSourceManager().add(source);
      addTearDown(() => ComicSourceManager().remove(key));
      appdata.settings['explore_pages'] = ['Gap Explore A', 'Gap Explore B'];
      await _pumpNaviPane(
        tester,
        items: [exploreItem, homeItem],
        pages: const [ExplorePage(), SizedBox.expand()],
        headerExtent: (page) => page == 0 ? 24 : 0,
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);

      final tabBar = find.descendant(
        of: find.byType(ExplorePage),
        matching: find.byType(AppTabBar),
      );
      // With the header fully expanded a top pull-down bounces normally and
      // does not shrink the leading inset.
      final bounce = await tester.startGesture(
        tester.getCenter(find.byType(ComicList).first),
      );
      await bounce.moveBy(const Offset(0, 24));
      await tester.pump();
      expect(
        tester.getSize(find.byType(MiuixHeaderPendingInset)).height,
        closeTo(160, 0.05),
      );
      await bounce.up();
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ComicList).first, const Offset(0, -220));
      await tester.pumpAndSettle();
      expect(tester.getRect(tabBar).bottom, closeTo(104, 0.05));

      // Swipe to the second, freshly created Explore source.
      await tester.drag(find.byType(ComicList).first, const Offset(-300, 0));
      await tester.pumpAndSettle();
      expect(find.text('B Comic 1-0'), findsOneWidget);
      expect(
        find.byType(ExplorePage),
        findsOneWidget,
        reason: 'the filter swipe must not also switch the main bottom tab',
      );
      final pending = find.byType(MiuixHeaderPendingInset);
      expect(pending, findsOneWidget);
      expect(
        tester.getSize(pending).height,
        closeTo(tester.getRect(tabBar).bottom, 0.05),
        reason: 'the fresh tab content starts at the pill row bottom',
      );

      // Pulling down on the bouncing list moves pixels negative; the content
      // must stay glued to the descending capsule bottom throughout.
      final pull = await tester.startGesture(
        tester.getCenter(find.byType(ComicList).last),
      );
      await pull.moveBy(const Offset(0, 28));
      await tester.pump();
      expect(
        tester.getRect(pending).bottom,
        closeTo(tester.getRect(tabBar).bottom, 0.05),
        reason: 'overscroll must not open a gap under the pill row',
      );
      await pull.up();
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'fresh Category source stays glued under the collapsed capsule row',
    (tester) async {
      const key = 'capsule_gap_categories';
      final categoryKeys = <String>[];
      for (final label in ['A', 'B']) {
        final categoryKey = '${key}_$label';
        categoryKeys.add(categoryKey);
        ComicSourceManager().add(
          _fixtureSource(
            key: '$key$label',
            name: 'Gap Category Source $label',
            categoryData: CategoryData(
              title: 'Gap Category $label',
              categories: [
                FixedCategoryPart('$label Popular', [
                  for (var i = 0; i < 80; i++)
                    CategoryItem(
                      '$label Tag $i',
                      PageJumpTarget(key, 'category', {
                        'category': '$label $i',
                      }),
                    ),
                ]),
              ],
              enableRankingPage: false,
              key: categoryKey,
              buttons: const [],
            ),
          ),
        );
      }
      addTearDown(() {
        ComicSourceManager().remove('${key}A');
        ComicSourceManager().remove('${key}B');
      });
      appdata.settings['categories'] = categoryKeys;
      await _pumpNaviPane(
        tester,
        items: [categoriesItem, homeItem],
        pages: const [CategoriesPage(), SizedBox.expand()],
        headerExtent: (page) => page == 0 ? 24 : 0,
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);

      final tabBar = find.descendant(
        of: find.byType(CategoriesPage),
        matching: find.byType(AppTabBar),
      );
      final firstScroll = find
          .descendant(
            of: find.byType(TabBarView),
            matching: find.byType(SingleChildScrollView),
          )
          .first;
      await tester.drag(firstScroll, const Offset(0, -220));
      await tester.pumpAndSettle();
      expect(tester.getRect(tabBar).bottom, closeTo(104, 0.05));

      await tester.drag(firstScroll, const Offset(-300, 0));
      await tester.pumpAndSettle();
      expect(find.text('B Tag 0'), findsOneWidget);
      expect(
        find.byType(CategoriesPage),
        findsOneWidget,
        reason: 'the filter swipe must not also switch the main bottom tab',
      );
      final pending = find.byType(MiuixHeaderPendingInset);
      expect(pending, findsOneWidget);
      final padding = tester.widget<Padding>(
        find.descendant(of: pending, matching: find.byType(Padding)).first,
      );
      expect(
        (padding.padding as EdgeInsets).top,
        closeTo(tester.getRect(tabBar).bottom, 0.05),
        reason: 'the fresh tab content starts at the pill row bottom',
      );
    },
  );

  testWidgets(
    'MaterialDesign keeps the in-column rows static while scrolling',
    (tester) async {
      appdata.settings[kSystemStyleKey] = 'material';

      // Explore.
      await _addExploreFixture('capsule_material_explore');
      await _pumpNaviPane(
        tester,
        miuix: false,
        items: [exploreItem],
        pages: const [ExplorePage()],
        headerExtent: (_) => 52,
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
      expect(find.byType(MiuixGradientTopBar), findsNothing);
      final exploreBar = find.descendant(
        of: find.byType(ExplorePage),
        matching: find.byType(AppTabBar),
      );
      final exploreRestTop = tester.getRect(exploreBar).top;
      await tester.drag(find.byType(ComicList), const Offset(0, -120));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getRect(exploreBar).top, exploreRestTop);

      // Categories.
      await _addCategoryFixture('capsule_material_categories');
      await _pumpNaviPane(
        tester,
        miuix: false,
        items: [categoriesItem],
        pages: const [CategoriesPage()],
        headerExtent: (_) => 52,
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
      final categoriesBar = find.descendant(
        of: find.byType(CategoriesPage),
        matching: find.byType(AppTabBar),
      );
      final categoriesRestTop = tester.getRect(categoriesBar).top;
      final categoriesScroll = find.descendant(
        of: find.byType(TabBarView),
        matching: find.byType(SingleChildScrollView),
      );
      await tester.drag(categoriesScroll, const Offset(0, -120));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getRect(categoriesBar).top, categoriesRestTop);

      // Favorites keeps the legacy sliver app bar and has no glass pill row.
      await _pumpNaviPane(
        tester,
        miuix: false,
        items: [favoritesItem],
        pages: const [FavoritesPage()],
        headerExtent: (_) => 56,
      );
      expect(tester.takeException(), isNull);
      expect(
        find.byKey(const ValueKey('miuix_favorites_chip_all')),
        findsNothing,
      );
      expect(find.byType(AppGlassChip), findsNothing);
      await tester.drag(
        find.byType(SmoothCustomScrollView).first,
        const Offset(0, -100),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await settleWrites(tester);
    },
  );
}
