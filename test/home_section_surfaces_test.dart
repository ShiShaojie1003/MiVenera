import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart' as miuix;
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/components.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/foundation/comic_collection_store.dart';
import 'package:venera/foundation/comic_source/comic_source.dart';
import 'package:venera/foundation/comic_type.dart';
import 'package:venera/foundation/history.dart';
import 'package:venera/foundation/home_layout.dart';
import 'package:venera/foundation/read_later.dart';
import 'package:venera/pages/home_page.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/translations.dart';

void main() {
  late Directory dataDir;
  late String originalDataPath;

  const allSections = ['readLater', 'comicSource', 'collections'];
  const homeSize = Size(430, 1600);

  ThemeData baseTheme() =>
      ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue));

  Widget wrapMiuix(ThemeData theme, Widget home) {
    return MaterialApp(
      navigatorKey: App.rootNavigatorKey,
      theme: MiuixTheme.apply(theme),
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

  void configureHome(Set<String> visible, {String style = 'miuix'}) {
    appdata.settings['systemStyle'] = style;
    appdata.settings['holidayEffects'] = false;
    appdata.settings['dismissedHoliday'] = '';
    appdata.settings['searchSources'] = <String>[];
    appdata.settings['initialPage'] = 0;
    appdata.settings['webdav'] = null;
    appdata.settings['batteryOptimizationPrompted'] = true;
    appdata.settings['language'] = 'en-US';
    appdata.settings['homeSections'] = [
      for (final section in kHomeSections)
        {'id': section.id, 'visible': visible.contains(section.id)},
    ];
  }

  Future<void> cacheCovers(WidgetTester tester, Iterable<Comic> comics) async {
    for (final comic in comics) {
      final provider = findImageProvider(comic);
      if (provider == null) continue;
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

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await AppTranslation.init();
    originalDataPath = App.dataPath;
    dataDir = Directory.systemTemp.createTempSync('venera-home-surfaces-');
    App.dataPath = dataDir.path;
    await HistoryManager().init();
    await ReadLaterManager().init();
  });

  tearDownAll(() {
    ReadLaterManager().close();
    HistoryManager().close();
    App.dataPath = originalDataPath;
    try {
      dataDir.deleteSync(recursive: true);
    } on FileSystemException {
      // Best effort on Windows where a singleton may still hold a handle.
    }
  });

  setUp(() async {
    configureHome(allSections.toSet());
    appdata.settings[ComicCollectionStore.settingsKey] = <Object>[];
    await ReadLaterManager().clearAll();
    HistoryManager().clearHistory();
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
  });

  ReadLaterItem laterItem(String id) => ReadLaterItem(
    id: id,
    title: 'Saved $id',
    cover: 'https://example.invalid/$id.png',
    type: const ComicType(123),
    time: DateTime(2026, 1, 1),
  );

  // Seed collections directly into settings so the test never triggers the
  // store's fire-and-forget disk writes (which would leave fake-async timers
  // behind in widget tests).
  void seedCollections(List<String> names) {
    appdata.settings[ComicCollectionStore.settingsKey] = [
      for (var i = 0; i < names.length; i++)
        {
          'id': 'collection-$i',
          'name': names[i],
          'customCover': '',
          'displayMode': 'flat',
          'members': <Object?>[],
          'createdAt': 0,
        },
    ];
  }

  /// Asserts that [sectionKey] uses the same legacy History card treatment:
  /// padded bordered Material surface, plain 20dp icon, bold title +
  /// secondaryContainer count pill, plain chevron and direct [SimpleComicTile]s
  /// (no 20dp rounded cover clipping).
  void expectLegacySection(
    WidgetTester tester, {
    required String sectionKey,
    required String headerKey,
    required IconData icon,
    required String title,
    required int count,
    required int tileCount,
  }) {
    final section = find.byKey(Key(sectionKey));
    expect(section, findsOneWidget, reason: '$sectionKey should be visible');
    final header = find.byKey(Key(headerKey));
    expect(header, findsOneWidget, reason: '$headerKey should exist');

    // --- Surface: Material card with 8dp radius, 0.6 outline, 8/6 padding ---
    final materialFinder = find.descendant(
      of: section,
      matching: find.byType(Material),
    );
    expect(materialFinder, findsWidgets);
    final material = tester.widget<Material>(materialFinder.first);
    final sectionScheme = Theme.of(
      tester.element(materialFinder.first),
    ).colorScheme;
    expect(material.color, sectionScheme.surfaceContainerLow);
    expect(material.clipBehavior, Clip.antiAlias);
    final shape = material.shape;
    expect(shape, isA<RoundedRectangleBorder>());
    final rounded = shape! as RoundedRectangleBorder;
    expect(rounded.borderRadius, BorderRadius.circular(8));
    expect(rounded.side.width, moreOrLessEquals(0.6));
    expect(rounded.side.color, isNot(equals(Colors.transparent)));
    // The surface is inset by 8dp horizontally / 6dp vertically.
    final sectionOrigin = tester.getTopLeft(section);
    expect(tester.getTopLeft(header).dx - sectionOrigin.dx, 8);
    expect(tester.getTopLeft(header).dy - sectionOrigin.dy, 6);
    expect(
      tester.getSize(materialFinder.first).width,
      tester.getSize(section).width - 16,
    );
    // Header keeps the History height of 56dp.
    expect(tester.getSize(header).height, 56);

    // --- Header: plain icon, bold title, count pill, plain chevron ----------
    final iconFinder = find.descendant(of: header, matching: find.byIcon(icon));
    expect(iconFinder, findsOneWidget);
    final iconWidget = tester.widget<Icon>(iconFinder);
    expect(iconWidget.size, 20, reason: 'legacy History icon is 20dp');
    expect(iconWidget.color, sectionScheme.onSurfaceVariant);

    final titleFinder = find.descendant(of: header, matching: find.text(title));
    expect(titleFinder, findsOneWidget);
    final titleText = tester.widget<Text>(titleFinder);
    final titleTheme = Theme.of(tester.element(titleFinder));
    expect(titleText.style?.fontWeight, FontWeight.w600);
    expect(
      titleText.style?.fontSize,
      titleTheme.textTheme.titleMedium?.fontSize,
      reason: 'legacy title uses the base titleMedium size, not a larger one',
    );

    final countFinder = find.descendant(
      of: header,
      matching: find.text('$count'),
    );
    expect(countFinder, findsOneWidget);
    final badge = tester.widget<Container>(
      find.ancestor(of: countFinder, matching: find.byType(Container)).first,
    );
    final badgeDecoration = badge.decoration! as BoxDecoration;
    expect(badgeDecoration.color, sectionScheme.secondaryContainer);
    expect(badgeDecoration.borderRadius, BorderRadius.circular(11));

    final chevronFinder = find.descendant(
      of: section,
      matching: find.byIcon(Icons.chevron_right_rounded),
    );
    expect(chevronFinder, findsOneWidget);
    final chevron = tester.widget<Icon>(chevronFinder);
    expect(chevron.size, isNull, reason: 'legacy chevron has no circle badge');
    expect(chevron.color, sectionScheme.onSurfaceVariant);

    // Legacy header has exactly one Container (the count pill): no circular
    // icon chip and no circular chevron chip.
    expect(
      find.descendant(of: header, matching: find.byType(Container)),
      findsOneWidget,
      reason: 'no Miuix circular icon/chevron badges in the legacy header',
    );

    // --- Tiles: direct SimpleComicTile without the 20dp _HomeComicCard -----
    final tiles = find.descendant(
      of: section,
      matching: find.byType(SimpleComicTile),
    );
    expect(tiles, findsNWidgets(tileCount));
    final clips = tester.widgetList<ClipRRect>(
      find.descendant(of: section, matching: find.byType(ClipRRect)),
    );
    for (final clip in clips) {
      expect(
        clip.borderRadius,
        isNot(BorderRadius.circular(20)),
        reason: 'tiles must not use the Miuix rounded _HomeComicCard frame',
      );
    }
  }

  testWidgets(
    'Miuix home renders Read Later, Comic Source and Collections as History cards',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = homeSize;
      addTearDown(tester.view.reset);

      final later = [laterItem('later-1'), laterItem('later-2')];
      await ReadLaterManager().addMultiple(later);
      seedCollections(['Favorites', 'To Read']);

      await cacheCovers(tester, later);
      await tester.pumpWidget(
        wrapMiuix(baseTheme(), const Scaffold(body: HomePage())),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);

      expectLegacySection(
        tester,
        sectionKey: 'home-read-later-section',
        headerKey: 'home-read-later-header',
        icon: Icons.bookmark_added_outlined,
        title: 'Read Later',
        count: 2,
        tileCount: 2,
      );
      expectLegacySection(
        tester,
        sectionKey: 'home-comic-source-section',
        headerKey: 'home-comic-source-header',
        icon: Icons.extension_outlined,
        title: 'Comic Source',
        count: 0,
        tileCount: 0,
      );
      expectLegacySection(
        tester,
        sectionKey: 'home-collections-section',
        headerKey: 'home-collections-header',
        icon: Icons.collections_bookmark_outlined,
        title: 'Collections',
        count: 2,
        tileCount: 2,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Miuix home keeps Read Later and Collections hidden when empty', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = homeSize;
    addTearDown(tester.view.reset);
    configureHome({'history', 'readLater', 'comicSource', 'collections'});

    await tester.pumpWidget(
      wrapMiuix(baseTheme(), const Scaffold(body: HomePage())),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byKey(const Key('home-read-later-section')), findsNothing);
    expect(find.byKey(const Key('home-collections-section')), findsNothing);
    // History is not one of the hidden-when-empty sections.
    expect(find.byKey(const Key('home-history-section')), findsOneWidget);
    // Comic Source is always shown, with a zero count and no tiles.
    expectLegacySection(
      tester,
      sectionKey: 'home-comic-source-section',
      headerKey: 'home-comic-source-header',
      icon: Icons.extension_outlined,
      title: 'Comic Source',
      count: 0,
      tileCount: 0,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Material design home keeps the same card surfaces for the three sections',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = homeSize;
      addTearDown(tester.view.reset);
      configureHome(allSections.toSet(), style: 'material');

      final later = [laterItem('later-material')];
      await ReadLaterManager().addMultiple(later);
      seedCollections(['Material collection']);

      await cacheCovers(tester, later);
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: App.rootNavigatorKey,
          theme: baseTheme(),
          home: const Scaffold(body: HomePage()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);

      expectLegacySection(
        tester,
        sectionKey: 'home-read-later-section',
        headerKey: 'home-read-later-header',
        icon: Icons.bookmark_added_outlined,
        title: 'Read Later',
        count: 1,
        tileCount: 1,
      );
      expectLegacySection(
        tester,
        sectionKey: 'home-comic-source-section',
        headerKey: 'home-comic-source-header',
        icon: Icons.extension_outlined,
        title: 'Comic Source',
        count: 0,
        tileCount: 0,
      );
      expectLegacySection(
        tester,
        sectionKey: 'home-collections-section',
        headerKey: 'home-collections-header',
        icon: Icons.collections_bookmark_outlined,
        title: 'Collections',
        count: 1,
        tileCount: 1,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
