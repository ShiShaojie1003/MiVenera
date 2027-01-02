import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_miuix/miuix.dart' as miuix;
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/components.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/app_page_route.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/foundation/comic_source/comic_source.dart';
import 'package:venera/foundation/comic_type.dart';
import 'package:venera/foundation/history.dart';
import 'package:venera/foundation/home_layout.dart';
import 'package:venera/pages/main_page.dart';
import 'package:venera/pages/search_page.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/translations.dart';

const _tabIcons = [
  Icons.home_outlined,
  Icons.local_activity_outlined,
  Icons.explore_outlined,
  Icons.category_outlined,
];

const _tabLabels = ['Home', 'Favorites', 'Explore', 'Categories'];

Widget _wrapMiuix(Widget home) {
  return MaterialApp(
    navigatorKey: App.rootNavigatorKey,
    theme: MiuixTheme.apply(
      ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue)),
    ),
    builder: (context, child) {
      return miuix.MiuixTheme(
        data: miuix.MiuixThemeData(
          colors: hyperOsMiuixColors(
            seed: Theme.of(context).colorScheme.primary,
            dark: false,
          ),
          textStyles: miuix.defaultTextStyles(),
          brightness: Brightness.light,
        ),
        child: child!,
      );
    },
    home: home,
  );
}

class _PullProbePage extends StatelessWidget {
  const _PullProbePage(this.index, {this.physics});

  final int index;
  final ScrollPhysics? physics;

  @override
  Widget build(BuildContext context) {
    return MiuixRollingHeaderScrollListener(
      child: Material(
        color: const Color(0xFFF4F4F4),
        child: ListView.builder(
          key: ValueKey('pull-probe-$index'),
          physics: physics ?? const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
          itemCount: 40,
          itemBuilder: (context, i) => SizedBox(
            height: 72,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('Page $index row $i'),
            ),
          ),
        ),
      ),
    );
  }
}

ComicSource _fixtureSource(String key) {
  return ComicSource(
    'Pull Search Source',
    key,
    null,
    null,
    null,
    null,
    const [],
    const SearchPageData(null, null, null),
    null,
    null,
    null,
    null,
    null,
    null,
    '',
    '',
    '1',
    null,
    null,
    null,
    null,
    null,
    null,
    null,
    null,
    null,
    null,
    null,
    null,
    false,
    false,
    null,
    null,
  );
}

