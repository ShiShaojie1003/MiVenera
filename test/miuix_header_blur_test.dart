import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart' as fm;
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/components.dart';
import 'package:venera/components/miuix_gradient_bar.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/foundation/comic_source/comic_source.dart';
import 'package:venera/foundation/res.dart';
import 'package:venera/pages/categories_page.dart';
import 'package:venera/pages/explore_page.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/translations.dart';

/// Regression tests for the Miuix top header treatment: the shared gradient
/// band (progressive blur + surface tint) must cover the title row *and* the
/// overlaid pill row on Explore, Categories and Favorites, while the page
/// scrolls behind it with no opaque strip or clipped hard edge under the pills.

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

ThemeData _baseTheme({bool dark = false}) {
  return ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: Colors.blue,
      brightness: dark ? Brightness.dark : Brightness.light,
    ),
  );
}

/// Pumps [page] inside the real [NaviPane] shell with a Miuix overlay header
/// reserved to [headerExtent] below the 56px title row (as MainPage does for
/// Explore/Categories: 52, Favorites: 56).
Future<void> _pumpShell(
  WidgetTester tester, {
  required Widget page,
  required double headerExtent,
  bool dark = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 844);
  addTearDown(tester.view.reset);

  final navigator = GlobalKey<NavigatorState>();
  App.mainNavigatorKey = navigator;
  final base = _baseTheme(dark: dark);

  await tester.pumpWidget(
    MaterialApp(
      navigatorKey: App.rootNavigatorKey,
      theme: MiuixTheme.apply(base),
      builder: (context, child) => fm.MiuixTheme(
        data: fm.MiuixThemeData(
          colors: hyperOsMiuixColors(
            seed: Theme.of(context).colorScheme.primary,
            dark: Theme.of(context).brightness == Brightness.dark,
          ),
          textStyles: fm.defaultTextStyles(),
          brightness: Theme.of(context).brightness,
        ),
        child: child!,
      ),
      home: NaviPane(
        navigatorKey: navigator,
        observer: NaviObserver(),
        paneItems: [
          PaneItemEntry(
            label: 'Browse',
            icon: Icons.explore_outlined,
            activeIcon: Icons.explore,
          ),
        ],
        paneActions: const [],
        miuixHeaderExtent: (page) => headerExtent,
        pageBuilder: (_) => page,
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 50));
}

/// Asserts the shared gradient band ends exactly above the pill row (so it
/// can never blur or tint the interactive capsules) while its blur/tint fades
/// smoothly to zero by that lower edge.
void _expectGradientBand(
  WidgetTester tester, {
  required double pillsTop,
  required double expectedExtent,
}) {
  final band = find.byType(MiuixGradientTopBar);
  expect(band, findsOneWidget);
  final topBar = tester.widget<MiuixGradientTopBar>(band);
  expect(topBar.extent, expectedExtent);
  expect(topBar.overhang, 0);
  expect(topBar.showBackdrop, isFalse);
  final bandRect = tester.getRect(band);
  expect(bandRect.top, 0);
  expect(bandRect.bottom, closeTo(pillsTop, 0.01));

  // The full backdrop is hosted behind the pill row by the collapsing header,
  // so it continues below the capsules while they stay sharp above it.
  final backdrop = find.byType(MiuixGradientBarBackdrop);
  expect(backdrop, findsOneWidget);
  final backdropRect = tester.getRect(backdrop);
  expect(backdropRect.top, 0);
  expect(
    backdropRect.bottom,
    closeTo(pillsTop + 48 + MiuixGradientBarDefaults.overhang, 0.01),
  );
  // The non-shader fallback uses one clipped backdrop blended through a
  // continuous vertical mask instead of the old 12-step blurred bands.
  final fallbackFilters = find.descendant(
    of: backdrop,
    matching: find.byType(BackdropFilter),
  );
  expect(fallbackFilters, findsOneWidget);
  expect(
    find.descendant(of: backdrop, matching: find.byType(ShaderMask)),
    findsOneWidget,
  );
  final gradients = find
      .descendant(of: backdrop, matching: find.byType(DecoratedBox))
      .evaluate()
      .map((e) => (e.widget as DecoratedBox).decoration)
      .whereType<BoxDecoration>()
      .map((d) => d.gradient)
      .whereType<LinearGradient>()
      .toList();
  expect(gradients, isNotEmpty);
  final tint = gradients.first;
  expect(tint.colors.last.a, 0);
  expect(tint.stops, isNotNull);
  expect(tint.stops!.last, 1);
  expect(MiuixGradientBarDefaults.blurHold, .55);

  // Tint colour follows the Miuix surface token of the active brightness.
  final surface = fm.MiuixTheme.of(tester.element(band)).colors.surface;
  expect(topBar.color, surface);
}

/// Returns the global rects of all rendered section-title texts that intersect
/// the vertical span of the pill row ([pillsTop]..[pillsBottom]).
List<Rect> _titlesBehindPills(
  WidgetTester tester, {
  required List<String> titles,
  double pillsTop = 112,
  double pillsBottom = 160,
}) {
  final result = <Rect>[];
  for (final title in titles) {
    final finder = find.text(title);
    if (finder.evaluate().isEmpty) continue;
    final rect = tester.getRect(finder);
    if (rect.top < pillsBottom && rect.bottom > pillsTop) {
      result.add(rect);
    }
  }
  return result;
}

void main() {
  late Directory dataDir;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    dataDir = Directory.systemTemp.createTempSync('venera-miuix-header-blur-');
    App.dataPath = dataDir.path;
    await AppTranslation.init();
  });

  setUp(() {
    MiuixGradientBarDefaults.debugForceFallback = true;
    appdata.settings['systemStyle'] = 'miuix';
    appdata.settings['language'] = 'en-US';
    appdata.settings['explore_pages'] = <String>[];
    appdata.settings['categories'] = <String>[];
  });

  tearDownAll(() async {
    MiuixGradientBarDefaults.debugForceFallback = false;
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

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';

    testWidgets(
      'Miuix ExplorePage scrolls sections behind the shared gradient band ($mode)',
      (tester) async {
        const key = 'header_blur_explore';
        final source = _fixtureSource(
          key: key,
          name: 'Blur Source',
          explorePages: [
            ExplorePageData(
              'Blur Explore',
              ExplorePageType.singlePageWithMultiPart,
              null,
              null,
              () async => Res(<ExplorePagePart>[
                for (var i = 0; i < 20; i++)
                  ExplorePagePart('Explore Section $i', const [], null),
              ]),
              null,
            ),
          ],
        );
        ComicSourceManager().add(source);
        addTearDown(() => ComicSourceManager().remove(key));
        appdata.settings['explore_pages'] = ['Blur Explore'];

        await _pumpShell(
          tester,
          page: const ExplorePage(),
          headerExtent: 52,
          dark: dark,
        );
        await tester.pump(const Duration(milliseconds: 50));
        expect(tester.takeException(), isNull);

        final tabBar = find.byType(AppTabBar);
        expect(tabBar, findsOneWidget);
        expect(tester.getRect(tabBar).top, 112);
        expect(tester.getSize(tabBar).height, 48);

        _expectGradientBand(
          tester,
          pillsTop: 112,
          expectedExtent:
              MiuixGradientBarDefaults.barHeight +
              MiuixRollingHeaderDefaults.titleExtent,
        );

        // The active tab's scroll view spans the whole pane: there is no
        // clipping boundary at the bottom of the title or pill row.
        final scrollView = find.byType(SmoothCustomScrollView).first;
        final scrollRect = tester.getRect(scrollView);
        expect(scrollRect.top, 0);
        expect(scrollRect.height, 844);

        final titles = [for (var i = 0; i < 20; i++) 'Explore Section $i'];
        // At rest the first section starts below the pills.
        expect(
          tester.getTopLeft(find.text('Explore Section 0')).dy,
          greaterThanOrEqualTo(160),
        );
        expect(
          _titlesBehindPills(tester, titles: titles),
          isEmpty,
          reason: 'nothing should be under the pills before scrolling',
        );

        // Scrolling moves section titles underneath the pill row and the
        // shared blur band; the capsule row rises 56dp with the collapsed
        // header, and the blur band shrinks by the same amount.
        await tester.drag(scrollView, const Offset(0, -200));
        await tester.pump();
        expect(tester.takeException(), isNull);
        final scrollable = tester.state<ScrollableState>(
          find
              .descendant(of: scrollView, matching: find.byType(Scrollable))
              .first,
        );
        expect(scrollable.position.pixels, greaterThan(100));
        final collapsedTabBar = tester.getRect(tabBar);
        expect(
          collapsedTabBar.top,
          closeTo(MiuixGradientBarDefaults.barHeight, 0.01),
        );
        expect(collapsedTabBar.bottom, closeTo(56 + 48, 0.01));
        _expectGradientBand(
          tester,
          pillsTop: collapsedTabBar.top,
          expectedExtent: MiuixGradientBarDefaults.barHeight,
        );
        expect(
          _titlesBehindPills(
            tester,
            titles: titles,
            pillsTop: collapsedTabBar.top,
            pillsBottom: collapsedTabBar.bottom,
          ),
          isNotEmpty,
          reason:
              'scrolled section titles remain visible behind the pill row '
              'without being covered by the header overlay',
        );
      },
    );

    testWidgets(
      'Miuix CategoriesPage scrolls tags behind the shared gradient band ($mode)',
      (tester) async {
        const key = 'header_blur_categories';
        const categoryKey = 'header_blur_category_page';
        final source = _fixtureSource(
          key: key,
          name: 'Blur Category Source',
          categoryData: CategoryData(
            title: 'Blur Category',
            categories: [
              for (var p = 0; p < 12; p++)
                FixedCategoryPart('Blur Section $p', [
                  CategoryItem(
                    'Tag $p A',
                    PageJumpTarget(categoryKey, 'category', {
                      'category': 'Tag $p A',
                    }),
                  ),
                  CategoryItem(
                    'Tag $p B',
                    PageJumpTarget(categoryKey, 'category', {
                      'category': 'Tag $p B',
                    }),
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

        await _pumpShell(
          tester,
          page: const CategoriesPage(),
          headerExtent: 52,
          dark: dark,
        );
        expect(tester.takeException(), isNull);

        final page = find.byType(CategoriesPage);
        final tabBar = find.descendant(
          of: page,
          matching: find.byType(AppTabBar),
        );
        expect(tabBar, findsOneWidget);
        expect(tester.getRect(tabBar).top, 112);
        expect(tester.getSize(tabBar).height, 48);

        _expectGradientBand(
          tester,
          pillsTop: 112,
          expectedExtent:
              MiuixGradientBarDefaults.barHeight +
              MiuixRollingHeaderDefaults.titleExtent,
        );

        // The tab pages fill the pane behind the overlaid pill row.
        final tabBarView = find.descendant(
          of: page,
          matching: find.byType(TabBarView),
        );
        expect(tabBarView, findsOneWidget);
        expect(tester.getRect(tabBarView).top, 0);
        expect(tester.getRect(tabBarView).height, 844);

        final verticalScroll = find.descendant(
          of: tabBarView,
          matching: find.byType(SingleChildScrollView),
        );
        expect(verticalScroll, findsOneWidget);
        expect(tester.getRect(verticalScroll).top, 0);
        expect(tester.getRect(verticalScroll).height, 844);

        final titles = [for (var p = 0; p < 12; p++) 'Blur Section $p'];
        expect(
          tester.getTopLeft(find.text('Blur Section 0')).dy,
          greaterThanOrEqualTo(160),
        );
        expect(
          _titlesBehindPills(tester, titles: titles),
          isEmpty,
          reason: 'nothing should be under the pills before scrolling',
        );

        await tester.drag(verticalScroll, const Offset(0, -200));
        await tester.pump();
        expect(tester.takeException(), isNull);
        final collapsedTabBar = tester.getRect(tabBar);
        expect(
          collapsedTabBar.top,
          closeTo(MiuixGradientBarDefaults.barHeight, 0.01),
        );
        expect(collapsedTabBar.bottom, closeTo(56 + 48, 0.01));
        _expectGradientBand(
          tester,
          pillsTop: collapsedTabBar.top,
          expectedExtent: MiuixGradientBarDefaults.barHeight,
        );
        expect(
          tester.getTopLeft(find.text('Blur Section 0')).dy,
          lessThan(160 - 80),
        );
        expect(
          _titlesBehindPills(
            tester,
            titles: titles,
            pillsTop: collapsedTabBar.top,
            pillsBottom: collapsedTabBar.bottom,
          ),
          isNotEmpty,
          reason:
              'scrolled category sections remain visible behind the pill row '
              'without being covered by the header overlay',
        );
        // Tags below the band are still reachable and unchanged.
        expect(find.text('Tag 2 A'), findsOneWidget);
      },
    );
  }
}
