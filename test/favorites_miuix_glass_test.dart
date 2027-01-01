import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart' as miuix;
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/components.dart'
    show
        AppGlassChip,
        AppLiquidSegmentedTabs,
        AppSearchField,
        MiuixRollingHeaderDefaults,
        NaviObserver,
        NaviPane,
        PaneItemEntry,
        SliverAppbar,
        SmoothCustomScrollView;
import 'package:venera/components/miuix_gradient_bar.dart'
    show
        MiuixGradientBarBackdrop,
        MiuixGradientBarDefaults,
        MiuixGradientTopBar;
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/foundation/comic_type.dart';
import 'package:venera/foundation/favorites.dart';
import 'package:venera/foundation/history.dart';
import 'package:venera/pages/favorites/favorites_page.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/translations.dart';

/// Widget tests for the Miuix (HyperOS) layout of the favorites page: the
/// glass filter bar shared by the overview and the local/network folders.
void main() {
  late Directory directory;
  late String originalDataPath;
  final manager = LocalFavoritesManager();
  const layoutKeys = [
    'favoriteFolder',
    'favoriteExpandedFolders',
    'favoriteSidebarHidden',
  ];
  final allChip = find.byKey(const ValueKey('miuix_favorites_chip_all'));
  final foldersButton = find.byKey(
    const ValueKey('miuix_favorites_folders_button'),
  );
  // The single overflow button of the page now lives in the shared top bar.
  final sharedMoreButton = find.byKey(const ValueKey('miuix_top_more_button'));

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await AppTranslation.init();
    directory = Directory.systemTemp.createTempSync('venera-favorites-miuix-');
    originalDataPath = App.dataPath;
    App.dataPath = directory.path;
    await appdata.init();
    await HistoryManager().init();
    await manager.init();
  });

  tearDownAll(() async {
    manager.close();
    HistoryManager().close();
    App.dataPath = originalDataPath;
    App.mainNavigatorKey = null;
    directory.deleteSync(recursive: true);
  });

  setUp(() {
    MiuixGradientBarDefaults.debugForceFallback = true;
    appdata.settings['language'] = 'en-US';
    appdata.settings[kSystemStyleKey] = 'miuix';
    for (final key in layoutKeys) {
      appdata.implicitData.remove(key);
    }
    for (final folder in manager.folderNames) {
      if (manager.existsFolder(folder)) manager.deleteFolder(folder);
    }
  });

  tearDown(() {
    MiuixGradientBarDefaults.debugForceFallback = false;
    appdata.settings[kSystemStyleKey] = 'material';
  });

  Future<void> openPage(WidgetTester tester, {required bool dark}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    App.mainNavigatorKey = App.rootNavigatorKey;
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: App.rootNavigatorKey,
        theme: MiuixTheme.apply(
          ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: Colors.blue,
              brightness: dark ? Brightness.dark : Brightness.light,
            ),
          ),
        ),
        builder: (context, child) => miuix.MiuixTheme(
          data: miuix.MiuixThemeData(
            colors: hyperOsMiuixColors(
              seed: Theme.of(context).colorScheme.primary,
              dark: dark,
            ),
            textStyles: miuix.defaultTextStyles(),
            brightness: dark ? Brightness.dark : Brightness.light,
          ),
          child: child!,
        ),
        home: const Scaffold(body: FavoritesPage()),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Pumps [FavoritesPage] inside the real [NaviPane] shell with the Miuix
  /// overlay header, whose band reserves an extra 56px for the filter pills
  /// (as MainPage does for the favorites pane).
  Future<void> openOverlayPage(
    WidgetTester tester, {
    required bool dark,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final navigator = GlobalKey<NavigatorState>();
    App.mainNavigatorKey = navigator;
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: App.rootNavigatorKey,
        theme: MiuixTheme.apply(
          ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: Colors.blue,
              brightness: dark ? Brightness.dark : Brightness.light,
            ),
          ),
        ),
        builder: (context, child) => miuix.MiuixTheme(
          data: miuix.MiuixThemeData(
            colors: hyperOsMiuixColors(
              seed: Theme.of(context).colorScheme.primary,
              dark: dark,
            ),
            textStyles: miuix.defaultTextStyles(),
            brightness: dark ? Brightness.dark : Brightness.light,
          ),
          child: child!,
        ),
        home: Material(
          type: MaterialType.transparency,
          child: NaviPane(
            navigatorKey: navigator,
            observer: NaviObserver(),
            paneItems: [
              PaneItemEntry(
                label: 'Favorites',
                icon: Icons.favorite_outline,
                activeIcon: Icons.favorite,
              ),
            ],
            paneActions: const [],
            miuixHeaderExtent: (page) => 56,
            pageBuilder: (_) => const FavoritesPage(),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// Lets the implicit-data writes the page started finish, since their file
  /// IO is real and fake time alone never completes it.
  Future<void> settleWrites(WidgetTester tester) async {
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 25));
    }
  }

  AppGlassChip chip(WidgetTester tester, String key) {
    return tester.widget<AppGlassChip>(find.byKey(ValueKey(key)));
  }

  Map<String, Object?> selected(String? name) => {
    'name': name,
    'isNetwork': false,
  };

  testWidgets('overview shows the glass filter bar without overflow (dark)', (
    tester,
  ) async {
    manager.createFolder('Reading');
    manager.createFolder('Art');
    await openOverlayPage(tester, dark: true);
    expect(isMiuixStyle, isTrue);
    expect(tester.takeException(), isNull);

    expect(allChip, findsOneWidget);
    expect(
      find.byKey(const ValueKey('miuix_favorites_chip_Reading')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('miuix_favorites_chip_Art')),
      findsOneWidget,
    );
    // Secondary actions (search, multi-select, folder list) live in the
    // single shared "More" menu of the top bar instead of round buttons.
    expect(foldersButton, findsNothing);
    expect(sharedMoreButton, findsOneWidget);
    // No duplicated legacy app bar title on top of the shared header.
    expect(find.byType(SliverAppbar), findsNothing);

    expect(chip(tester, 'miuix_favorites_chip_all').selected, isTrue);
    expect(chip(tester, 'miuix_favorites_chip_Reading').selected, isFalse);

    // Tapping a folder chip opens that local folder.
    await tester.tap(
      find.byKey(const ValueKey('miuix_favorites_chip_Reading')),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(appdata.implicitData['favoriteFolder'], selected('Reading'));
    expect(
      find.byKey(const ValueKey('miuix_favorites_chip_Reading')),
      findsOneWidget,
    );
    expect(chip(tester, 'miuix_favorites_chip_Reading').selected, isTrue);
    expect(chip(tester, 'miuix_favorites_chip_all').selected, isFalse);
    // The local folder page exposes a single "More" entry; search and folder
    // switching are no longer separate round buttons.
    expect(
      find.byKey(const ValueKey('miuix_favorites_search_button')),
      findsNothing,
    );
    expect(foldersButton, findsNothing);
    expect(sharedMoreButton, findsOneWidget);

    // Tapping All returns to the overview, not to the local "All" content.
    await tester.tap(find.byKey(const ValueKey('miuix_favorites_chip_all')));
    await tester.pumpAndSettle();
    expect(appdata.implicitData['favoriteFolder'], selected(null));
    expect(chip(tester, 'miuix_favorites_chip_all').selected, isTrue);
    expect(sharedMoreButton, findsOneWidget);
    await settleWrites(tester);
  });

  testWidgets('folder content page shows selected chip (light)', (
    tester,
  ) async {
    manager.createFolder('Reading');
    appdata.implicitData['favoriteFolder'] = selected('Reading');
    await openOverlayPage(tester, dark: false);
    expect(tester.takeException(), isNull);

    expect(allChip, findsOneWidget);
    expect(
      find.byKey(const ValueKey('miuix_favorites_chip_Reading')),
      findsOneWidget,
    );
    expect(chip(tester, 'miuix_favorites_chip_Reading').selected, isTrue);
    expect(chip(tester, 'miuix_favorites_chip_all').selected, isFalse);
    expect(foldersButton, findsNothing);
    expect(
      find.byKey(const ValueKey('miuix_favorites_search_button')),
      findsNothing,
    );
    expect(sharedMoreButton, findsOneWidget);
    expect(find.byType(SliverAppbar), findsNothing);

    // Switching back to the overview works from a folder page too.
    await tester.tap(allChip);
    await tester.pumpAndSettle();
    expect(appdata.implicitData['favoriteFolder'], selected(null));
    expect(sharedMoreButton, findsOneWidget);
    expect(chip(tester, 'miuix_favorites_chip_all').selected, isTrue);
    await settleWrites(tester);
  });

  testWidgets('More menu opens the folder selector (dark)', (tester) async {
    manager.createFolder('Reading');
    await openOverlayPage(tester, dark: true);

    await tester.tap(sharedMoreButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Folders'));
    await tester.pumpAndSettle();
    expect(find.byType(CloseButton), findsOneWidget);
    expect(find.byKey(const ValueKey('favorite_folder_list')), findsWidgets);

    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(find.byType(CloseButton), findsNothing);
    expect(appdata.implicitData['favoriteFolder'], isNull);
    await settleWrites(tester);
  });

  testWidgets('overview folder tiles keep the compact legacy look', (
    tester,
  ) async {
    manager.createFolder('Reading');
    await openPage(tester, dark: false);
    expect(tester.takeException(), isNull);
    // The folder card returns to the previous flat 12dp radius Material
    // instead of the v3.2 HyperOS 22dp shadowed card.
    final legacyTiles = tester
        .widgetList<Material>(find.byType(Material))
        .where(
          (material) => material.borderRadius == BorderRadius.circular(12),
        );
    expect(legacyTiles, isNotEmpty);
    await settleWrites(tester);
  });

  testWidgets(
    'local folder More menu gathers search, selection, folders and sort',
    (tester) async {
      manager.createFolder('Reading');
      manager.addComic(
        'Reading',
        FavoriteItem(
          id: 'c1',
          name: 'Comic One',
          coverPath: '',
          author: '',
          type: const ComicType(123),
          tags: const [],
        ),
      );
      appdata.implicitData['favoriteFolder'] = selected('Reading');
      appdata.implicitData[FavoriteFolderSort.folderKey] = {'Reading': 'name'};
      addTearDown(
        () => appdata.implicitData.remove(FavoriteFolderSort.folderKey),
      );
      await openOverlayPage(tester, dark: false);
      expect(tester.takeException(), isNull);

      final more = sharedMoreButton;
      expect(more, findsOneWidget);
      expect(
        find.byKey(const ValueKey('miuix_favorites_search_button')),
        findsNothing,
      );
      expect(foldersButton, findsNothing);

      // A single menu exposes all secondary actions.
      await tester.tap(more);
      await tester.pumpAndSettle();
      for (final label in ['Sort', 'Filter', 'Search', 'Folders']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.text('Multi-Select'), findsOneWidget);
      // The active sort marks its row through the shared More menu.
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);

      // Search from the menu still filters the folder.
      await tester.tap(find.text('Search'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('Multi-Select'), findsNothing);
      await tester.tap(find.byTooltip('Cancel'));
      await tester.pumpAndSettle();

      // Multi-select from the menu still enters selection mode.
      await tester.tap(more);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Multi-Select'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Selected'), findsOneWidget);
      await tester.tap(find.byTooltip('Cancel'));
      await tester.pumpAndSettle();

      // Folder switching from the menu opens the folder selector.
      await tester.tap(more);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Folders'));
      await tester.pumpAndSettle();
      expect(find.byType(CloseButton), findsOneWidget);
      expect(find.byKey(const ValueKey('favorite_folder_list')), findsWidgets);
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      expect(appdata.implicitData['favoriteFolder'], selected('Reading'));
      expect(tester.takeException(), isNull);
      // Drain the cover image loader's retry backoff (2s + 4s + 8s) before the
      // tree is disposed.
      await tester.pump(const Duration(seconds: 20));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await settleWrites(tester);
    },
  );

  testWidgets('overview more button opens the glass menu with real actions', (
    tester,
  ) async {
    manager.createFolder('Reading');
    await openOverlayPage(tester, dark: true);

    await tester.tap(sharedMoreButton);
    await tester.pumpAndSettle();
    expect(find.text('Create Folder'), findsOneWidget);
    expect(find.text('Sort'), findsOneWidget);
    expect(find.text('Folders'), findsOneWidget);

    // Dismiss without selecting anything.
    await tester.tapAt(const Offset(195, 40));
    await tester.pumpAndSettle();
    expect(find.text('Create Folder'), findsNothing);
    await settleWrites(tester);
  });

  testWidgets('wide Miuix window hides and restores the docked folder list', (
    tester,
  ) async {
    manager.createFolder('Reading');
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    App.mainNavigatorKey = App.rootNavigatorKey;
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: App.rootNavigatorKey,
        theme: MiuixTheme.apply(
          ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue)),
        ),
        builder: (context, child) => miuix.MiuixTheme(
          data: miuix.MiuixThemeData(
            colors: hyperOsMiuixColors(
              seed: Theme.of(context).colorScheme.primary,
              dark: false,
            ),
            textStyles: miuix.defaultTextStyles(),
            brightness: Brightness.light,
          ),
          child: child!,
        ),
        home: const Scaffold(body: FavoritesPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // Dock + overview chrome: the sidebar hide control and the glass chips.
    expect(find.byTooltip('Hide folder list').hitTestable(), findsOneWidget);
    expect(
      find.byKey(const ValueKey('miuix_favorites_sidebar_button')),
      findsNothing,
    );
    expect(allChip, findsOneWidget);
    expect(chip(tester, 'miuix_favorites_chip_all').selected, isTrue);

    await tester.tap(find.byTooltip('Hide folder list').hitTestable());
    await tester.pumpAndSettle();
    expect(appdata.implicitData['favoriteSidebarHidden'], isTrue);
    // The bar now offers the way back to the docked folder list.
    final showSidebar = find.byKey(
      const ValueKey('miuix_favorites_sidebar_button'),
    );
    expect(showSidebar, findsOneWidget);
    expect(find.byTooltip('Show folder list'), findsOneWidget);
    expect(find.byTooltip('Hide folder list').hitTestable(), findsNothing);

    await tester.tap(showSidebar);
    await tester.pumpAndSettle();
    expect(appdata.implicitData['favoriteSidebarHidden'], isFalse);
    expect(showSidebar, findsNothing);
    expect(find.byTooltip('Hide folder list').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    await settleWrites(tester);
  });

  testWidgets('Liquid Glass folder strip follows horizontal folder paging', (
    tester,
  ) async {
    appdata.settings[kSystemStyleKey] = 'liquidGlass';
    manager.createFolder('Reading');
    manager.createFolder('Art');
    await openOverlayPage(tester, dark: false);
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.takeException(), isNull);
    expect(find.byType(AppLiquidSegmentedTabs), findsOneWidget);
    expect(find.byType(PageView), findsOneWidget);

    final track = find.byKey(const ValueKey('liquid-segmented-track'));
    final indicator = find.byKey(
      const ValueKey('liquid-segmented-selected-indicator'),
    );
    expect(track, findsOneWidget);
    expect(indicator, findsOneWidget);
    final barBefore = tester.getRect(track);
    final indicatorBefore = tester.getRect(indicator);

    // A partial horizontal swipe moves the page and the selected capsule,
    // while the capsule bar itself stays fixed in place like Discover and
    // Categories.
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(PageView)),
    );
    // The first move crosses the drag slop and starts the page scroll; the
    // following moves advance the page without releasing the finger.
    for (var i = 0; i < 4; i++) {
      await gesture.moveBy(const Offset(-35, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(tester.takeException(), isNull);
    expect(tester.getRect(track), barBefore);
    final indicatorMid = tester.getRect(indicator);
    expect(indicatorMid.left, greaterThan(indicatorBefore.left + 1));
    expect(indicatorMid.top, indicatorBefore.top);
    // Carry the drag past half a page so the release commits the next folder.
    for (var i = 0; i < 4; i++) {
      await gesture.moveBy(const Offset(-35, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.getRect(track), barBefore);
    expect(appdata.implicitData['favoriteFolder'], selected('Reading'));
    await settleWrites(tester);
  });

  testWidgets('fixed Liquid Glass folder bar hides while searching a folder', (
    tester,
  ) async {
    appdata.settings[kSystemStyleKey] = 'liquidGlass';
    manager.createFolder('Reading');
    appdata.implicitData['favoriteFolder'] = selected('Reading');
    await openOverlayPage(tester, dark: false);
    await tester.pump(const Duration(milliseconds: 200));
    final track = find.byKey(const ValueKey('liquid-segmented-track'));
    expect(track, findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(sharedMoreButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(track, findsNothing);
    expect(find.byType(AppSearchField), findsOneWidget);

    await tester.tap(find.byTooltip('Cancel'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(track, findsOneWidget);
    await settleWrites(tester);
  });

  testWidgets(
    'filter pills sit inside the shared gradient band while content scrolls behind',
    (tester) async {
      for (var i = 0; i < 24; i++) {
        manager.createFolder('Folder ${i.toString().padLeft(2, '0')}');
      }
      await openOverlayPage(tester, dark: false);
      expect(tester.takeException(), isNull);

      // The shared band covers the action row (56) and rolling title band (56)
      // and ends exactly above the floating pill row, so its progressive blur
      // fades out before touching the pills.
      const pillsTop = 112.0;
      const pillsBottom = 160.0;
      final band = find.byType(MiuixGradientTopBar);
      expect(band, findsOneWidget);
      final topBar = tester.widget<MiuixGradientTopBar>(band);
      expect(topBar.extent, 112);
      expect(topBar.overhang, 0);
      expect(topBar.showBackdrop, isFalse);
      final bandRect = tester.getRect(band);
      expect(bandRect.top, 0);
      expect(bandRect.bottom, closeTo(pillsTop, 0.01));
      // The full gradient backdrop sits behind the pill row and keeps fading
      // below the capsules, while the capsules themselves paint above it.
      final backdrop = find.byType(MiuixGradientBarBackdrop);
      expect(backdrop, findsOneWidget);
      final backdropRect = tester.getRect(backdrop);
      expect(backdropRect.top, 0);
      expect(
        backdropRect.bottom,
        closeTo(pillsBottom + MiuixGradientBarDefaults.overhang, 0.01),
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
      expect(gradients.first.colors.last.a, 0);
      expect(
        find
            .descendant(of: backdrop, matching: find.byType(BackdropFilter))
            .evaluate()
            .length,
        1,
      );
      expect(
        find.descendant(of: backdrop, matching: find.byType(ShaderMask)),
        findsOneWidget,
      );
      expect(MiuixGradientBarDefaults.blurHold, .55);

      // The glass filter row sits below the shared title row, inside the band.
      expect(allChip, findsOneWidget);
      final chipRect = tester.getRect(allChip);
      expect(chipRect.top, greaterThanOrEqualTo(pillsTop));
      expect(chipRect.bottom, lessThanOrEqualTo(pillsBottom));

      // The pinned filter row paints no opaque background strip.
      final pinned = find.ancestor(
        of: allChip,
        matching: find.byType(SliverPersistentHeader),
      );
      expect(pinned, findsOneWidget);
      for (final element
          in find
              .descendant(of: pinned, matching: find.byType(ColoredBox))
              .evaluate()) {
        final box = element.widget as ColoredBox;
        expect(
          box.color.a,
          lessThan(0.95),
          reason: 'pinned filter bar must not paint an opaque strip',
        );
      }
      for (final element
          in find
              .descendant(of: pinned, matching: find.byType(Material))
              .evaluate()) {
        final material = element.widget as Material;
        final opaque =
            material.type != MaterialType.transparency &&
            (material.color?.a ?? 0) > 0.9;
        expect(
          opaque,
          isFalse,
          reason:
              'pinned filter bar must stay transparent over content: '
              'type=${material.type} color=${material.color} '
              'size=${element.size}',
        );
      }

      // The overview scroll view spans the whole pane behind title and pills.
      final scroll = find.byType(SmoothCustomScrollView).first;
      expect(tester.getRect(scroll).top, 0);
      expect(tester.getRect(scroll).height, 844);

      // Only the overview grid tiles (not the pinned folder chips, which
      // legitimately sit in the pill row) are checked for the scroll behind.
      final grid = find.byType(SliverGrid).first;
      var behindBefore = false;
      for (var i = 0; i < 24; i++) {
        final f = find.descendant(
          of: grid,
          matching: find.text('Folder ${i.toString().padLeft(2, '0')}'),
        );
        if (f.evaluate().isEmpty) continue;
        final r = tester.getRect(f.first);
        if (r.height > 0 && r.top < pillsBottom && r.bottom > pillsTop) {
          behindBefore = true;
        }
      }
      expect(behindBefore, isFalse);

      await tester.drag(scroll, const Offset(0, -100));
      await tester.pump();
      expect(tester.takeException(), isNull);

      // Once the title has fully collapsed the pinned pill row has moved up by
      // exactly the title band (56dp) and stays glued under the action row
      // while still sitting inside the shared blur band.
      final collapsedChipRect = tester.getRect(allChip);
      expect(
        collapsedChipRect,
        chipRect.shift(
          const Offset(0, -MiuixRollingHeaderDefaults.titleExtent),
        ),
      );
      final collapsedPillsTop =
          pillsTop - MiuixRollingHeaderDefaults.titleExtent;
      final collapsedPillsBottom =
          pillsBottom - MiuixRollingHeaderDefaults.titleExtent;
      expect(collapsedChipRect.top, greaterThanOrEqualTo(collapsedPillsTop));
      expect(collapsedChipRect.bottom, lessThanOrEqualTo(collapsedPillsBottom));
      expect(tester.getRect(band).bottom, closeTo(collapsedPillsTop, 0.05));
      final scrollable = tester.state<ScrollableState>(
        find.descendant(of: scroll, matching: find.byType(Scrollable)).first,
      );
      expect(scrollable.position.pixels, greaterThan(60));
      // Keep dragging: once a folder title row reaches the collapsed pill band
      // it must be painted behind the pinned pills (and the pills stay glued
      // under the action row at full collapse).
      var behind = false;
      for (var step = 0; step < 12 && !behind; step++) {
        await tester.drag(scroll, const Offset(0, -40));
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(tester.getRect(allChip), collapsedChipRect);
        for (var i = 0; i < 24; i++) {
          final f = find.descendant(
            of: grid,
            matching: find.text('Folder ${i.toString().padLeft(2, '0')}'),
          );
          if (f.evaluate().isEmpty) continue;
          final r = tester.getRect(f.first);
          if (r.height > 0 &&
              r.top < collapsedPillsBottom &&
              r.bottom > collapsedPillsTop) {
            behind = true;
            break;
          }
        }
      }
      expect(
        behind,
        isTrue,
        reason:
            'folder content should scroll behind the pinned filter pills under '
            'the shared blur band',
      );
      await settleWrites(tester);
    },
  );
}