void main() {
  late Directory dataDir;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await AppTranslation.init();
    dataDir = Directory.systemTemp.createTempSync('venera-top-pull-search-');
    App.dataPath = dataDir.path;
    await HistoryManager().init();
    await appdata.writeImplicitData();
  });

  tearDownAll(() async {
    HistoryManager().close();
    for (var attempt = 0; attempt < 20; attempt++) {
      try {
        dataDir.deleteSync(recursive: true);
        return;
      } on FileSystemException {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    }
  });

  setUp(() {
    appdata.settings['language'] = 'en-US';
    appdata.settings['systemStyle'] = 'miuix';
    appdata.settings['theme_mode'] = 'light';
    appdata.settings['color'] = 'blue';
    appdata.settings['holidayEffects'] = false;
    appdata.settings['dismissedHoliday'] = '';
    appdata.settings['searchSources'] = <String>[];
    appdata.settings['defaultSearchTarget'] = null;
    appdata.settings['initialPage'] = 0;
    appdata.settings['webdav'] = null;
    appdata.settings['batteryOptimizationPrompted'] = true;
    appdata.settings['homeSections'] = [
      for (final section in kHomeSections)
        {
          'id': section.id,
          'visible': const {
            'history',
            'comicSource',
            'webdavLibrary',
          }.contains(section.id),
        },
    ];
    HistoryManager().clearHistory();
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
  });

  tearDown(() {
    appdata.settings['systemStyle'] = 'material';
    appdata.settings['webdav'] = null;
  });

  Future<ValueNotifier<int>> pumpPullPane(
    WidgetTester tester, {
    ScrollPhysics? physics,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);

    final navigator = GlobalKey<NavigatorState>();
    App.mainNavigatorKey = navigator;
    final commits = ValueNotifier<int>(0);

    await tester.pumpWidget(
      _wrapMiuix(
        Material(
          type: MaterialType.transparency,
          child: NaviPane(
            navigatorKey: navigator,
            observer: NaviObserver(),
            paneItems: [
              for (var i = 0; i < _tabLabels.length; i++)
                PaneItemEntry(
                  label: _tabLabels[i],
                  icon: _tabIcons[i],
                  activeIcon: _tabIcons[i],
                ),
            ],
            paneActions: [
              PaneActionEntry(
                icon: Icons.search,
                label: 'Search',
                onTap: () => commits.value++,
              ),
            ],
            miuixHeaderExtent: (_) => 0,
            onTopPullSearch: () => commits.value++,
            pageBuilder: (index) => _PullProbePage(index, physics: physics),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    return commits;
  }

  testWidgets(
    'top pull fires once on each main tab and only when starting at top',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);

      final navigator = GlobalKey<NavigatorState>();
      App.mainNavigatorKey = navigator;
      var commits = 0;

      await tester.pumpWidget(
        _wrapMiuix(
          Material(
            type: MaterialType.transparency,
            child: NaviPane(
              navigatorKey: navigator,
              observer: NaviObserver(),
              paneItems: [
                for (var i = 0; i < _tabLabels.length; i++)
                  PaneItemEntry(
                    label: _tabLabels[i],
                    icon: _tabIcons[i],
                    activeIcon: _tabIcons[i],
                  ),
              ],
              paneActions: [
                PaneActionEntry(
                  icon: Icons.search,
                  label: 'Search',
                  onTap: () => commits++,
                ),
              ],
              miuixHeaderExtent: (_) => 0,
              onTopPullSearch: () => commits++,
              pageBuilder: (index) => _PullProbePage(index),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      final preview = find.byKey(
        const ValueKey('miuix_top_pull_search_preview'),
      );
      for (var tab = 0; tab < 4; tab++) {
        if (tab > 0) {
          await tester.tap(find.byIcon(_tabIcons[tab]).hitTestable());
          await tester.pumpAndSettle();
        }
        final scroll = find.byKey(ValueKey('pull-probe-$tab'));
        expect(scroll, findsOneWidget);
        final before = commits;
        final gesture = await tester.startGesture(tester.getCenter(scroll));
        await gesture.moveBy(const Offset(0, 20)); // touch slop
        await tester.pump();
        await gesture.moveBy(const Offset(0, 40));
        await tester.pump();
        final midDragCommits = commits;
        expect(preview, findsOneWidget);
        final midWidth = tester.getSize(preview).width;
        expect(
          midWidth,
          greaterThan(42.0),
          reason: 'tab $tab preview grows with the pull',
        );
        expect(
          midWidth,
          lessThan(358.0),
          reason: 'tab $tab preview is only part-way at 40px',
        );
        await gesture.moveBy(const Offset(0, 40));
        await tester.pump();
        final wider = tester.getSize(preview).width;
        expect(
          wider,
          greaterThan(midWidth),
          reason: 'tab $tab preview keeps following the finger',
        );
        await gesture.moveBy(const Offset(0, 40));
        await tester.pump();
        expect(
          commits,
          midDragCommits,
          reason: 'tab $tab opens only on release, not mid-drag',
        );
        await gesture.up();
        await tester.pumpAndSettle();
        expect(commits, before + 1, reason: 'release commits the search');
      }

      // Returning to the top from a scrolled position is not a top pull.
      await tester.tap(find.byIcon(_tabIcons[0]).hitTestable());
      await tester.pumpAndSettle();
      final scroll = find.byKey(const ValueKey('pull-probe-0'));
      await tester.drag(scroll, const Offset(0, -240));
      await tester.pumpAndSettle();
      final before = commits;
      final gesture = await tester.startGesture(tester.getCenter(scroll));
      await gesture.moveBy(const Offset(0, 20));
      await tester.pump();
      await gesture.moveBy(const Offset(0, 260));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();
      expect(commits, before);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'short pull below minimum distance springs back without opening search',
    (tester) async {
      final commits = await pumpPullPane(tester);
      final scroll = find.byKey(const ValueKey('pull-probe-0'));
      final preview = find.byKey(
        const ValueKey('miuix_top_pull_search_preview'),
      );

      final gesture = await tester.startGesture(tester.getCenter(scroll));
      await gesture.moveBy(const Offset(0, 20)); // touch slop
      await tester.pump();
      await gesture.moveBy(const Offset(0, 60));
      await tester.pump();
      expect(
        preview,
        findsOneWidget,
        reason: 'preview still follows the finger',
      );
      expect(commits.value, 0);

      await gesture.up();
      await tester.pumpAndSettle();
      expect(commits.value, 0, reason: '60px is below the commit floor');
      expect(preview, findsNothing, reason: 'short pull springs back');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('sustained slow pull past minimum distance commits', (
    tester,
  ) async {
    final commits = await pumpPullPane(tester);
    final scroll = find.byKey(const ValueKey('pull-probe-0'));

    final gesture = await tester.startGesture(tester.getCenter(scroll));
    await gesture.moveBy(const Offset(0, 20)); // touch slop
    await tester.pump(const Duration(milliseconds: 200));
    for (var i = 0; i < 3; i++) {
      await gesture.moveBy(const Offset(0, 40));
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(commits.value, 0, reason: 'release decides the commit');

    await gesture.up();
    await tester.pumpAndSettle();
    expect(commits.value, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tiny fast flick below minimum distance cannot open search', (
    tester,
  ) async {
    final commits = await pumpPullPane(tester);
    final scroll = find.byKey(const ValueKey('pull-probe-0'));

    final gesture = await tester.startGesture(tester.getCenter(scroll));
    await gesture.moveBy(const Offset(0, 20)); // touch slop
    await tester.pump(const Duration(milliseconds: 16));
    await gesture.moveBy(const Offset(0, 25));
    await tester.pump(const Duration(milliseconds: 16));
    await gesture.moveBy(const Offset(0, 10));
    await tester.pump(const Duration(milliseconds: 16));
    expect(commits.value, 0, reason: 'high velocity cannot bypass the floor');

    await gesture.up();
    await tester.pumpAndSettle();
    expect(commits.value, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reversing the pull before release cancels the search open', (
    tester,
  ) async {
    final commits = await pumpPullPane(tester);
    final scroll = find.byKey(const ValueKey('pull-probe-0'));
    final preview = find.byKey(const ValueKey('miuix_top_pull_search_preview'));

    final gesture = await tester.startGesture(tester.getCenter(scroll));
    await gesture.moveBy(const Offset(0, 20)); // touch slop
    await tester.pump(const Duration(milliseconds: 200));
    await gesture.moveBy(const Offset(0, 70));
    await tester.pump(const Duration(milliseconds: 200));
    await gesture.moveBy(const Offset(0, 70));
    await tester.pump(const Duration(milliseconds: 200));
    expect(preview, findsOneWidget, reason: 'past the commit floor mid-drag');
    expect(commits.value, 0);

    await gesture.moveBy(const Offset(0, -50));
    await tester.pump(const Duration(milliseconds: 16));
    await gesture.moveBy(const Offset(0, -50));
    await tester.pump(const Duration(milliseconds: 16));
    expect(commits.value, 0);

    await gesture.up();
    await tester.pumpAndSettle();
    expect(commits.value, 0, reason: 'reversal must not open search');
    expect(preview, findsNothing, reason: 'cancelled preview springs back');
    expect(tester.takeException(), isNull);
  });

  testWidgets('upward reversal above distance floor still cancels the open', (
    tester,
  ) async {
    final commits = await pumpPullPane(
      tester,
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
    );
    final scroll = find.byKey(const ValueKey('pull-probe-0'));

    final gesture = await tester.startGesture(tester.getCenter(scroll));
    await gesture.moveBy(const Offset(0, 20)); // touch slop
    await tester.pump(const Duration(milliseconds: 200));
    await gesture.moveBy(const Offset(0, 80));
    await tester.pump(const Duration(milliseconds: 200));
    await gesture.moveBy(const Offset(0, 50));
    await tester.pump(const Duration(milliseconds: 200));
    await gesture.moveBy(const Offset(0, -20));
    await tester.pump(const Duration(milliseconds: 16));
    await gesture.moveBy(const Offset(0, -10));
    await tester.pump(const Duration(milliseconds: 16));

    await gesture.up();
    await tester.pumpAndSettle();
    expect(commits.value, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pulling down on Home opens SearchPage and focuses the input', (
    tester,
  ) async {
    final entry = _history('pull-history');
    HistoryManager().addHistory(entry);
    await _cacheCover(tester, entry);
    const sourceKey = 'top_pull_search_fixture';
    ComicSourceManager().add(_fixtureSource(sourceKey));
    addTearDown(() => ComicSourceManager().remove(sourceKey));
    appdata.settings['searchSources'] = <String>[sourceKey];
    appdata.settings['defaultSearchTarget'] = sourceKey;

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 480);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_wrapMiuix(const MainPage()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final scroll = find.byType(SmoothCustomScrollView).first;
    // Commit needs 96px beyond the touch slop.
    final gesture = await tester.startGesture(tester.getCenter(scroll));
    await gesture.moveBy(const Offset(0, 20)); // touch slop
    await tester.pump();
    await gesture.moveBy(const Offset(0, 50));
    await gesture.moveBy(const Offset(0, 50));
    await gesture.moveBy(const Offset(0, 50));
    await tester.pump();
    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }

    expect(find.byType(SearchPage), findsOneWidget);
    final field = tester.widget<TextField>(find.byType(TextField).first);
    expect(field.focusNode?.hasFocus, isTrue);
    expect(tester.testTextInput.isVisible, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'rapid open then immediate back keeps SearchPage, focus and IME clean',
    (tester) async {
      const sourceKey = 'top_pull_search_fixture';
      ComicSourceManager().add(_fixtureSource(sourceKey));
      addTearDown(() => ComicSourceManager().remove(sourceKey));
      appdata.settings['searchSources'] = <String>[sourceKey];
      appdata.settings['defaultSearchTarget'] = sourceKey;

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 480);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_wrapMiuix(const MainPage()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      void expectNoFocusedFieldOrIme() {
        final fields = tester.widgetList<TextField>(find.byType(TextField));
        for (final field in fields) {
          expect(
            field.focusNode?.hasFocus ?? false,
            isFalse,
            reason: 'search field must not be focused after back begins',
          );
        }
        expect(
          tester.testTextInput.isVisible,
          isFalse,
          reason: 'test IME must stay hidden after back begins',
        );
      }

      Future<void> pullToOpenSearch() async {
        final scroll = find.byType(SmoothCustomScrollView).first;
        final gesture = await tester.startGesture(tester.getCenter(scroll));
        await gesture.moveBy(const Offset(0, 20)); // touch slop
        await tester.pump();
        await gesture.moveBy(const Offset(0, 50));
        await gesture.moveBy(const Offset(0, 50));
        await gesture.moveBy(const Offset(0, 50));
        await tester.pump();
        await gesture.up();
        await tester.pump();
      }

      // Back while the push transition is still in flight.
      await pullToOpenSearch();
      await tester.pump(const Duration(milliseconds: 80));
      expect(find.byType(SearchPage), findsOneWidget);
      App.mainNavigatorKey!.currentState!.pop();
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(find.byType(SearchPage), findsOneWidget);
      expectNoFocusedFieldOrIme();
      await tester.pumpAndSettle();
      expect(find.byType(SearchPage), findsNothing);
      expect(tester.testTextInput.isVisible, isFalse);

      // Back immediately after the push completes, before the queued
      // post-frame focus/IME callbacks have run.
      await pullToOpenSearch();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(SearchPage), findsOneWidget);
      App.mainNavigatorKey!.currentState!.pop();
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(find.byType(SearchPage), findsOneWidget);
      expectNoFocusedFieldOrIme();
      await tester.pumpAndSettle();
      expect(find.byType(SearchPage), findsNothing);
      expect(tester.testTextInput.isVisible, isFalse);

      // A later normal open still settles on one focused SearchPage.
      await pullToOpenSearch();
      await tester.pump(const Duration(milliseconds: 400));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(find.byType(SearchPage), findsOneWidget);
      final field = tester.widget<TextField>(find.byType(TextField).first);
      expect(field.focusNode?.hasFocus, isTrue);
      expect(tester.testTextInput.isVisible, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('drag-open below commit springs back and never shows the page', (
    tester,
  ) async {
    const sourceKey = 'top_pull_search_fixture';
    ComicSourceManager().add(_fixtureSource(sourceKey));
    addTearDown(() => ComicSourceManager().remove(sourceKey));
    appdata.settings['searchSources'] = <String>[sourceKey];
    appdata.settings['defaultSearchTarget'] = sourceKey;

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 480);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_wrapMiuix(const MainPage()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final scroll = find.byType(SmoothCustomScrollView).first;
    final preview = find.byKey(const ValueKey('miuix_top_pull_search_preview'));
    final gesture = await tester.startGesture(tester.getCenter(scroll));
    await gesture.moveBy(const Offset(0, 20)); // touch slop
    await tester.pump();
    // Only 30px past the top: below the 96px minimum commit distance.
    await gesture.moveBy(const Offset(0, 30));
    await tester.pump();
    expect(preview, findsOneWidget, reason: 'preview follows the finger');
    expect(find.byType(SearchPage), findsNothing);
    expect(tester.testTextInput.isVisible, isFalse);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(preview, findsNothing, reason: 'preview springs back on cancel');
    expect(find.byType(SearchPage), findsNothing);
    expect(tester.testTextInput.isVisible, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('upward header drag collapses the open search with the finger', (
    tester,
  ) async {
    const sourceKey = 'top_pull_search_fixture';
    ComicSourceManager().add(_fixtureSource(sourceKey));
    addTearDown(() => ComicSourceManager().remove(sourceKey));
    appdata.settings['searchSources'] = <String>[sourceKey];
    appdata.settings['defaultSearchTarget'] = sourceKey;

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 480);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_wrapMiuix(const MainPage()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final scroll = find.byType(SmoothCustomScrollView).first;
    final gesture = await tester.startGesture(tester.getCenter(scroll));
    await gesture.moveBy(const Offset(0, 20)); // touch slop
    await tester.pump();
    await gesture.moveBy(const Offset(0, 60));
    await gesture.moveBy(const Offset(0, 60));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.byType(SearchPage), findsOneWidget);
    expect(tester.testTextInput.isVisible, isTrue);

    // Upward drag starting inside the header band follows the finger.
    final dragGesture = await tester.startGesture(
      tester.getTopLeft(find.byType(SearchPage).first) + const Offset(10, 30),
    );
    await dragGesture.moveBy(const Offset(0, -8));
    await tester.pump();
    await dragGesture.moveBy(const Offset(0, -70));
    await tester.pump();
    // Still on screen, partially collapsed.
    expect(find.byType(SearchPage), findsOneWidget);
    await dragGesture.moveBy(const Offset(0, -120));
    await dragGesture.up();
    await tester.pumpAndSettle();
    expect(find.byType(SearchPage), findsNothing);
    expect(tester.testTextInput.isVisible, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('content scroll drag dismisses the keyboard', (tester) async {
    const sourceKey = 'top_pull_search_fixture';
    ComicSourceManager().add(_fixtureSource(sourceKey));
    addTearDown(() => ComicSourceManager().remove(sourceKey));
    appdata.settings['searchSources'] = <String>[sourceKey];
    appdata.settings['defaultSearchTarget'] = sourceKey;

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 480);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_wrapMiuix(const MainPage()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final scroll = find.byType(SmoothCustomScrollView).first;
    final gesture = await tester.startGesture(tester.getCenter(scroll));
    await gesture.moveBy(const Offset(0, 20)); // touch slop
    await tester.pump();
    await gesture.moveBy(const Offset(0, 60));
    await gesture.moveBy(const Offset(0, 60));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);

    // A drag on the suggestion content closes the keyboard but the page
    // stays and momentum scrolls the list.
    await tester.drag(find.byType(SearchPage).first, const Offset(0, -60));
    await tester.pumpAndSettle();
    expect(find.byType(SearchPage), findsOneWidget);
    expect(tester.testTextInput.isVisible, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'committed pull hands the preview to the search page without snapping back',
    (tester) async {
      const sourceKey = 'top_pull_search_fixture';
      ComicSourceManager().add(_fixtureSource(sourceKey));
      addTearDown(() => ComicSourceManager().remove(sourceKey));
      appdata.settings['searchSources'] = <String>[sourceKey];
      appdata.settings['defaultSearchTarget'] = sourceKey;

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 480);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_wrapMiuix(const MainPage()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      final scroll = find.byType(SmoothCustomScrollView).first;
      final preview = find.byKey(
        const ValueKey('miuix_top_pull_search_preview'),
      );
      final gesture = await tester.startGesture(tester.getCenter(scroll));
      await gesture.moveBy(const Offset(0, 20)); // touch slop
      await tester.pump();
      await gesture.moveBy(const Offset(0, 50));
      await gesture.moveBy(const Offset(0, 50));
      await gesture.moveBy(const Offset(0, 50));
      await tester.pump();
      expect(preview, findsOneWidget);
      final paintedWidth = tester.getSize(preview).width;

      await gesture.up();
      await tester.pump();

      // The route is pushed on the same frame, yet the preview is still
      // painted at its last finger width instead of collapsing to the
      // collapsed 42dp circle first.
      expect(
        preview,
        findsOneWidget,
        reason: 'preview stays frozen during the handoff instead of snapping',
      );
      expect(
        tester.getSize(preview).width,
        closeTo(paintedWidth, 1.0),
        reason: 'the handoff frame must not shrink the preview',
      );
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.byType(SearchPage), findsOneWidget);
      final destination = tester
          .widgetList<MiuixSearchHeroSurface>(
            find.descendant(
              of: find.byType(SearchPage),
              matching: find.byType(MiuixSearchHeroSurface),
            ),
          )
          .map((surface) => surface.progress)
          .reduce((a, b) => a > b ? a : b);
      expect(
        destination,
        greaterThan(0.5),
        reason: 'the search field surface continues from the pull progress',
      );

      await tester.pumpAndSettle();
      expect(preview, findsNothing);
      expect(find.byType(SearchPage), findsOneWidget);
      final focusedField = tester.widget<TextField>(
        find.byType(TextField).first,
      );
      expect(focusedField.focusNode?.hasFocus ?? false, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'only one search surface is visible during pull and handoff and the field matches the glass pill',
    (tester) async {
      const sourceKey = 'top_pull_search_fixture';
      ComicSourceManager().add(_fixtureSource(sourceKey));
      addTearDown(() => ComicSourceManager().remove(sourceKey));
      appdata.settings['searchSources'] = <String>[sourceKey];
      appdata.settings['defaultSearchTarget'] = sourceKey;

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 480);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_wrapMiuix(const MainPage()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      final scroll = find.byType(SmoothCustomScrollView).first;
      final preview = find.byKey(
        const ValueKey('miuix_top_pull_search_preview'),
      );
      final toolbarButton = find.byKey(
        const ValueKey('miuix_top_search_button'),
      );
      expect(toolbarButton, findsOneWidget);

      final gesture = await tester.startGesture(tester.getCenter(scroll));
      await gesture.moveBy(const Offset(0, 20)); // touch slop
      await tester.pump();
      await gesture.moveBy(const Offset(0, 50));
      await gesture.moveBy(const Offset(0, 50));
      await tester.pump();

      // The preview replaces the toolbar button instead of painting a second
      // glass search glyph on top of it.
      expect(preview, findsOneWidget);
      expect(toolbarButton, findsNothing);
      expect(find.byType(MiuixSearchHeroSurface), findsOneWidget);
      expect(
        find.descendant(of: preview, matching: find.byIcon(Icons.search)),
        findsOneWidget,
      );
      expect(
        tester.widget<MiuixSearchHeroSurface>(preview).blur,
        MiuixSearchHeroSurface.blurDefault,
        reason: 'the pull preview keeps the same glass blur as the field',
      );

      await gesture.up();
      await tester.pump();
      // First handoff frame: the frozen preview is the only search surface.
      expect(preview, findsOneWidget);
      expect(toolbarButton, findsNothing);

      await tester.pump(const Duration(milliseconds: 16));
      expect(find.byType(SearchPage), findsOneWidget);
      // Once the page's field advances from the handed-off progress it owns
      // the single visible search surface; the toolbar slot stays empty.
      expect(preview, findsNothing);
      expect(toolbarButton, findsNothing);
      expect(find.byType(MiuixSearchHeroSurface), findsOneWidget);

      final pageSurface = find.descendant(
        of: find.byType(SearchPage),
        matching: find.byType(MiuixSearchHeroSurface),
      );
      expect(
        find.descendant(of: pageSurface, matching: find.byIcon(Icons.search)),
        findsOneWidget,
      );

      await tester.pumpAndSettle();
      expect(preview, findsNothing);
      expect(find.byType(SearchPage), findsOneWidget);

      final field = tester.widget<TextField>(
        find
            .descendant(
              of: find.byType(SearchPage),
              matching: find.byType(TextField),
            )
            .first,
      );
      expect(
        field.decoration!.filled,
        isFalse,
        reason: 'no inherited opaque fill may mask the glass pill',
      );
      expect(field.decoration!.fillColor, Colors.transparent);

      final settledSurface = find
          .descendant(
            of: find.byType(SearchPage),
            matching: find.byType(MiuixSearchHeroSurface),
          )
          .first;
      expect(
        find.descendant(
          of: settledSurface,
          matching: find.byIcon(Icons.search),
        ),
        findsOneWidget,
        reason: 'the settled field keeps the shared leading search glyph',
      );
      await tester.enterText(
        find.descendant(of: settledSurface, matching: find.byType(TextField)),
        'abc',
      );
      await tester.pump();
      expect(
        find.descendant(of: settledSurface, matching: find.byIcon(Icons.clear)),
        findsOneWidget,
        reason: 'the clear button lives inside the glass pill',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('tapping the toolbar search action opens the shared surface', (
    tester,
  ) async {
    const sourceKey = 'top_pull_search_fixture';
    ComicSourceManager().add(_fixtureSource(sourceKey));
    addTearDown(() => ComicSourceManager().remove(sourceKey));
    appdata.settings['searchSources'] = <String>[sourceKey];
    appdata.settings['defaultSearchTarget'] = sourceKey;

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 480);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_wrapMiuix(const MainPage()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final searchButton = find.byKey(const ValueKey('miuix_top_search_button'));
    expect(searchButton, findsOneWidget);
    expect(tester.widget<MiuixSearchHeroSurface>(searchButton).progress, 0.0);
    await tester.tap(searchButton);
    await tester.pumpAndSettle();
    expect(find.byType(SearchPage), findsOneWidget);
    final surfaces = tester.widgetList<MiuixSearchHeroSurface>(
      find.descendant(
        of: find.byType(SearchPage),
        matching: find.byType(MiuixSearchHeroSurface),
      ),
    );
    expect(
      surfaces.any((surface) => surface.progress == 1.0),
      isTrue,
      reason: 'the settled search field keeps the full shared surface',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'short pull blurs the backdrop, previews history and fades upward on cancel',
    (tester) async {
      appdata.searchHistory = <String>['pull preview history'];
      addTearDown(() => appdata.searchHistory = <String>[]);
      final commits = await pumpPullPane(tester);
      final scroll = find.byKey(const ValueKey('pull-probe-0'));
      final preview = find.byKey(
        const ValueKey('miuix_top_pull_search_preview'),
      );
      final content = find.byKey(
        const ValueKey('miuix_top_pull_search_content'),
      );
      final backdrop = find.byKey(
        const ValueKey('miuix_top_pull_search_backdrop'),
      );
      expect(content, findsNothing);
      expect(backdrop, findsNothing);

      final gesture = await tester.startGesture(tester.getCenter(scroll));
      await gesture.moveBy(const Offset(0, 20)); // touch slop
      await tester.pump();
      await gesture.moveBy(const Offset(0, 60));
      await tester.pump();

      expect(commits.value, 0);
      expect(preview, findsOneWidget);
      expect(backdrop, findsOneWidget);
      expect(content, findsOneWidget);
      expect(find.text('Search History'), findsOneWidget);
      expect(
        tester.getTopLeft(preview).dy,
        greaterThan(50),
        reason: 'viewport damping moves the field well below the toolbar',
      );
      final opacityFinder = find.ancestor(
        of: content,
        matching: find.byType(Opacity),
      );
      final beforeOpacity = tester.widget<Opacity>(opacityFinder.first).opacity;
      final beforeTop = tester.getTopLeft(content).dy;
      expect(beforeOpacity, greaterThan(0));
      expect(beforeOpacity, lessThan(1));

      await gesture.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(commits.value, 0);
      expect(content, findsOneWidget);
      final afterOpacity = tester
          .widget<Opacity>(
            find.ancestor(of: content, matching: find.byType(Opacity)).first,
          )
          .opacity;
      final afterTop = tester.getTopLeft(content).dy;
      expect(
        afterOpacity,
        lessThan(beforeOpacity),
        reason: 'cancelled preview content fades out',
      );
      expect(
        afterTop,
        lessThan(beforeTop),
        reason: 'cancelled preview content moves upward while fading',
      );
      await tester.pumpAndSettle();
      expect(preview, findsNothing);
      expect(content, findsNothing);
      expect(backdrop, findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'search page expands from the search button to full screen and collapses back',
    (tester) async {
      const sourceKey = 'top_pull_search_fixture';
      ComicSourceManager().add(_fixtureSource(sourceKey));
      addTearDown(() => ComicSourceManager().remove(sourceKey));
      appdata.settings['searchSources'] = <String>[sourceKey];
      appdata.settings['defaultSearchTarget'] = sourceKey;

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 480);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_wrapMiuix(const MainPage()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      final searchButton = find.byKey(
        const ValueKey('miuix_top_search_button'),
      );
      final buttonRect = tester.getRect(searchButton);
      await tester.tap(searchButton);
      // First frame lays out the route offstage for Hero measurement; the
      // second zero-duration frame shows it at animation progress zero.
      await tester.pump();
      await tester.pump();

      final reveal = find.byKey(const ValueKey('miuix-search-page-reveal'));
      expect(reveal, findsOneWidget);
      Rect clipRect() {
        final clip = tester.renderObject<RenderClipRRect>(reveal);
        final dynamic clipper = clip.clipper;
        return clipper.rect as Rect;
      }

      final startRect = clipRect();
      expect(startRect.width, closeTo(buttonRect.width, 1.0));
      expect(startRect.height, closeTo(buttonRect.height, 1.0));
      expect(startRect.center.dx, closeTo(buttonRect.center.dx, 1.0));
      expect(startRect.center.dy, closeTo(buttonRect.center.dy, 1.0));

      await tester.pump(const Duration(milliseconds: 100));
      final midRect = clipRect();
      expect(midRect.width, greaterThan(buttonRect.width));
      expect(midRect.width, lessThan(390.0));
      expect(
        midRect.left,
        greaterThanOrEqualTo(0.0),
        reason: 'search page expands in place instead of sliding from the side',
      );

      await tester.pumpAndSettle();
      expect(reveal, findsNothing);
      expect(find.byType(SearchPage), findsOneWidget);
      final fieldRect = tester.getRect(
        find
            .descendant(
              of: find.byType(SearchPage),
              matching: find.byType(MiuixSearchHeroSurface),
            )
            .first,
      );
      expect(fieldRect.left, closeTo(56.0, 1.0));
      expect(fieldRect.top, closeTo(5.0, 1.0));
      expect(fieldRect.width, closeTo(326.0, 1.0));
      expect(fieldRect.height, closeTo(42.0, 1.0));

      App.mainNavigatorKey!.currentState!.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 240));
      expect(
        reveal,
        findsNothing,
        reason: 'closing uses the page-owned capsule morph, not page scaling',
      );
      final closingCapsule = find.byKey(
        const ValueKey('miuix_search_closing_capsule'),
      );
      expect(closingCapsule, findsOneWidget);
      final closingRect = tester.getRect(closingCapsule);
      expect(closingRect.width, lessThan(fieldRect.width));
      expect(closingRect.width, greaterThan(buttonRect.width));
      expect(closingRect.left, greaterThan(fieldRect.left));
      expect(closingRect.left, lessThan(buttonRect.left));
      final closingBack = tester.widget<Opacity>(
        find
            .ancestor(
              of: find.byType(BackButton),
              matching: find.byType(Opacity),
            )
            .first,
      );
      expect(closingBack.opacity, greaterThan(0.0));
      expect(closingBack.opacity, lessThan(1.0));
      final closingContent = tester.widget<SliverOpacity>(
        find.byKey(const ValueKey('miuix_search_closing_content')),
      );
      expect(closingContent.opacity, greaterThan(0.0));
      expect(closingContent.opacity, lessThan(1.0));
      final backdrop = tester.widget<ColoredBox>(
        find.byKey(const ValueKey('miuix_search_backdrop')),
      );
      expect(backdrop.color.a, greaterThan(0.0));
      expect(backdrop.color.a, lessThan(1.0));
      await tester.pumpAndSettle();
      expect(find.byType(SearchPage), findsNothing);
      expect(
        find.byKey(const ValueKey('miuix_top_search_button')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'pull search return shrinks the capsule into the toolbar button while fading chrome',
    (tester) async {
      const sourceKey = 'top_pull_search_return_fixture';
      ComicSourceManager().add(_fixtureSource(sourceKey));
      addTearDown(() => ComicSourceManager().remove(sourceKey));
      appdata.settings['searchSources'] = <String>[sourceKey];
      appdata.settings['defaultSearchTarget'] = sourceKey;

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 480);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_wrapMiuix(const MainPage()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      final buttonRect = tester.getRect(
        find.byKey(const ValueKey('miuix_top_search_button')),
      );
      final scroll = find.byType(SmoothCustomScrollView).first;
      final gesture = await tester.startGesture(tester.getCenter(scroll));
      await gesture.moveBy(const Offset(0, 20));
      await tester.pump();
      await gesture.moveBy(const Offset(0, 50));
      await gesture.moveBy(const Offset(0, 50));
      await gesture.moveBy(const Offset(0, 50));
      await tester.pump();
      final previewFinder = find.byKey(
        const ValueKey('miuix_top_pull_search_preview'),
      );
      expect(previewFinder, findsOneWidget);
      final draggedField = tester.getRect(previewFinder);
      await gesture.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(find.byType(SearchPage), findsOneWidget);

      App.mainNavigatorKey!.currentState!.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 240));
      expect(
        find.byKey(const ValueKey('miuix-search-page-reveal')),
        findsNothing,
      );
      expect(
        previewFinder,
        findsNothing,
        reason: 'the frozen pull preview must not replay on return',
      );
      final closingCapsule = find.byKey(
        const ValueKey('miuix_search_closing_capsule'),
      );
      expect(closingCapsule, findsOneWidget);
      final closingRect = tester.getRect(closingCapsule);
      expect(closingRect.top, lessThan(draggedField.top));
      expect(closingRect.left, greaterThan(draggedField.left));
      expect(closingRect.width, lessThan(draggedField.width));
      expect(closingRect.width, greaterThan(buttonRect.width));
      expect(
        closingRect.left,
        lessThan(buttonRect.left),
        reason: 'capsule is still travelling toward the round toolbar button',
      );
      await tester.pumpAndSettle();
      expect(find.byType(SearchPage), findsNothing);
      expect(previewFinder, findsNothing);
      expect(
        find.byKey(const ValueKey('miuix_top_search_button')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'predictive back drives the search close morph and cancel restores the page',
    (tester) async {
      const sourceKey = 'top_pull_search_predictive_fixture';
      ComicSourceManager().add(_fixtureSource(sourceKey));
      addTearDown(() => ComicSourceManager().remove(sourceKey));
      appdata.settings['searchSources'] = <String>[sourceKey];
      appdata.settings['defaultSearchTarget'] = sourceKey;
      appdata.settings['enablePredictiveBack'] = true;
      addTearDown(() => appdata.settings['enablePredictiveBack'] = true);

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 480);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_wrapMiuix(const MainPage()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      final searchButton = find.byKey(
        const ValueKey('miuix_top_search_button'),
      );
      final buttonRect = tester.getRect(searchButton);
      await tester.tap(searchButton);
      await tester.pumpAndSettle();
      expect(find.byType(SearchPage), findsOneWidget);
      final fieldRect = tester.getRect(
        find
            .descendant(
              of: find.byType(SearchPage),
              matching: find.byType(MiuixSearchHeroSurface),
            )
            .first,
      );
      expect(
        ModalRoute.of(tester.element(find.byType(SearchPage))),
        isA<AppPageRoute>(),
      );

      Future<bool> sendBack(String method, {double progress = 0.0}) async {
        ByteData? reply;
        await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          'flutter/backgesture',
          const StandardMethodCodec().encodeMethodCall(
            MethodCall(
              method,
              method == 'startBackGesture' ||
                      method == 'updateBackGestureProgress'
                  ? <String, dynamic>{
                      'touchOffset': <double>[5.0, 300.0],
                      'progress': progress,
                      'swipeEdge': 0,
                    }
                  : null,
            ),
          ),
          (ByteData? data) => reply = data,
        );
        if (reply == null) return false;
        final decoded = const StandardMethodCodec().decodeEnvelope(reply!);
        return decoded == true;
      }

      expect(await sendBack('startBackGesture', progress: 0.0), isTrue);
      await sendBack('updateBackGestureProgress', progress: 0.5);
      await tester.pump();
      expect(find.byType(SearchPage), findsOneWidget);
      final capsuleFinder = find.byKey(
        const ValueKey('miuix_search_closing_capsule'),
      );
      expect(capsuleFinder, findsOneWidget);
      final dragged = tester.getRect(capsuleFinder);
      expect(
        dragged.width,
        closeTo((fieldRect.width + buttonRect.width) / 2, 4.0),
        reason: 'predictive progress directly drives capsule width',
      );
      expect(
        dragged.left,
        closeTo((fieldRect.left + buttonRect.left) / 2, 4.0),
      );
      final draggedBack = tester.widget<Opacity>(
        find
            .ancestor(
              of: find.byType(BackButton),
              matching: find.byType(Opacity),
            )
            .first,
      );
      expect(draggedBack.opacity, closeTo(0.5, 0.02));
      final draggedContent = tester.widget<SliverOpacity>(
        find.byKey(const ValueKey('miuix_search_closing_content')),
      );
      expect(draggedContent.opacity, closeTo(0.5, 0.02));
      final draggedBackdrop = tester.widget<ColoredBox>(
        find.byKey(const ValueKey('miuix_search_backdrop')),
      );
      expect(draggedBackdrop.color.a, closeTo(0.5, 0.02));

      await sendBack('cancelBackGesture');
      await tester.pumpAndSettle();
      expect(find.byType(SearchPage), findsOneWidget);
      expect(capsuleFinder, findsNothing);
      final restoredField = tester.getRect(
        find
            .descendant(
              of: find.byType(SearchPage),
              matching: find.byType(MiuixSearchHeroSurface),
            )
            .first,
      );
      expect(restoredField.left, closeTo(fieldRect.left, 1.0));
      expect(restoredField.width, closeTo(fieldRect.width, 1.0));

      expect(await sendBack('startBackGesture', progress: 0.0), isTrue);
      await sendBack('updateBackGestureProgress', progress: 0.6);
      await tester.pump();
      await sendBack('commitBackGesture');
      await tester.pumpAndSettle();
      expect(find.byType(SearchPage), findsNothing);
      expect(
        find.byKey(const ValueKey('miuix_top_search_button')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'system back hiding the IME while the field is focused pops search directly',
    (tester) async {
      const sourceKey = 'top_pull_search_ime_fixture';
      ComicSourceManager().add(_fixtureSource(sourceKey));
      addTearDown(() => ComicSourceManager().remove(sourceKey));
      appdata.settings['searchSources'] = <String>[sourceKey];
      appdata.settings['defaultSearchTarget'] = sourceKey;

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 480);
      addTearDown(tester.view.reset);
      addTearDown(tester.view.resetViewInsets);

      await tester.pumpWidget(_wrapMiuix(const MainPage()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byKey(const ValueKey('miuix_top_search_button')));
      await tester.pumpAndSettle();
      expect(find.byType(SearchPage), findsOneWidget);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.focusNode!.hasFocus, isTrue);

      // Keyboard appears, then the system hides it for a back press while
      // Flutter focus remains on the field.
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await tester.pump();
      await tester.pump();
      expect(
        ModalRoute.of(tester.element(find.byType(SearchPage)))!.isCurrent,
        isTrue,
      );
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pump();
      await tester.pump();
      await tester.pumpAndSettle();
      expect(
        find.byType(SearchPage),
        findsNothing,
        reason:
            'first back must return to the previous page, not just hide IME',
      );
      expect(
        find.byKey(const ValueKey('miuix_top_search_button')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('aggregated search hides sources until unchecked', (
    tester,
  ) async {
    const sourceKey = 'top_pull_search_fixture';
    ComicSourceManager().add(_fixtureSource(sourceKey));
    addTearDown(() => ComicSourceManager().remove(sourceKey));
    appdata.settings['searchSources'] = <String>[sourceKey];
    appdata.settings['defaultSearchTarget'] = sourceKey;

    await tester.pumpWidget(_wrapMiuix(const SearchPage()));
    await tester.pumpAndSettle();

    final source = find.text('Pull Search Source');
    final checkbox = find.byType(Checkbox);
    expect(source, findsOneWidget);
    expect(tester.widget<Checkbox>(checkbox).value, isFalse);

    await tester.tap(checkbox);
    await tester.pumpAndSettle();
    expect(tester.widget<Checkbox>(checkbox).value, isTrue);
    expect(
      source,
      findsNothing,
      reason: 'aggregated search masks the per-source selector',
    );
    expect(find.text('Search in'), findsNothing);

    await tester.tap(checkbox);
    await tester.pumpAndSettle();
    expect(tester.widget<Checkbox>(checkbox).value, isFalse);
    expect(source, findsOneWidget);
    expect(find.text('Search in'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

History _history(String id) => History.fromMap({
  'type': ComicType.local.value,
  'time': 1735689600000,
  'title': 'Pull History',
  'subtitle': '',
  'cover': 'https://example.invalid/$id.png',
  'ep': 1,
  'page': 1,
  'id': id,
  'readEpisode': const <String>[],
  'max_page': null,
});

Future<void> _cacheCover(WidgetTester tester, History entry) async {
  final provider = findImageProvider(entry)!;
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
