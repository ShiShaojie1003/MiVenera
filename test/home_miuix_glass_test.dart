import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart' as miuix;
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/components.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/foundation/comic_source/comic_source.dart';
import 'package:venera/foundation/comic_type.dart';
import 'package:venera/foundation/history.dart';
import 'package:venera/foundation/home_layout.dart';
import 'package:venera/pages/home_page.dart';
import 'package:venera/pages/main_page.dart';
import 'package:venera/pages/reading_statistics_page.dart';
import 'package:venera/pages/search_page.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/data_sync.dart';
import 'package:venera/utils/translations.dart';

const _visibleInTests = {'history', 'comicSource', 'webdavLibrary'};

History _history(String id, String title, int time) => History.fromMap({
  'type': ComicType.local.value,
  'time': time,
  'title': title,
  'subtitle': '',
  'cover': 'https://example.invalid/$id.png',
  'ep': 1,
  'page': 3,
  'id': id,
  'readEpisode': const <String>[],
  'max_page': null,
});

void main() {
  late Directory dataDir;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await AppTranslation.init();
    dataDir = Directory.systemTemp.createTempSync('venera-home-miuix-glass-');
    App.dataPath = dataDir.path;
    await HistoryManager().init();
    // ImageFavoriteManager kicks off an unawaited implicit-data write during
    // init. Drain it here so the debounced settings save later in a test does
    // not wait on a real file write while the test binding is using fake time.
    await appdata.writeImplicitData();
  });

  setUp(() {
    appdata.settings['systemStyle'] = 'miuix';
    appdata.settings['holidayEffects'] = false;
    appdata.settings['dismissedHoliday'] = '';
    appdata.settings['searchSources'] = <String>[];
    appdata.settings['initialPage'] = 0;
    // Never touch a real WebDAV server from these widget tests.
    appdata.settings['webdav'] = null;
    appdata.settings['batteryOptimizationPrompted'] = true;
    appdata.settings['homeSections'] = [
      for (final section in kHomeSections)
        {'id': section.id, 'visible': _visibleInTests.contains(section.id)},
    ];
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    HistoryManager().clearHistory();
  });

  tearDown(() {
    appdata.settings['systemStyle'] = 'miuix';
    appdata.settings['webdav'] = null;
  });

  tearDownAll(() async {
    HistoryManager().close();
    for (var attempt = 0; attempt < 20; attempt++) {
      try {
        dataDir.deleteSync(recursive: true);
        return;
      } on FileSystemException {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }
    // Best effort: on Windows a singleton store may still hold a handle in
    // this process, and a leftover OS temp folder must not fail the suite.
    try {
      dataDir.deleteSync(recursive: true);
    } on FileSystemException {
      // Ignored.
    }
  });

  ThemeData testTheme({bool dark = false}) => ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: Colors.blue,
      brightness: dark ? Brightness.dark : Brightness.light,
    ),
  );

  Widget wrapMiuix(ThemeData baseTheme, Widget home) {
    return MaterialApp(
      navigatorKey: App.rootNavigatorKey,
      theme: MiuixTheme.apply(baseTheme),
      builder: (context, child) => miuix.MiuixTheme(
        data: miuix.MiuixThemeData(
          colors: hyperOsMiuixColors(
            seed: Theme.of(context).colorScheme.primary,
            dark: Theme.of(context).brightness == Brightness.dark,
          ),
          textStyles: miuix.defaultTextStyles(),
          brightness: Theme.of(context).brightness,
        ),
        child: child!,
      ),
      home: home,
    );
  }

  Future<void> pumpMainPage(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    bool dark = false,
    Widget page = const MainPage(),
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(wrapMiuix(testTheme(dark: dark), page));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> pumpMaterialHome(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final navigator = GlobalKey<NavigatorState>();
    App.mainNavigatorKey = navigator;
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: App.rootNavigatorKey,
        theme: testTheme(),
        home: NaviPane(
          navigatorKey: navigator,
          observer: NaviObserver(),
          paneItems: [
            PaneItemEntry(
              label: 'Home',
              icon: Icons.home_outlined,
              activeIcon: Icons.home,
            ),
          ],
          paneActions: const [],
          pageBuilder: (_) => const HomePage(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> settleTap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    // Glass circle buttons play their press shrink before invoking onPressed.
    await tester.pump();
  }

  Future<void> openMoreMenu(WidgetTester tester) async {
    await tester.tap(find.byTooltip('More'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    // The menu route is pushed once the press shrink has completed.
    await tester.pump();
  }

  /// Picks an entry from an open glass menu and waits for both the closing
  /// transition and the awaited menu callback to finish.
  Future<void> pickMenuItem(WidgetTester tester, Finder item) async {
    await tester.tap(item);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  // Exercise cover rendering without making HTTP requests.
  Future<void> cacheCovers(WidgetTester tester, Iterable<Comic> comics) async {
    for (final comic in comics) {
      final provider = findImageProvider(comic)!;
      final pixels = await tester.runAsync(
        () => createTestImage(width: 20, height: 30),
      );
      PaintingBinding.instance.imageCache.putIfAbsent(
        provider,
        () => OneFrameImageStreamCompleter(
          SynchronousFuture(ImageInfo(image: pixels!)),
        ),
      );
    }
  }

  Finder menuRowFor(String label) => find
      .ancestor(
        of: find.text(label).hitTestable(),
        matching: find.byType(InkWell),
      )
      .first;

  testWidgets(
    'Miuix home keeps the left-aligned rolling title and glass buttons without search bar or filter chips',
    (tester) async {
      await pumpMainPage(tester);

      expect(tester.takeException(), isNull);
      // The old glass search field and capsule filter row are gone.
      expect(find.byType(AppSearchField), findsNothing);
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(AppGlassChip), findsNothing);
      expect(find.byKey(const ValueKey('home-section-filters')), findsNothing);
      expect(find.byKey(const ValueKey('home-filter-all')), findsNothing);

      // The shared title bar supplies one circular search action and "More".
      final search = find.byTooltip('Search');
      final more = find.byTooltip('More');
      expect(search, findsOneWidget);
      expect(more, findsOneWidget);
      // The search action uses the shared search hero surface so the circle,
      // the pull preview, the flight shuttle and the search field stay one
      // visual object; the remaining action keeps the shared glass circle.
      expect(
        find.ancestor(
          of: search,
          matching: find.byType(MiuixSearchHeroSurface),
        ),
        findsOneWidget,
      );
      expect(
        find.ancestor(of: more, matching: find.byType(AppGlassCircleButton)),
        findsOneWidget,
      );
      expect(find.byType(AppGlassCircleButton), findsNWidgets(1));

      final title = find.descendant(
        of: find.byType(miuix.MiuixText),
        matching: find.text('Home'),
      );
      expect(title, findsWidgets);
      final titleRect = tester.getRect(title.first);
      expect(titleRect.left, closeTo(24, 1.5));
      expect(titleRect.top, greaterThanOrEqualTo(56));
      expect(titleRect.bottom, lessThanOrEqualTo(112));

      // The action row sits above the title band; content starts below both.
      expect(tester.getRect(search).top, lessThan(56));
      expect(
        tester.getRect(more).top,
        closeTo(tester.getRect(search).top, 0.01),
      );
      final historySection = find.byKey(const Key('home-history-section'));
      expect(historySection, findsOneWidget);
      expect(tester.getRect(historySection).top, closeTo(112, 0.01));

      // All visible sections render by default.
      expect(find.byKey(const ValueKey('history')), findsOneWidget);
      expect(find.byKey(const ValueKey('comicSource')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('webdavLibrary'), skipOffstage: false),
        findsOneWidget,
      );

      // Search remains the primary glass action and still opens SearchPage.
      await settleTap(tester, search);
      expect(find.byType(SearchPage), findsOneWidget);
      App.mainNavigatorKey!.currentState!.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(HomePage), findsOneWidget);

      // The filter row never mutated the persisted layout.
      final stored = appdata.settings['homeSections'] as List;
      expect(
        stored
            .where((item) => item['visible'] == true)
            .map((item) => item['id']),
        unorderedEquals(_visibleInTests),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'More menu owns Edit Home and shows the existing overflow actions once',
    (tester) async {
      await pumpMainPage(tester);

      // Edit and sync are no longer standalone controls on the home header.
      expect(find.byTooltip('Edit Home'), findsNothing);
      expect(find.byTooltip('Done'), findsNothing);

      await openMoreMenu(tester);
      expect(find.text('Edit Home'), findsOneWidget);
      expect(
        find.descendant(
          of: menuRowFor('Edit Home'),
          matching: find.byIcon(Icons.tune_rounded),
        ),
        findsOneWidget,
      );
      // Existing overflow entries stay available, each exactly once.
      expect(find.text('Draw a comic'), findsOneWidget);
      expect(find.text('Tasks'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);
      expect(
        find.descendant(
          of: menuRowFor('Draw a comic'),
          matching: find.byIcon(Icons.style_outlined),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: menuRowFor('Tasks'),
          matching: find.byIcon(Icons.assignment_outlined),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: menuRowFor('Settings'),
          matching: find.byIcon(Icons.settings),
        ),
        findsOneWidget,
      );
      // The primary search action is not duplicated in the overflow menu.
      expect(find.text('Search'), findsNothing);
      expect(find.text('Sync Data'), findsNothing);

      await pickMenuItem(tester, find.text('Edit Home'));
      expect(find.text('Done'), findsOneWidget);
      expect(find.byKey(const ValueKey('edit-history')), findsOneWidget);
      expect(find.byKey(const ValueKey('edit-comicSource')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('edit-webdavLibrary'), skipOffstage: false),
        findsOneWidget,
      );
      // Editing swaps the feed for the editable list of every section.
      expect(find.byKey(const ValueKey('history')), findsNothing);
      expect(find.byKey(const ValueKey('comicSource')), findsNothing);
      expect(
        find.byKey(const ValueKey('webdavLibrary'), skipOffstage: false),
        findsNothing,
      );

      // Leaving edit mode from the same menu restores the feed.
      await openMoreMenu(tester);
      expect(
        find.descendant(
          of: menuRowFor('Done'),
          matching: find.byIcon(Icons.check_rounded),
        ),
        findsOneWidget,
      );
      await pickMenuItem(tester, find.text('Done').hitTestable());
      expect(find.text('Done'), findsNothing);
      expect(
        find.byKey(const ValueKey('home-history-section')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('history')), findsOneWidget);
      expect(find.byKey(const ValueKey('comicSource')), findsOneWidget);
      expect(find.byKey(const ValueKey('edit-history')), findsNothing);
      // Flush Appdata's debounced settings save timer before the test ends.
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('History keeps the v3.1.3 card presentation in Miuix home', (
    tester,
  ) async {
    final now = DateTime(2026, 12, 28).millisecondsSinceEpoch;
    final entries = [
      _history('history-1', 'First', now - 2000),
      _history('history-2', 'Second', now - 1000),
    ];
    for (final entry in entries) {
      HistoryManager().addHistory(entry);
    }
    await cacheCovers(tester, entries);
    await pumpMainPage(tester);

    final section = find.byKey(const Key('home-history-section'));
    expect(section, findsOneWidget);
    final context = tester.element(section);
    final colors = Theme.of(context).colorScheme;

    // v3.1.3 grouped surface: bordered rounded card with the low container fill.
    final surfaceMaterial = tester.widget<Material>(
      find.descendant(of: section, matching: find.byType(Material)).first,
    );
    expect(surfaceMaterial.color, colors.surfaceContainerLow);
    expect(surfaceMaterial.clipBehavior, Clip.antiAlias);
    final shape = surfaceMaterial.shape! as RoundedRectangleBorder;
    expect(shape.borderRadius, BorderRadius.circular(8));
    expect(shape.side.width, closeTo(0.6, 0.01));

    // Legacy title and plain icon/chevron styling (no Miuix circular badges).
    final title = find.descendant(of: section, matching: find.text('History'));
    expect(title, findsOneWidget);
    final titleStyle = tester.widget<Text>(title).style;
    expect(titleStyle?.fontWeight, FontWeight.w600);
    expect(
      titleStyle?.fontSize,
      Theme.of(context).textTheme.titleMedium?.fontSize,
    );

    final historyIcon = tester.widget<Icon>(
      find.descendant(
        of: section,
        matching: find.byIcon(Icons.history_rounded),
      ),
    );
    expect(historyIcon.size, 20);
    expect(historyIcon.color, colors.onSurfaceVariant);

    final chevrons = find.descendant(
      of: section,
      matching: find.byIcon(Icons.chevron_right_rounded),
    );
    expect(chevrons, findsNWidgets(2));
    for (final element in chevrons.evaluate()) {
      final icon = element.widget as Icon;
      expect(icon.size, isNull);
      expect(icon.color, colors.onSurfaceVariant);
    }

    // The count and the "Reading Statistics" entry row are still present.
    final header = find.byKey(const Key('home-history-header'));
    expect(header, findsOneWidget);
    final count = find.descendant(of: header, matching: find.text('2'));
    expect(count, findsOneWidget);
    final badge = tester.widget<Container>(
      find.ancestor(of: count, matching: find.byType(Container)).first,
    );
    final badgeDecoration = badge.decoration! as BoxDecoration;
    expect(badgeDecoration.color, colors.secondaryContainer);
    expect(badgeDecoration.borderRadius, BorderRadius.circular(11));

    final statsEntry = find.byKey(const Key('home-reading-statistics-entry'));
    expect(statsEntry, findsOneWidget);
    expect(
      find.descendant(
        of: statsEntry,
        matching: find.text('Reading Statistics'),
      ),
      findsOneWidget,
    );

    // History thumbnails use the plain legacy tiles, not the 20dp Miuix card
    // silhouette used by the other home sections.
    final tiles = find.descendant(
      of: section,
      matching: find.byType(SimpleComicTile),
    );
    expect(tiles, findsNWidgets(2));
    final clips = find.descendant(
      of: section,
      matching: find.byType(ClipRRect),
    );
    for (final element in clips.evaluate()) {
      final clip = element.widget as ClipRRect;
      expect(clip.borderRadius, isNot(BorderRadius.circular(20)));
    }

    // The row still navigates to reading statistics.
    await settleTap(tester, statsEntry);
    expect(find.byType(ReadingStatisticsPage), findsOneWidget);
    App.mainNavigatorKey!.currentState!.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(HomePage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'More menu exposes a WebDAV sync action that triggers a sync attempt',
    (tester) async {
      // Create the singleton while no server is configured, so its constructor
      // does not queue a real startup download.
      DataSync();
      appdata.settings['webdav'] = ['http://[invalid', 'reader', 'secret'];
      await pumpMainPage(tester);

      await openMoreMenu(tester);
      expect(find.text('Sync Data'), findsOneWidget);
      final syncRow = menuRowFor('Sync Data');
      expect(
        find.descendant(of: syncRow, matching: find.byIcon(Icons.sync)),
        findsOneWidget,
      );

      // The malformed URL fails inside Uri.parse before any network IO; the
      // resulting error state proves the menu item invoked the shared sync.
      await pickMenuItem(tester, find.text('Sync Data'));
      await tester.pump(const Duration(milliseconds: 50));
      expect(DataSync().lastError, isNotNull);

      await openMoreMenu(tester);
      expect(find.text('Sync failed'), findsOneWidget);
      final failedRow = menuRowFor('Sync failed');
      expect(
        find.descendant(
          of: failedRow,
          matching: find.byIcon(Icons.sync_problem),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: failedRow, matching: find.byIcon(Icons.sync)),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Miuix home with no visible sections still opens the editor from More',
    (tester) async {
      appdata.settings['homeSections'] = [
        for (final section in kHomeSections)
          {'id': section.id, 'visible': false},
      ];
      await pumpMainPage(tester);
      expect(tester.takeException(), isNull);
      expect(find.byType(AppSearchField), findsNothing);
      expect(find.byType(AppGlassChip), findsNothing);
      expect(find.byKey(const Key('home-history-section')), findsNothing);
      expect(find.text('All sections hidden'), findsOneWidget);

      await openMoreMenu(tester);
      await pickMenuItem(tester, find.text('Edit Home'));
      expect(find.byKey(const ValueKey('edit-history')), findsOneWidget);
      expect(find.byKey(const ValueKey('edit-comicSource')), findsOneWidget);
      expect(find.text('Done'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Miuix home keeps compact actions on dark canvas and narrow screens',
    (tester) async {
      await pumpMainPage(tester, dark: true, size: const Size(320, 844));
      expect(tester.takeException(), isNull);
      expect(find.byType(AppSearchField), findsNothing);
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(AppGlassChip), findsNothing);
      expect(find.byTooltip('Search'), findsOneWidget);
      expect(find.byTooltip('More'), findsOneWidget);
      expect(find.byKey(const Key('home-history-section')), findsOneWidget);

      await openMoreMenu(tester);
      expect(find.text('Edit Home'), findsOneWidget);
      expect(find.text('Draw a comic'), findsOneWidget);
      expect(find.text('Tasks'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Home swipes left to Favorites from its history row', (
    tester,
  ) async {
    final now = DateTime(2026, 12, 28).millisecondsSinceEpoch;
    final entries = [
      _history('history-swipe-0', 'Swipe 0', now),
      _history('history-swipe-1', 'Swipe 1', now - 1000),
    ];
    for (final entry in entries) {
      HistoryManager().addHistory(entry);
    }
    await cacheCovers(tester, entries);
    await pumpMainPage(
      tester,
      page: const Material(type: MaterialType.transparency, child: MainPage()),
    );
    expect(find.byType(HomePage), findsOneWidget);
    final row = find.descendant(
      of: find.byKey(const Key('home-history-section')),
      matching: find.byType(ListView),
    );
    final gesture = await tester.startGesture(tester.getCenter(row));
    for (var i = 0; i < 8; i++) {
      await gesture.moveBy(const Offset(-30, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.byType(HomePage), findsNothing);
    expect(find.text('Favorites'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Home horizontal history row continues into Favorites after its last thumbnail',
    (tester) async {
      final now = DateTime(2026, 12, 28).millisecondsSinceEpoch;
      final entries = [
        for (var i = 0; i < 8; i++)
          _history('history-edge-$i', 'Edge $i', now - i * 1000),
      ];
      for (final entry in entries) {
        HistoryManager().addHistory(entry);
      }
      await cacheCovers(tester, entries);
      await pumpMainPage(
        tester,
        page: const Material(
          type: MaterialType.transparency,
          child: MainPage(),
        ),
      );
      final row = find.descendant(
        of: find.byKey(const Key('home-history-section')),
        matching: find.byType(ListView),
      );
      final scrollable = tester.state<ScrollableState>(
        find.descendant(of: row, matching: find.byType(Scrollable)),
      );
      scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
      await tester.pump();

      final gesture = await tester.startGesture(tester.getCenter(row));
      for (var i = 0; i < 8; i++) {
        await gesture.moveBy(const Offset(-30, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.byType(HomePage), findsNothing);
      expect(find.text('Favorites'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'MaterialDesign home keeps the legacy search bar and no glass chips',
    (tester) async {
      appdata.settings['systemStyle'] = 'material';
      await pumpMaterialHome(tester);
      expect(tester.takeException(), isNull);
      expect(find.byType(AppSearchField), findsOneWidget);
      expect(find.byType(AppGlassSurface), findsNothing);
      expect(find.byType(AppGlassChip), findsNothing);
      expect(find.byType(AppGlassCircleButton), findsNothing);
      expect(find.byKey(const ValueKey('home-filter-all')), findsNothing);
      expect(
        find.byKey(const ValueKey('home-filter-comicSource')),
        findsNothing,
      );

      expect(find.byTooltip('Edit Home'), findsOneWidget);
      expect(find.byKey(const ValueKey('comicSource')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('webdavLibrary'), skipOffstage: false),
        findsOneWidget,
      );

      await settleTap(tester, find.byTooltip('Edit Home'));
      expect(find.text('Done'), findsOneWidget);
      expect(find.byKey(const ValueKey('edit-history')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
