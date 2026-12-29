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

/// Builds a minimal [ComicSource] fixture: only the details these pages read
/// (category pages and explore pages) are populated.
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

/// Pumps a bare [AppTabBar] (optionally with its selector trailing action) to
/// exercise the shared widget without the surrounding pages.
Future<TabController> _pumpTabBar(
  WidgetTester tester, {
  required List<String> labels,
  Size size = const Size(390, 844),
  bool dark = false,
  bool miuix = true,
  bool withSelector = false,
  List<TabPageSelectorItem>? selectorItems,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);

  final controller = TabController(
    length: labels.length,
    vsync: const TestVSync(),
  );
  addTearDown(controller.dispose);
  final items =
      selectorItems ??
      [for (final label in labels) TabPageSelectorItem(label: label)];
  final base = _baseTheme(dark: dark);

  await tester.pumpWidget(
    MaterialApp(
      theme: miuix ? MiuixTheme.apply(base) : base,
      home: Scaffold(
        body: AppTabBar(
          controller: controller,
          tabs: [for (final label in labels) Tab(text: label)],
          trailing: withSelector
              ? TabPageSelectorButton(controller: controller, items: items)
              : null,
        ),
      ),
    ),
  );
  await tester.pump();
  return controller;
}

/// Pumps [page] inside the real [NaviPane] shell (mirroring MainPage) so the
/// shared Miuix overlay header behaviour is exercised.
Future<void> _pumpNaviPane(
  WidgetTester tester, {
  required Widget page,
  Size size = const Size(390, 844),
  bool dark = false,
  bool miuix = true,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);

  final navigator = GlobalKey<NavigatorState>();
  App.mainNavigatorKey = navigator;
  final base = _baseTheme(dark: dark);

  await tester.pumpWidget(
    MaterialApp(
      navigatorKey: App.rootNavigatorKey,
      theme: miuix ? MiuixTheme.apply(base) : base,
      builder: miuix
          ? (context, child) => fm.MiuixTheme(
              data: fm.MiuixThemeData(
                colors: hyperOsMiuixColors(
                  seed: Theme.of(context).colorScheme.primary,
                  dark: Theme.of(context).brightness == Brightness.dark,
                ),
                textStyles: fm.defaultTextStyles(),
                brightness: Theme.of(context).brightness,
              ),
              child: child!,
            )
          : null,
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
        miuixHeaderExtent: (page) => 52,
        pageBuilder: (_) => page,
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

/// Lets appdata file writes started by the page management pop-up finish,
/// since their file IO is real and fake time alone never completes it.
Future<void> _settleWrites(WidgetTester tester) async {
  for (var i = 0; i < 30; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 25));
  }
}

void main() {
  late Directory dataDir;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    dataDir = Directory.systemTemp.createTempSync('venera-browse-miuix-glass-');
    App.dataPath = dataDir.path;
    await AppTranslation.init();
  });

  setUp(() {
    appdata.settings['systemStyle'] = 'miuix';
    appdata.settings['language'] = 'en-US';
    appdata.settings['explore_pages'] = <String>[];
    appdata.settings['categories'] = <String>[];
  });

  tearDownAll(() async {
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

  group('Miuix AppTabBar', () {
    testWidgets('renders every tab as a glass chip and switches on tap', (
      tester,
    ) async {
      const labels = ['All', 'Novel', 'Manga'];
      final controller = await _pumpTabBar(tester, labels: labels);
      expect(tester.takeException(), isNull);

      final bar = find.byType(AppTabBar);
      expect(bar, findsOneWidget);
      for (final label in labels) {
        expect(
          find.descendant(of: bar, matching: find.text(label)),
          findsOneWidget,
        );
      }

      final chips = find.descendant(
        of: bar,
        matching: find.byType(AppGlassSurface),
      );
      expect(chips, findsNWidgets(labels.length));
      // Pills use their translucent fill and rim without one live
      // BackdropFilter per source; that keeps source switching smooth.
      expect(
        find.descendant(of: bar, matching: find.byType(BackdropFilter)),
        findsNothing,
      );
      expect(tester.getSize(bar).height, 48);

      final scrollable = find.descendant(
        of: bar,
        matching: find.byType(SingleChildScrollView),
      );
      expect(scrollable, findsOneWidget);
      expect(
        tester.widget<SingleChildScrollView>(scrollable).scrollDirection,
        Axis.horizontal,
      );

      AppGlassSurface chipOf(String label) {
        return tester.widget<AppGlassSurface>(
          find.ancestor(
            of: find.descendant(of: bar, matching: find.text(label)),
            matching: find.byType(AppGlassSurface),
          ),
        );
      }

      expect(
        tester
            .getSize(
              find.ancestor(
                of: find.text('All'),
                matching: find.byType(AppGlassSurface),
              ),
            )
            .height,
        greaterThanOrEqualTo(36),
      );

      expect(chipOf('All').selected, isTrue);
      expect(chipOf('Novel').selected, isFalse);
      expect(chipOf('Manga').selected, isFalse);
      expect(chipOf('All').tint, isNotNull);
      expect(chipOf('All').borderColor, isNotNull);
      expect(chipOf('All').tint, isNot(chipOf('Novel').tint));

      await tester.tap(find.descendant(of: bar, matching: find.text('Manga')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(controller.index, 2);
      expect(chipOf('All').selected, isFalse);
      expect(chipOf('Manga').selected, isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'keeps the glass selector fixed, visible and usable on a 320px screen',
      (tester) async {
        final labels = [for (var i = 0; i < 10; i++) 'Category $i'];
        final items = [
          for (var i = 0; i < labels.length; i++)
            TabPageSelectorItem(label: 'Source $i', subtitle: labels[i]),
        ];
        final controller = await _pumpTabBar(
          tester,
          labels: labels,
          size: const Size(320, 640),
          withSelector: true,
          selectorItems: items,
        );
        expect(tester.takeException(), isNull);

        final selector = find.byType(TabPageSelectorButton);
        expect(selector, findsOneWidget);
        expect(find.byTooltip('Select Source'), findsOneWidget);
        expect(
          find.descendant(
            of: selector,
            matching: find.byType(AppGlassCircleButton),
          ),
          findsOneWidget,
        );

        final rect = tester.getRect(selector);
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(320));
        expect(rect.width, greaterThan(0));
        expect(rect.height, greaterThan(0));

        final before = tester.getTopLeft(selector);
        await tester.drag(
          find.descendant(
            of: find.byType(AppTabBar),
            matching: find.byType(SingleChildScrollView),
          ),
          const Offset(-600, 0),
        );
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(selector), before);
        expect(tester.takeException(), isNull);

        await tester.tap(selector);
        await tester.pumpAndSettle();
        expect(find.text('Select Source'), findsOneWidget);

        await tester.enterText(find.byType(TextField), 'Source 2');
        await tester.pump();
        final target = find.descendant(
          of: find.byType(ListTile),
          matching: find.text('Source 2'),
        );
        expect(target, findsOneWidget);
        await tester.tap(target);
        await tester.pumpAndSettle();

        expect(controller.index, 2);
        expect(find.text('Select Source'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('keeps selected/unselected chips distinct in dark mode', (
      tester,
    ) async {
      const labels = ['All', 'Novel'];
      await _pumpTabBar(tester, labels: labels, dark: true, withSelector: true);
      expect(tester.takeException(), isNull);

      final bar = find.byType(AppTabBar);
      AppGlassSurface chipOf(String label) {
        return tester.widget<AppGlassSurface>(
          find.ancestor(
            of: find.descendant(of: bar, matching: find.text(label)),
            matching: find.byType(AppGlassSurface),
          ),
        );
      }

      final selected = chipOf('All');
      final unselected = chipOf('Novel');
      expect(selected.selected, isTrue);
      expect(unselected.selected, isFalse);
      expect(selected.tint, isNotNull);
      expect(selected.tint, isNot(unselected.tint));
      expect(selected.borderColor, isNotNull);
      expect(
        find.descendant(
          of: find.byType(TabPageSelectorButton),
          matching: find.byType(AppGlassCircleButton),
        ),
        findsOneWidget,
      );
    });
  });

  testWidgets('MaterialDesign keeps the original tab bar and selector', (
    tester,
  ) async {
    appdata.settings['systemStyle'] = 'material';
    await _pumpTabBar(
      tester,
      labels: const ['All', 'Novel'],
      miuix: false,
      withSelector: true,
    );
    expect(tester.takeException(), isNull);

    final bar = find.byType(AppTabBar);
    expect(bar, findsOneWidget);
    expect(
      find.descendant(of: bar, matching: find.byType(AppGlassSurface)),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byType(TabPageSelectorButton),
        matching: find.byType(AppGlassCircleButton),
      ),
      findsNothing,
    );
    expect(find.byTooltip('Select Source'), findsOneWidget);
  });

  group('Miuix ExplorePage', () {
    testWidgets(
      'places glass tabs under the shared header and keeps the glass FAB working',
      (tester) async {
        const key = 'browse_miuix_explore';
        var loads = 0;
        final source = _fixtureSource(
          key: key,
          name: 'Glass Source',
          explorePages: [
            ExplorePageData(
              'Glass Explore A',
              ExplorePageType.singlePageWithMultiPart,
              null,
              null,
              () async {
                loads++;
                return Res(<ExplorePagePart>[]);
              },
              null,
            ),
            ExplorePageData(
              'Glass Explore B',
              ExplorePageType.singlePageWithMultiPart,
              null,
              null,
              () async {
                loads++;
                return Res(<ExplorePagePart>[]);
              },
              null,
            ),
          ],
        );
        ComicSourceManager().add(source);
        addTearDown(() => ComicSourceManager().remove(key));
        appdata.settings['explore_pages'] = [
          'Glass Explore A',
          'Glass Explore B',
        ];

        await _pumpNaviPane(tester, page: const ExplorePage());
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.takeException(), isNull);

        final tabBar = find.byType(AppTabBar);
        expect(tabBar, findsOneWidget);
        expect(
          find.descendant(of: tabBar, matching: find.text('Glass Explore A')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: tabBar, matching: find.text('Glass Explore B')),
          findsOneWidget,
        );
        // No second title bar: the page starts with its tab chips below the
        // shared blurred header's action row and rolling-title band.
        expect(
          find.descendant(
            of: find.byType(ExplorePage),
            matching: find.byType(AppBar),
          ),
          findsNothing,
        );
        expect(tester.getTopLeft(tabBar).dy, 112);
        expect(tester.getSize(tabBar).height, 48);

        // The source selector moved from the tab bar into the shared top More
        // menu, so no selector button remains beside the caps.
        expect(
          find.descendant(
            of: tabBar,
            matching: find.byType(TabPageSelectorButton),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: tabBar,
            matching: find.byType(AppGlassCircleButton),
          ),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('miuix_top_more_button')),
          findsOneWidget,
        );

        final fab = find.byKey(const Key('FAB'));
        expect(fab, findsOneWidget);
        expect(fab, findsOneWidget);
        final fabButton = tester.widget<AppGlassCircleButton>(fab);
        expect(fabButton.icon, Icons.refresh);
        expect(fabButton.tooltip, 'Refresh');
        expect(fabButton.onPressed, isNotNull);
        expect(find.byTooltip('Refresh'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(ExplorePage),
            matching: find.byType(FloatingActionButton),
          ),
          findsNothing,
        );

        final before = loads;
        await tester.tap(fab);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(loads, before + 1);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'More menu opens the shared source selector and applies the chosen page',
      (tester) async {
        const keyA = 'browse_miuix_explore_more_a';
        const keyB = 'browse_miuix_explore_more_b';
        ComicSourceManager().add(
          _fixtureSource(
            key: keyA,
            name: 'Glass Source A',
            explorePages: [
              ExplorePageData(
                'Explore A',
                ExplorePageType.singlePageWithMultiPart,
                null,
                null,
                () async => Res(<ExplorePagePart>[]),
                null,
              ),
            ],
          ),
        );
        ComicSourceManager().add(
          _fixtureSource(
            key: keyB,
            name: 'Glass Source B',
            explorePages: [
              ExplorePageData(
                'Explore B',
                ExplorePageType.singlePageWithMultiPart,
                null,
                null,
                () async => Res(<ExplorePagePart>[]),
                null,
              ),
            ],
          ),
        );
        addTearDown(() {
          ComicSourceManager().remove(keyA);
          ComicSourceManager().remove(keyB);
        });
        appdata.settings['explore_pages'] = ['Explore A', 'Explore B'];

        await _pumpNaviPane(tester, page: const ExplorePage());
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.takeException(), isNull);

        final controller = tester
            .widget<TabBarView>(find.byType(TabBarView))
            .controller!;
        final more = find.byKey(const ValueKey('miuix_top_more_button'));
        expect(more, findsOneWidget);
        await tester.tap(more);
        await tester.pumpAndSettle();
        expect(find.text('Select Source'), findsOneWidget);
        await tester.tap(find.text('Select Source'));
        await tester.pumpAndSettle();

        // The panel keeps the shared search, current selection and manage
        // affordances of the removed trailing selector button.
        expect(find.text('Search Sources'), findsOneWidget);
        expect(find.text('Enabled 2'), findsOneWidget);
        final itemA = find.descendant(
          of: find.byType(ListTile),
          matching: find.text('Glass Source A'),
        );
        final itemB = find.descendant(
          of: find.byType(ListTile),
          matching: find.text('Glass Source B'),
        );
        expect(itemA, findsOneWidget);
        expect(itemB, findsOneWidget);
        expect(
          tester
              .widget<ListTile>(
                find.ancestor(of: itemA, matching: find.byType(ListTile)),
              )
              .selected,
          isTrue,
        );

        expect(controller.index, 0);
        await tester.tap(itemB);
        await tester.pumpAndSettle();
        expect(controller.index, 1);
        expect(find.text('Select Source'), findsNothing);

        // Reopening marks the newly selected page.
        await tester.tap(more);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Select Source'));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<ListTile>(
                find.ancestor(of: itemB, matching: find.byType(ListTile)),
              )
              .selected,
          isTrue,
        );

        // Manage still reaches the page management UI.
        await tester.tap(find.text('Manage'));
        await tester.pumpAndSettle();
        expect(find.text('Explore Pages'), findsOneWidget);
        expect(find.text('Select Source'), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.tap(find.byIcon(Icons.arrow_back_sharp));
        await tester.pumpAndSettle();
        expect(find.text('Explore Pages'), findsNothing);
        await _settleWrites(tester);
      },
    );

    testWidgets('renders a frosted glass card when no explore page is set', (
      tester,
    ) async {
      await _pumpNaviPane(tester, page: const ExplorePage());
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);

      final empty = find.byType(NetworkError);
      expect(empty, findsOneWidget);
      final surface = find.ancestor(
        of: empty,
        matching: find.byType(AppGlassSurface),
      );
      expect(surface, findsOneWidget);
      // The empty state sits below the shared header + 52px tab band.
      expect(tester.getTopLeft(surface).dy, greaterThan(112 + 52));
    });

    testWidgets('loadPage comics collapse the rolling title while scrolling', (
      tester,
    ) async {
      const key = 'browse_miuix_explore_load_page';
      final source = _fixtureSource(
        key: key,
        name: 'Paged Glass Source',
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

      await _pumpNaviPane(tester, page: const ExplorePage());
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
      expect(
        find.ancestor(
          of: find.byType(ComicList),
          matching: find.byType(MiuixRollingHeaderScrollListener),
        ),
        findsOneWidget,
      );

      Rect titleRect() => tester.getRect(
        find.descendant(
          of: find.byType(MiuixGradientTopBar),
          matching: find.text('Browse'),
        ),
      );

      final expanded = titleRect();
      expect(expanded.center.dx, lessThan(195));
      expect(expanded.center.dy, closeTo(84, 2));

      await tester.drag(find.byType(ComicList), const Offset(0, -220));
      await tester.pumpAndSettle();
      final collapsed = titleRect();
      expect(collapsed.center.dx, closeTo(195, 2));
      expect(collapsed.center.dy, closeTo(28, 2));
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'Explore scroll hides the floating capsule together with the refresh FAB',
      (tester) async {
        const key = 'browse_miuix_explore_bottom_capsule';
        final source = _fixtureSource(
          key: key,
          name: 'Capsule Source',
          explorePages: [
            ExplorePageData(
              'Capsule Explore',
              ExplorePageType.multiPageComicList,
              (page) async => Res([
                for (var i = 0; i < 40; i++)
                  Comic(
                    'Capsule Comic $page-$i',
                    '',
                    'capsule-$page-$i',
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
        appdata.settings['explore_pages'] = ['Capsule Explore'];

        await _pumpNaviPane(tester, page: const ExplorePage());
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('FAB')), findsOneWidget);

        double capsuleDy() => tester
            .widget<Transform>(
              find.byKey(const ValueKey('miuix-nav-capsule-motion')),
            )
            .transform
            .getTranslation()
            .y;
        expect(capsuleDy(), closeTo(0, 0.01));

        await tester.drag(find.byType(ComicList), const Offset(0, -160));
        await tester.pump();
        await tester.pumpAndSettle();
        expect(capsuleDy(), greaterThan(5));
        expect(find.byKey(const Key('FAB')), findsNothing);

        await tester.drag(find.byType(ComicList), const Offset(0, 90));
        await tester.pump();
        await tester.pumpAndSettle();
        expect(capsuleDy(), closeTo(0, 0.01));
        expect(find.byKey(const Key('FAB')), findsOneWidget);
      },
    );

    testWidgets('MaterialDesign keeps the FloatingActionButton', (
      tester,
    ) async {
      appdata.settings['systemStyle'] = 'material';
      const key = 'browse_material_explore';
      var loads = 0;
      ComicSourceManager().add(
        _fixtureSource(
          key: key,
          name: 'Plain Source',
          explorePages: [
            ExplorePageData(
              'Plain Explore',
              ExplorePageType.singlePageWithMultiPart,
              null,
              null,
              () async {
                loads++;
                return Res(<ExplorePagePart>[]);
              },
              null,
            ),
          ],
        ),
      );
      addTearDown(() => ComicSourceManager().remove(key));
      appdata.settings['explore_pages'] = ['Plain Explore'];

      await _pumpNaviPane(tester, page: const ExplorePage(), miuix: false);
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);

      final fab = find.byKey(const Key('FAB'));
      expect(fab, findsOneWidget);
      expect(tester.widget(fab), isA<FloatingActionButton>());
      final before = loads;
      await tester.tap(fab);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(loads, before + 1);
      final tabBar = find.byType(AppTabBar);
      expect(
        find.descendant(
          of: tabBar,
          matching: find.byType(TabPageSelectorButton),
        ),
        findsOneWidget,
      );
      expect(find.byTooltip('Select Source'), findsOneWidget);
      expect(find.byKey(const ValueKey('miuix_top_more_button')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('Miuix CategoriesPage', () {
    testWidgets(
      'keeps glass top tabs while category tags use the plain Material style',
      (tester) async {
        const key = 'browse_miuix_category';
        const categoryKey = 'browse_miuix_category_page';
        var buttonTaps = 0;
        final source = _fixtureSource(
          key: key,
          name: 'Glass Source',
          categoryData: CategoryData(
            title: 'Glass Category',
            categories: const [
              FixedCategoryPart('Popular', [
                CategoryItem(
                  'Action',
                  PageJumpTarget('browse_miuix_category', 'category', {
                    'category': 'Action',
                  }),
                ),
                CategoryItem(
                  'Romance',
                  PageJumpTarget('browse_miuix_category', 'category', {
                    'category': 'Romance',
                  }),
                ),
              ]),
              RandomCategoryPart('Shuffle', [
                CategoryItem(
                  'Sci-Fi',
                  PageJumpTarget('browse_miuix_category', 'category', {
                    'category': 'Sci-Fi',
                  }),
                ),
              ], 1),
            ],
            enableRankingPage: false,
            key: categoryKey,
            buttons: [
              CategoryButtonData(
                label: 'Custom Action',
                onTap: () {
                  buttonTaps++;
                },
              ),
            ],
          ),
        );
        ComicSourceManager().add(source);
        addTearDown(() => ComicSourceManager().remove(key));
        appdata.settings['categories'] = [categoryKey];

        await _pumpNaviPane(tester, page: const CategoriesPage());
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.takeException(), isNull);

        final page = find.byType(CategoriesPage);
        expect(page, findsOneWidget);
        expect(
          find.descendant(of: page, matching: find.byType(AppBar)),
          findsNothing,
        );

        final tabBar = find.descendant(
          of: page,
          matching: find.byType(AppTabBar),
        );
        expect(tabBar, findsOneWidget);
        expect(tester.getTopLeft(tabBar).dy, 112);
        expect(tester.getSize(tabBar).height, 48);
        expect(
          find.descendant(of: tabBar, matching: find.text('Glass Category')),
          findsOneWidget,
        );
        // The selector lives in the shared top More menu, leaving no extra
        // glass button beside the category caps.
        expect(
          find.descendant(
            of: tabBar,
            matching: find.byType(TabPageSelectorButton),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: tabBar,
            matching: find.byType(AppGlassCircleButton),
          ),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('miuix_top_more_button')),
          findsOneWidget,
        );

        // Section titles keep the legacy 600 weight and default size.
        final popularTitle = tester.widget<Text>(
          find.descendant(of: page, matching: find.text('Popular')),
        );
        expect(popularTitle.style?.fontWeight, FontWeight.w600);
        expect(popularTitle.style?.fontSize, isNot(18));

        // Sub-tags fall back to plain Material/InkWell tags: no glass surface,
        // chip or glass circle button anywhere in the category content area.
        expect(
          find.descendant(of: page, matching: find.byType(AppGlassChip)),
          findsNothing,
        );
        final tabBarView = find.descendant(
          of: page,
          matching: find.byType(TabBarView),
        );
        expect(
          find.descendant(
            of: tabBarView,
            matching: find.byType(AppGlassSurface),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: tabBarView,
            matching: find.byType(AppGlassCircleButton),
          ),
          findsNothing,
        );

        final actionTag = find.ancestor(
          of: find.text('Action'),
          matching: find.byType(InkWell),
        );
        expect(actionTag, findsOneWidget);
        final actionMaterial = find
            .ancestor(of: find.text('Action'), matching: find.byType(Material))
            .first;
        final romanceMaterial = find
            .ancestor(of: find.text('Romance'), matching: find.byType(Material))
            .first;
        final material = tester.widget<Material>(actionMaterial);
        expect(
          material.color,
          Theme.of(
            tester.element(actionMaterial),
          ).colorScheme.surfaceContainerHigh,
        );
        expect(material.borderRadius, BorderRadius.circular(8));
        expect(tester.getSize(actionMaterial).height, greaterThanOrEqualTo(44));
        expect(
          tester.getTopLeft(romanceMaterial).dx -
              tester.getTopRight(actionMaterial).dx,
          8,
        );

        // The random category section refresh stays a plain IconButton.
        final refreshButton = find.descendant(
          of: tabBarView,
          matching: find.byType(IconButton),
        );
        expect(refreshButton, findsOneWidget);
        await tester.tap(refreshButton);
        await tester.pump();
        expect(tester.takeException(), isNull);

        // Buttons still fire through the plain InkWell.
        await tester.tap(find.text('Custom Action'));
        await tester.pump();
        expect(buttonTaps, 1);
        expect(tester.takeException(), isNull);
        expect(find.text('Sci-Fi'), findsOneWidget);
      },
    );

    testWidgets(
      'More menu opens the shared source selector and applies the chosen category',
      (tester) async {
        const keyA = 'browse_miuix_category_more_a';
        const keyB = 'browse_miuix_category_more_b';
        const categoryA = 'browse_miuix_category_more_page_a';
        const categoryB = 'browse_miuix_category_more_page_b';
        ComicSourceManager().add(
          _fixtureSource(
            key: keyA,
            name: 'Category Source A',
            categoryData: const CategoryData(
              title: 'Cat A',
              categories: [],
              enableRankingPage: false,
              key: categoryA,
            ),
          ),
        );
        ComicSourceManager().add(
          _fixtureSource(
            key: keyB,
            name: 'Category Source B',
            categoryData: const CategoryData(
              title: 'Cat B',
              categories: [],
              enableRankingPage: false,
              key: categoryB,
            ),
          ),
        );
        addTearDown(() {
          ComicSourceManager().remove(keyA);
          ComicSourceManager().remove(keyB);
        });
        appdata.settings['categories'] = [categoryA, categoryB];

        await _pumpNaviPane(tester, page: const CategoriesPage());
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.takeException(), isNull);

        final controller = tester
            .widget<TabBarView>(find.byType(TabBarView))
            .controller!;
        final more = find.byKey(const ValueKey('miuix_top_more_button'));
        expect(more, findsOneWidget);
        await tester.tap(more);
        await tester.pumpAndSettle();
        expect(find.text('Select Source'), findsOneWidget);
        await tester.tap(find.text('Select Source'));
        await tester.pumpAndSettle();

        expect(find.text('Search Sources'), findsOneWidget);
        expect(find.text('Enabled 2'), findsOneWidget);
        final itemA = find.descendant(
          of: find.byType(ListTile),
          matching: find.text('Category Source A'),
        );
        final itemB = find.descendant(
          of: find.byType(ListTile),
          matching: find.text('Category Source B'),
        );
        expect(itemA, findsOneWidget);
        expect(itemB, findsOneWidget);
        expect(
          tester
              .widget<ListTile>(
                find.ancestor(of: itemA, matching: find.byType(ListTile)),
              )
              .selected,
          isTrue,
        );

        expect(controller.index, 0);
        await tester.tap(itemB);
        await tester.pumpAndSettle();
        expect(controller.index, 1);
        expect(find.text('Select Source'), findsNothing);

        await tester.tap(more);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Select Source'));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<ListTile>(
                find.ancestor(of: itemB, matching: find.byType(ListTile)),
              )
              .selected,
          isTrue,
        );

        await tester.tap(find.text('Manage'));
        await tester.pumpAndSettle();
        expect(find.text('Category Pages'), findsOneWidget);
        expect(find.text('Select Source'), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.tap(find.byIcon(Icons.arrow_back_sharp));
        await tester.pumpAndSettle();
        expect(find.text('Category Pages'), findsNothing);
        await _settleWrites(tester);
      },
    );

    testWidgets(
      'renders the plain empty state below the Miuix overlay header',
      (tester) async {
        await _pumpNaviPane(tester, page: const CategoriesPage());
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.takeException(), isNull);

        final empty = find.byType(NetworkError);
        expect(empty, findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(CategoriesPage),
            matching: find.byType(AppGlassSurface),
          ),
          findsNothing,
        );
        expect(
          find.ancestor(of: empty, matching: find.byType(AppGlassSurface)),
          findsNothing,
        );
        // The empty state starts below the shared title row + 52px tab band.
        expect(tester.getTopLeft(empty).dy, greaterThanOrEqualTo(112 + 52 + 8));
      },
    );
  });

  group('MaterialDesign CategoriesPage', () {
    testWidgets('renders legacy tags without any glass widgets', (
      tester,
    ) async {
      appdata.settings['systemStyle'] = 'material';
      const key = 'browse_material_category';
      const categoryKey = 'browse_material_category_page';
      var buttonTaps = 0;
      final source = _fixtureSource(
        key: key,
        name: 'Plain Source',
        categoryData: CategoryData(
          title: 'Plain Category',
          categories: const [
            FixedCategoryPart('Popular', [
              CategoryItem(
                'Action',
                PageJumpTarget('browse_material_category', 'category', {
                  'category': 'Action',
                }),
              ),
            ]),
          ],
          enableRankingPage: false,
          key: categoryKey,
          buttons: [
            CategoryButtonData(
              label: 'Custom Action',
              onTap: () {
                buttonTaps++;
              },
            ),
          ],
        ),
      );
      ComicSourceManager().add(source);
      addTearDown(() => ComicSourceManager().remove(key));
      appdata.settings['categories'] = [categoryKey];

      await _pumpNaviPane(tester, page: const CategoriesPage(), miuix: false);
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);

      final page = find.byType(CategoriesPage);
      expect(page, findsOneWidget);
      expect(
        find.descendant(of: page, matching: find.byType(AppTabBar)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: page, matching: find.byType(AppGlassSurface)),
        findsNothing,
      );
      expect(
        find.descendant(of: page, matching: find.byType(AppGlassChip)),
        findsNothing,
      );
      expect(
        find.descendant(of: page, matching: find.byType(AppGlassCircleButton)),
        findsNothing,
      );
      final tabBar = find.byType(AppTabBar);
      expect(
        find.descendant(
          of: tabBar,
          matching: find.byType(TabPageSelectorButton),
        ),
        findsOneWidget,
      );
      expect(find.byTooltip('Select Source'), findsOneWidget);
      expect(find.byKey(const ValueKey('miuix_top_more_button')), findsNothing);
      expect(
        find.ancestor(of: find.text('Action'), matching: find.byType(InkWell)),
        findsOneWidget,
      );

      await tester.tap(find.text('Custom Action'));
      await tester.pump();
      expect(buttonTaps, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders the empty state without glass', (tester) async {
      appdata.settings['systemStyle'] = 'material';
      await _pumpNaviPane(tester, page: const CategoriesPage(), miuix: false);
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);

      expect(find.byType(NetworkError), findsOneWidget);
      expect(find.byType(AppGlassSurface), findsNothing);
    });
  });
}
