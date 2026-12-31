import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart' as fm;
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/components.dart';
import 'package:venera/components/liquid_glass/liquid_glass_bootstrap.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/foundation/comic_source/comic_source.dart';
import 'package:venera/foundation/comic_source/source_library.dart';
import 'package:venera/foundation/favorites.dart';
import 'package:venera/foundation/history.dart';
import 'package:venera/foundation/read_later.dart';
import 'package:venera/foundation/res.dart';
import 'package:venera/pages/comic_source_page.dart';
import 'package:venera/pages/explore_page.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/translations.dart';

const _comic = Comic(
  'Anchored comic',
  '',
  'liquid-menu-test-id',
  'Author',
  ['genre:adventure'],
  'Description',
  'liquid-menu-test-source',
  120,
  null,
);

ComicSource _fixtureSource({
  required String key,
  required String name,
  List<ExplorePageData> explorePages = const [],
}) {
  return ComicSource(
    name,
    key,
    null, // account
    null, // categoryData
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

ThemeData _theme({bool dark = false}) {
  return MiuixTheme.apply(
    ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: Colors.blue,
        brightness: dark ? Brightness.dark : Brightness.light,
      ),
    ),
  );
}

/// Asserts the open glass menu uses an opaque solid surface and readable rows.
void _expectSolidReadableMenu(
  WidgetTester tester, {
  required String firstLabel,
}) {
  final fillFinder = find.byKey(const Key('glass_modal_sheet_fill'));
  expect(fillFinder, findsOneWidget);
  final fill = tester.widget<DecoratedBox>(fillFinder);
  final decoration = fill.decoration as BoxDecoration;
  final color = decoration.color;
  expect(color, isNotNull, reason: 'the menu sheet needs an opaque fill');
  expect(color!.a, 1.0, reason: 'the menu sheet fill must not be transparent');

  final label = find.text(firstLabel);
  expect(label, findsOneWidget);
  final context = tester.element(label);
  final theme = Theme.of(context);
  expect(color.toARGB32(), theme.colorScheme.surface.toARGB32());

  final tile = tester.widget<GlassListTile>(
    find.ancestor(of: label, matching: find.byType(GlassListTile)),
  );
  expect(tile.titleStyle?.color?.a, 1.0);
  expect(
    tile.titleStyle?.color?.toARGB32(),
    theme.colorScheme.onSurface.toARGB32(),
  );
  expect(
    tile.subtitleStyle?.color?.toARGB32(),
    theme.colorScheme.onSurfaceVariant.toARGB32(),
  );
}

Future<void> _pumpComicTile(
  WidgetTester tester, {
  required VoidCallback onCustomAction,
}) async {
  tester.view.physicalSize = const Size(800, 600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: _theme(),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: 360,
            height: 180,
            child: ComicTile(
              comic: _comic,
              menuOptions: [
                MenuEntry(
                  icon: Icons.flag_outlined,
                  text: 'Custom action',
                  onClick: onCustomAction,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _tileMoreButton() => find.descendant(
  of: find.byType(ComicTile),
  matching: find.widgetWithIcon(IconButton, Icons.more_horiz),
);

Future<void> _pumpExplore(WidgetTester tester) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 844);
  addTearDown(tester.view.reset);

  final navigator = GlobalKey<NavigatorState>();
  App.mainNavigatorKey = navigator;
  await tester.pumpWidget(
    MaterialApp(
      navigatorKey: App.rootNavigatorKey,
      theme: _theme(),
      builder: (context, child) => LiquidGlassBootstrap.wrap(
        fm.MiuixTheme(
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
        miuixHeaderExtent: (page) => 52,
        pageBuilder: (_) => const ExplorePage(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late String originalDataPath;

  setUpAll(() async {
    await AppTranslation.init();
    directory = Directory.systemTemp.createTempSync('venera-liquid-menu-');
    originalDataPath = App.dataPath;
    App.dataPath = directory.path;
    await appdata.init();
    await HistoryManager().init();
    await LocalFavoritesManager().init();
    await ReadLaterManager().init();
  });

  tearDownAll(() async {
    // Do not await appdata.saveData() here: settings writes started inside
    // testWidgets run on the fake-async zone, whose timers stop once all tests
    // finish, leaving its `_isSavingData` guard spinning forever.
    ReadLaterManager().close();
    LocalFavoritesManager().close();
    HistoryManager().close();
    App.domain.close();
    App.dataPath = originalDataPath;
    if (directory.existsSync()) {
      try {
        directory.deleteSync(recursive: true);
      } on FileSystemException {
        // Temporary directory may still be held by pending test file IO.
      }
    }
  });

  setUp(() {
    appdata.settings['language'] = 'en-US';
    appdata.settings['systemStyle'] = 'liquidGlass';
    appdata.settings['blockedWords'] = <String>[];
    appdata.settings['comicDisplayMode'] = 'detailed';
    appdata.settings['comicTileScale'] = 1;
    appdata.settings['showPageCountOnTile'] = false;
    appdata.settings['showFavoriteStatusOnTile'] = false;
    appdata.settings['showReadLaterStatusOnTile'] = false;
    appdata.settings['showHistoryStatusOnTile'] = false;
    appdata.settings['comicSourceLibraries'] = [];
    appdata.settings['comicSourceListUrl'] = '';
    appdata.settings['comicSourceOrder'] = [];
    appdata.settings['explore_pages'] = <String>[];
  });

  tearDown(() {
    appdata.settings['systemStyle'] = 'material';
  });

  Future<void> onAndroid(Future<void> Function() body) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      await body();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  }

  testWidgets(
    'comic row More button opens a readable solid glass menu and runs actions',
    (tester) async {
      await onAndroid(() async {
        var taps = 0;
        await _pumpComicTile(tester, onCustomAction: () => taps++);
        final more = _tileMoreButton();
        expect(more, findsOneWidget);

        await tester.tap(more);
        await tester.pumpAndSettle();

        expect(find.text('Details'), findsOneWidget);
        expect(find.text('Custom action'), findsOneWidget);
        expect(find.text('Copy Title'), findsOneWidget);
        _expectSolidReadableMenu(tester, firstLabel: 'Custom action');

        await tester.tap(find.text('Custom action'));
        await tester.pumpAndSettle();
        expect(taps, 1);
        expect(find.text('Details'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    },
  );

  testWidgets(
    'glass menu bounds a cover-like leading widget and stays readable',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: _theme(),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showMenuX(
                  context,
                  const Offset(100, 100),
                  [
                    MenuEntry(
                      icon: Icons.menu_book_outlined,
                      text: 'Action one',
                      onClick: () {},
                    ),
                    MenuEntry(
                      icon: Icons.star_outline,
                      text: 'Action two',
                      onClick: () {},
                    ),
                  ],
                  title: 'Comic title',
                  subtitle: 'Comic source',
                  // Mimics ComicTile's leading cover, which asks for infinite
                  // width/height inside the menu header before being bounded.
                  leading: const ClipRRect(
                    child: ColoredBox(
                      color: Colors.blue,
                      child: SizedBox.expand(
                        key: ValueKey('menu-leading-cover'),
                      ),
                    ),
                  ),
                ),
                child: const Text('Open menu'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open menu'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Comic title'), findsOneWidget);
      expect(find.text('Comic source'), findsOneWidget);
      expect(find.text('Action one'), findsOneWidget);
      expect(
        tester.getSize(find.byKey(const ValueKey('menu-leading-cover'))),
        const Size(36, 48),
      );
      _expectSolidReadableMenu(tester, firstLabel: 'Action one');
    },
  );

  testWidgets('long-pressing a comic row opens the same readable glass menu', (
    tester,
  ) async {
    await onAndroid(() async {
      var taps = 0;
      await _pumpComicTile(tester, onCustomAction: () => taps++);

      await tester.longPress(find.byType(ComicTile));
      await tester.pumpAndSettle();

      expect(find.text('Details'), findsOneWidget);
      expect(find.text('Custom action'), findsOneWidget);
      _expectSolidReadableMenu(tester, firstLabel: 'Custom action');

      await tester.tap(find.text('Custom action'));
      await tester.pumpAndSettle();
      expect(taps, 1);
      expect(find.text('Details'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets(
    'source library More menu opens readable content and runs an action',
    (tester) async {
      final library = ComicSourceLibrary(
        id: 'liquid-menu-library',
        name: 'My Library',
        url: 'https://example.org/books/index.json',
      );
      appdata.settings['comicSourceLibraries'] = [library.toJson()];
      appdata.settings['comicSourceListUrl'] = library.url;

      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: App.rootNavigatorKey,
          theme: _theme(),
          home: const SourceLibrariesPage(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('My Library'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.more_horiz));
      await tester.pumpAndSettle();

      expect(find.text('Browse'), findsOneWidget);
      expect(find.text('Edit library'), findsOneWidget);
      expect(find.text('Delete library'), findsOneWidget);
      _expectSolidReadableMenu(tester, firstLabel: 'Edit library');

      await tester.tap(find.text('Delete library'));
      await tester.pumpAndSettle();
      expect(find.byType(GlassDialog), findsOneWidget);
      expect(find.textContaining('Installed sources are kept'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(GlassDialog), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'long-pressing a comic source keeps the reorder page visible and actionable',
    (tester) async {
      const keyA = 'liquid_menu_source_a';
      const keyB = 'liquid_menu_source_b';
      ComicSourceManager().add(_fixtureSource(key: keyA, name: 'Source Alpha'));
      ComicSourceManager().add(_fixtureSource(key: keyB, name: 'Source Beta'));
      addTearDown(() {
        ComicSourceManager().remove(keyA);
        ComicSourceManager().remove(keyB);
      });

      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: App.rootNavigatorKey,
          theme: _theme(),
          home: ComicSourcePage(loadSource: (_) async => ''),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Source Alpha'), findsOneWidget);

      await tester.longPress(find.text('Source Alpha'));
      await tester.pumpAndSettle();

      expect(find.text('Drag to reorder'), findsOneWidget);
      expect(find.text('Sort by name'), findsOneWidget);
      expect(find.text('Done'), findsOneWidget);
      expect(find.text('Source Alpha'), findsOneWidget);
      expect(find.text('Source Beta'), findsOneWidget);

      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('Drag to reorder'), findsNothing);
      expect(find.text('Source Alpha'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Explore comic row More and long press open readable menus', (
    tester,
  ) async {
    await onAndroid(() async {
      const key = 'liquid_menu_explore';
      final source = _fixtureSource(
        key: key,
        name: 'Explore Source',
        explorePages: [
          ExplorePageData(
            'Menu Explore',
            ExplorePageType.multiPageComicList,
            (page) async => Res([
              const Comic(
                'Explore Comic',
                '',
                'explore-comic-1',
                'Author',
                null,
                'Description',
                key,
                12,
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
      appdata.settings['explore_pages'] = ['Menu Explore'];

      await _pumpExplore(tester);
      await tester.pumpAndSettle();
      expect(find.text('Explore Comic'), findsOneWidget);

      await tester.tap(_tileMoreButton());
      await tester.pumpAndSettle();
      expect(find.text('Details'), findsOneWidget);
      expect(find.text('Copy Title'), findsOneWidget);
      _expectSolidReadableMenu(tester, firstLabel: 'Details');

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.text('Details'), findsNothing);

      await tester.longPress(find.byType(ComicTile));
      await tester.pumpAndSettle();
      expect(find.text('Details'), findsOneWidget);
      expect(find.text('Copy Title'), findsOneWidget);
      _expectSolidReadableMenu(tester, firstLabel: 'Details');

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.text('Details'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
