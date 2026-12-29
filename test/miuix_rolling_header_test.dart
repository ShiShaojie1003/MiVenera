import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart' as miuix;
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/components.dart';
import 'package:venera/components/miuix_gradient_bar.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/foundation/comic_type.dart';
import 'package:venera/foundation/favorites.dart';
import 'package:venera/foundation/history.dart';
import 'package:venera/foundation/home_layout.dart';
import 'package:venera/pages/favorites/favorites_page.dart';
import 'package:venera/pages/main_page.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/translations.dart';

/// Regression tests for the shared rolling Miuix top bar (requirement 1):
/// an action row with Search + More above a large, left-aligned page title.
/// Scrolling the page up collapses the title into the centre of the action row;
/// every page keeps its own progress and scroll offset while offstage.
const double _pageWidth = 390;
const double _barHeight = MiuixGradientBarDefaults.barHeight;
const double _titleExtent = MiuixRollingHeaderDefaults.titleExtent;
const double _collapseDistance = MiuixRollingHeaderDefaults.collapseDistance;
const double _buttonSize = 42;
const double _buttonGap = 8;
const double _sidePadding = 16;
const Offset _collapsedCenter = Offset(_pageWidth / 2, _barHeight / 2);

const _searchKey = ValueKey('miuix_top_search_button');
const _moreKey = ValueKey('miuix_top_more_button');

const _labels = ['Home', 'Favorites', 'Explore', 'Categories'];
const _tabIcons = [
  Icons.home_outlined,
  Icons.local_activity_outlined,
  Icons.explore_outlined,
  Icons.category_outlined,
];

Widget _wrapMiuix(Widget home, {TextScaler? textScaler}) {
  return MaterialApp(
    navigatorKey: App.rootNavigatorKey,
    theme: MiuixTheme.apply(
      ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue)),
    ),
    builder: (context, child) {
      final mediaQuery = MediaQuery.of(context);
      return MediaQuery(
        data: textScaler == null
            ? mediaQuery
            : mediaQuery.copyWith(textScaler: textScaler),
        child: miuix.MiuixTheme(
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
      );
    },
    home: home,
  );
}

Finder _topBar() => find.byType(MiuixGradientTopBar);

Finder _title(String label) =>
    find.descendant(of: _topBar().first, matching: find.text(label));

/// The big, left-aligned resting title: left edge at the 24px gutter, inside
/// the 56px title band below the action row.
Rect _expectExpandedTitle(WidgetTester tester, String label) {
  final rect = tester.getRect(_title(label));
  expect(rect.left, closeTo(24, 1.5), reason: '$label expanded title left');
  expect(rect.top, greaterThanOrEqualTo(_barHeight), reason: '$label top');
  expect(
    rect.bottom,
    lessThanOrEqualTo(_barHeight + _titleExtent + 0.01),
    reason: '$label bottom',
  );
  expect(
    rect.center.dy,
    closeTo(_barHeight + _titleExtent / 2, 1.5),
    reason: '$label vertical centre in the title band',
  );
  return rect;
}

/// The compact title centred in the action row, between the two round buttons.
Rect _expectCollapsedTitle(WidgetTester tester, String label) {
  final rect = tester.getRect(_title(label));
  final pageWidth =
      tester.view.physicalSize.width / tester.view.devicePixelRatio;
  expect(
    rect.center.dx,
    closeTo(pageWidth / 2, 1.5),
    reason: '$label collapsed title centred horizontally',
  );
  expect(
    rect.center.dy,
    closeTo(_collapsedCenter.dy, 1.0),
    reason: '$label collapsed title centred in the action row',
  );
  expect(rect.top, greaterThanOrEqualTo(0), reason: '$label collapsed top');
  expect(
    rect.bottom,
    lessThanOrEqualTo(_barHeight + 0.01),
    reason: '$label collapsed bottom',
  );
  return rect;
}

/// Search and More are two 42px round buttons on the top row, right aligned,
/// with More at the 16px trailing gutter. Returns (search, more) rectangles.
(Rect, Rect) _expectActionRow(WidgetTester tester) {
  final pageWidth =
      tester.view.physicalSize.width / tester.view.devicePixelRatio;
  final search = tester.getRect(find.byKey(_searchKey));
  final more = tester.getRect(find.byKey(_moreKey));
  expect(search.size, const Size(_buttonSize, _buttonSize));
  expect(more.size, const Size(_buttonSize, _buttonSize));
  expect(search.top, closeTo((_barHeight - _buttonSize) / 2, 0.01));
  expect(more.top, closeTo(search.top, 0.01));
  expect(
    search.right,
    closeTo(pageWidth - _sidePadding - _buttonSize - _buttonGap, 0.01),
  );
  expect(more.right, closeTo(pageWidth - _sidePadding, 0.01));
  return (search, more);
}

ScrollableState _scrollableOf(WidgetTester tester, Finder scroll) {
  return tester.state<ScrollableState>(
    find.descendant(of: scroll, matching: find.byType(Scrollable)).first,
  );
}

Future<void> _tapTab(WidgetTester tester, IconData icon) async {
  await tester.tap(find.byIcon(icon).hitTestable());
  await tester.pumpAndSettle();
}

/// The floating bottom capsule auto-hides while the page scrolls down.
/// Pulling the list down a little brings it back without changing a compact
/// header: the list keeps well over one collapse distance of offset.
///
/// Uses explicit gesture steps because [BouncingScrollPhysics] eases into a
/// new drag (`dragStartDistanceMotionThreshold`): the first update after the
/// touch slop only moves the list by 3.5 / 3 px, so a plain two-step
/// `tester.drag` would not reveal the bar on pages that use bouncing physics.
Future<void> _revealBottomBar(WidgetTester tester, Finder scroll) async {
  final gesture = await tester.startGesture(tester.getCenter(scroll));
  await gesture.moveBy(const Offset(0, 20)); // touch slop: starts the drag
  await gesture.moveBy(const Offset(0, 12)); // first update: eased-in scroll
  await gesture.moveBy(const Offset(0, 20)); // next updates: full deltas
  await gesture.up();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 240));
}

/// A lightweight page that mimics a real tab: its own scroll view inside the
/// rolling-header listener, with a pointer counter to detect phantom hits from
/// offstage pages.
class _ProbePage extends StatelessWidget {
  const _ProbePage({required this.index, required this.onPointer});

  final int index;
  final void Function(int index) onPointer;

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) => onPointer(index),
      child: MiuixRollingHeaderScrollListener(
        child: Material(
          color: const Color(0xFFF4F4F4),
          child: ListView.builder(
            key: ValueKey('probe-scroll-$index'),
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.only(top: padding.top, bottom: padding.bottom),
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
      ),
    );
  }
}

Future<GlobalKey<NaviPaneState>> _pumpProbe(
  WidgetTester tester,
  List<int> pointers, {
  double width = _pageWidth,
  TextScaler? textScaler,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 844);
  addTearDown(tester.view.reset);
  final navigator = GlobalKey<NavigatorState>();
  App.mainNavigatorKey = navigator;
  final paneKey = GlobalKey<NaviPaneState>();
  await tester.pumpWidget(
    _wrapMiuix(
      Material(
        type: MaterialType.transparency,
        child: NaviPane(
          key: paneKey,
          navigatorKey: navigator,
          observer: NaviObserver(),
          paneItems: [
            for (var i = 0; i < 4; i++)
              PaneItemEntry(
                label: _labels[i],
                icon: _tabIcons[i],
                activeIcon: _tabIcons[i],
              ),
          ],
          paneActions: [
            PaneActionEntry(icon: Icons.search, label: 'Search', onTap: () {}),
            PaneActionEntry(
              icon: Icons.more_horiz_rounded,
              label: 'Overflow',
              miuixOverflow: true,
              onTap: () {},
            ),
          ],
          // Home-like pane: no extra band below the title strip.
          miuixHeaderExtent: (page) => 0,
          pageBuilder: (page) =>
              _ProbePage(index: page, onPointer: (i) => pointers[i]++),
        ),
      ),
      textScaler: textScaler,
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  return paneKey;
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await AppTranslation.init();
  });

  tearDownAll(() {
    App.mainNavigatorKey = null;
    appdata.settings[kSystemStyleKey] = 'material';
  });

  group('NaviPane rolling header', () {
    testWidgets(
      'every tab shows Search and More on one row above the left-aligned title',
      (tester) async {
        final pointers = List.filled(4, 0);
        final paneKey = await _pumpProbe(tester, pointers);

        for (var tab = 0; tab < 4; tab++) {
          if (tab > 0) await _tapTab(tester, _tabIcons[tab]);
          final (_, more) = _expectActionRow(tester);
          final title = _expectExpandedTitle(tester, _labels[tab]);

          // The title does not collide with the action row above it.
          expect(title.top, greaterThanOrEqualTo(more.bottom));

          // The page content starts below the shared header band, so the
          // first page row never sits underneath the title.
          final firstRow = tester.getRect(find.text('Page $tab row 0'));
          expect(
            firstRow.top,
            greaterThanOrEqualTo(_barHeight + _titleExtent),
            reason: 'content of tab $tab starts below the header',
          );

          // The shared menu anchor API points at the More button.
          final anchor = paneKey.currentState!.miuixMoreButtonRect();
          expect(anchor, isNotNull);
          expect(anchor!.left, closeTo(more.left, 0.01));
          expect(anchor.top, closeTo(more.top, 0.01));
          expect(anchor.width, closeTo(_buttonSize, 0.01));
          expect(anchor.height, closeTo(_buttonSize, 0.01));
        }
      },
    );

    testWidgets(
      'the title shrinks and travels continuously with the scroll offset',
      (tester) async {
        final pointers = List.filled(4, 0);
        await _pumpProbe(tester, pointers);

        final scroll = find.byKey(const ValueKey('probe-scroll-0'));
        final position = _scrollableOf(tester, scroll).position;
        final expanded = _expectExpandedTitle(tester, 'Home');
        final expandedCenter = expanded.center;

        final fullRange =
            1 -
            MiuixRollingHeaderDefaults.collapsedTitleFontSize /
                MiuixRollingHeaderDefaults.titleFontSize;

        final gesture = await tester.startGesture(tester.getCenter(scroll));
        // Cross the touch slop first; afterwards every 6px step moves the
        // content and the title by a small, deterministic amount.
        await gesture.moveBy(const Offset(0, -20));
        await tester.pump();

        var midSamples = 0;
        var lastCenterX = expandedCenter.dx;
        var lastCenterY = expandedCenter.dy;
        for (var i = 0; i < 12; i++) {
          await gesture.moveBy(const Offset(0, -6));
          await tester.pump();
          final pixels = position.pixels;
          final t = (pixels / _collapseDistance).clamp(0.0, 1.0).toDouble();
          final scale = 1 - fullRange * t;
          final rect = tester.getRect(_title('Home'));
          final reason = 'pixels=$pixels t=$t';
          expect(
            rect.center.dx,
            closeTo(
              expandedCenter.dx + (_collapsedCenter.dx - expandedCenter.dx) * t,
              2.0,
            ),
            reason: 'horizontal position $reason',
          );
          expect(
            rect.center.dy,
            closeTo(
              expandedCenter.dy + (_collapsedCenter.dy - expandedCenter.dy) * t,
              1.5,
            ),
            reason: 'vertical position $reason',
          );
          expect(
            rect.width,
            closeTo(expanded.width * scale, 0.8),
            reason: 'width $reason',
          );
          expect(
            rect.height,
            closeTo(expanded.height * scale, 0.5),
            reason: 'height $reason',
          );
          // Never jumps back or grows while scrolling up.
          expect(rect.center.dx, greaterThanOrEqualTo(lastCenterX - 0.01));
          expect(rect.center.dy, lessThanOrEqualTo(lastCenterY + 0.01));
          expect(rect.width, lessThanOrEqualTo(expanded.width + 0.01));
          lastCenterX = rect.center.dx;
          lastCenterY = rect.center.dy;
          if (t > 0 && t < 1) midSamples++;
        }
        expect(
          midSamples,
          greaterThanOrEqualTo(3),
          reason: 'the drag must sample intermediate collapse states',
        );

        await gesture.up();
        await tester.pumpAndSettle();
        final collapsed = _expectCollapsedTitle(tester, 'Home');
        expect(
          collapsed.height / expanded.height,
          closeTo(
            MiuixRollingHeaderDefaults.collapsedTitleFontSize /
                MiuixRollingHeaderDefaults.titleFontSize,
            0.03,
          ),
        );
        expect(position.pixels, greaterThanOrEqualTo(_collapseDistance));

        // Dragging back down restores the large title continuously and
        // clamps at the top without ever growing past the resting size.
        final down = await tester.startGesture(tester.getCenter(scroll));
        await down.moveBy(const Offset(0, 20));
        await tester.pump();
        await down.moveBy(const Offset(0, 60));
        await tester.pump();
        final midRect = tester.getRect(_title('Home'));
        expect(midRect.left, greaterThan(expanded.left));
        expect(midRect.left, lessThan(_collapsedCenter.dx));
        await down.moveBy(const Offset(0, 120));
        await tester.pump();
        expect(position.pixels, 0);
        expect(
          tester.getRect(_title('Home')).left,
          closeTo(expanded.left, 1.0),
        );
        expect(
          tester.getRect(_title('Home')).center.dy,
          closeTo(expandedCenter.dy, 1.5),
        );

        // Overscrolling past the top keeps the expanded title stable.
        await down.moveBy(const Offset(0, 40));
        await tester.pump();
        expect(position.pixels, 0);
        expect(
          tester.getRect(_title('Home')).left,
          closeTo(expanded.left, 1.0),
        );
        expect(tester.getRect(_title('Home')).center, expandedCenter);
        await down.up();
        await tester.pumpAndSettle();
        _expectExpandedTitle(tester, 'Home');
      },
    );

    testWidgets(
      'each tab owns its collapse state and offstage pages never steal input',
      (tester) async {
        final pointers = List.filled(4, 0);
        await _pumpProbe(tester, pointers);

        final homeScroll = find.byKey(const ValueKey('probe-scroll-0'));
        await tester.drag(homeScroll, const Offset(0, -120));
        await tester.pumpAndSettle();
        await _revealBottomBar(tester, homeScroll);
        final homePixels = _scrollableOf(tester, homeScroll).position.pixels;
        expect(homePixels, greaterThanOrEqualTo(_collapseDistance));
        _expectCollapsedTitle(tester, 'Home');

        // Switch to Favorites: its first frame already shows its own resting
        // title, never the Home state.
        final homePointerCount = pointers[0];
        await tester.tap(
          find.byIcon(Icons.local_activity_outlined).hitTestable(),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        _expectExpandedTitle(tester, 'Favorites');
        await tester.pumpAndSettle();
        _expectExpandedTitle(tester, 'Favorites');

        // Taps inside the visible page reach only that page; Home stays
        // mounted offstage but receives nothing.
        await tester.tapAt(const Offset(200, 500));
        await tester.pump();
        expect(pointers[1], 1);
        expect(pointers[0], homePointerCount);
        expect(pointers[2], 0);
        expect(pointers[3], 0);

        // Each tab collapses independently.
        await tester.drag(
          find.byKey(const ValueKey('probe-scroll-1')),
          const Offset(0, -120),
        );
        await tester.pumpAndSettle();
        _expectCollapsedTitle(tester, 'Favorites');

        // Returning to Home keeps its scroll offset and compact title, with
        // no intermediate rewind towards the expanded state.
        await _revealBottomBar(
          tester,
          find.byKey(const ValueKey('probe-scroll-1')),
        );
        await tester.tap(find.byIcon(Icons.home_outlined).hitTestable());
        await tester.pump();
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 50));
          _expectCollapsedTitle(tester, 'Home');
        }
        await tester.pumpAndSettle();
        _expectCollapsedTitle(tester, 'Home');
        expect(_scrollableOf(tester, homeScroll).position.pixels, homePixels);

        // Favorites had collapsed too and is still compact when revisited.
        await _tapTab(tester, Icons.local_activity_outlined);
        _expectCollapsedTitle(tester, 'Favorites');

        // Fresh tabs start expanded at their own top.
        await _tapTab(tester, Icons.explore_outlined);
        _expectExpandedTitle(tester, 'Explore');
        await _tapTab(tester, Icons.category_outlined);
        _expectExpandedTitle(tester, 'Categories');
      },
    );

    testWidgets(
      'large text scaling keeps the rolling title inside its band and clear of the actions',
      (tester) async {
        final pointers = List.filled(4, 0);
        await _pumpProbe(
          tester,
          pointers,
          width: 360,
          textScaler: const TextScaler.linear(2),
        );

        for (var tab = 0; tab < 4; tab++) {
          if (tab > 0) await _tapTab(tester, _tabIcons[tab]);
          final (search, more) = _expectActionRow(tester);
          final expanded = _expectExpandedTitle(tester, _labels[tab]);
          expect(
            expanded.overlaps(search) || expanded.overlaps(more),
            isFalse,
            reason: '${_labels[tab]} expanded title overlaps the action row',
          );

          await tester.drag(
            find.byKey(ValueKey('probe-scroll-$tab')),
            const Offset(0, -160),
          );
          await tester.pumpAndSettle();
          final collapsed = _expectCollapsedTitle(tester, _labels[tab]);
          expect(
            collapsed.overlaps(search) || collapsed.overlaps(more),
            isFalse,
            reason: '${_labels[tab]} collapsed title overlaps the actions',
          );
          expect(
            collapsed.right,
            lessThanOrEqualTo(search.left - _buttonGap + 0.01),
            reason: '${_labels[tab]} collapsed title stays inside the buttons',
          );
          // Bring the auto-hidden bottom bar back before switching tabs.
          await _revealBottomBar(
            tester,
            find.byKey(ValueKey('probe-scroll-$tab')),
          );
          _expectCollapsedTitle(tester, _labels[tab]);
        }
      },
    );
  });

  group('MainPage rolling header', () {
    late Directory dataDir;
    late String originalDataPath;

    const visibleSections = {'history', 'comicSource', 'webdavLibrary'};
    const favoriteLayoutKeys = [
      'favoriteFolder',
      'favoriteExpandedFolders',
      'favoriteSidebarHidden',
    ];

    setUpAll(() async {
      dataDir = Directory.systemTemp.createTempSync('venera-rolling-header-');
      originalDataPath = App.dataPath;
      App.dataPath = dataDir.path;
      await appdata.init();
      await HistoryManager().init();
      await LocalFavoritesManager().init();
      await appdata.writeImplicitData();
    });

    tearDownAll(() async {
      LocalFavoritesManager().close();
      HistoryManager().close();
      App.dataPath = originalDataPath;
      try {
        dataDir.deleteSync(recursive: true);
      } on FileSystemException {
        // Best effort: the OS may still hold a handle in this process.
      }
    });

    setUp(() {
      appdata.settings['language'] = 'en-US';
      appdata.settings[kSystemStyleKey] = 'miuix';
      appdata.settings['holidayEffects'] = false;
      appdata.settings['dismissedHoliday'] = '';
      appdata.settings['searchSources'] = <String>[];
      appdata.settings['initialPage'] = 0;
      appdata.settings['webdav'] = null;
      appdata.settings['batteryOptimizationPrompted'] = true;
      appdata.settings['homeSections'] = [
        for (final section in kHomeSections)
          {'id': section.id, 'visible': visibleSections.contains(section.id)},
      ];
      for (final key in favoriteLayoutKeys) {
        appdata.implicitData.remove(key);
      }
      HistoryManager().clearHistory();
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
    });

    tearDown(() {
      for (final folder in LocalFavoritesManager().folderNames) {
        if (LocalFavoritesManager().existsFolder(folder)) {
          LocalFavoritesManager().deleteFolder(folder);
        }
      }
      appdata.settings['webdav'] = null;
    });

    testWidgets(
      'the four real tabs keep their own chrome below the shared rolling header',
      (tester) async {
        LocalFavoritesManager().createFolder('Reading');
        final entry = _history('rolling-1', 'First', 1735689600000);
        HistoryManager().addHistory(entry);
        await _cacheCover(tester, entry);

        // A short window so the home sections are scrollable for the drags.
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(_pageWidth, 480);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          _wrapMiuix(
            const Material(type: MaterialType.transparency, child: MainPage()),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        Future<void> settleFrames() async {
          for (var i = 0; i < 8; i++) {
            await tester.pump(const Duration(milliseconds: 80));
          }
        }

        // ---- Home: expanded header, history section below the title band.
        _expectActionRow(tester);
        expect(find.byTooltip('More'), findsOneWidget);
        _expectExpandedTitle(tester, 'Home');
        expect(find.byType(SliverAppbar), findsNothing);
        final homeScroll = find.byType(SmoothCustomScrollView).first;
        expect(
          tester.getRect(find.byKey(const Key('home-history-section'))).top,
          closeTo(_barHeight + _titleExtent, 0.01),
        );

        // Scroll up: the title collapses into the action row.
        await tester.drag(homeScroll, const Offset(0, -110));
        await tester.pumpAndSettle();
        final homePosition = _scrollableOf(tester, homeScroll).position;
        expect(homePosition.pixels, greaterThanOrEqualTo(_collapseDistance));
        _expectCollapsedTitle(tester, 'Home');

        // Scroll back to the top: the large title returns.
        await tester.drag(homeScroll, const Offset(0, 200));
        await tester.pumpAndSettle();
        expect(homePosition.pixels, 0);
        _expectExpandedTitle(tester, 'Home');

        // Leave Home collapsed for the tab-switch persistence check below.
        await tester.drag(homeScroll, const Offset(0, -110));
        await tester.pumpAndSettle();
        // Reveal the auto-hidden bottom bar; Home stays compact and keeps
        // the rest of its scroll offset.
        await _revealBottomBar(tester, homeScroll);
        final collapsedPixels = homePosition.pixels;
        expect(collapsedPixels, greaterThanOrEqualTo(_collapseDistance));
        _expectCollapsedTitle(tester, 'Home');

        // ---- Favorites: expanded header; filter chips and single More.
        await tester.tap(
          find.byIcon(Icons.local_activity_outlined).hitTestable(),
        );
        await settleFrames();
        _expectActionRow(tester);
        expect(find.byTooltip('More'), findsOneWidget);
        _expectExpandedTitle(tester, 'Favorites');
        final allChip = find.byKey(const ValueKey('miuix_favorites_chip_all'));
        expect(allChip, findsOneWidget);
        // The gradient band ends exactly above the pill row; its progressive
        // blur fades to zero there so it never covers or tints the pills.
        expect(
          tester.widget<MiuixGradientTopBar>(_topBar()).extent,
          closeTo(_barHeight + _titleExtent, 0.01),
        );
        expect(tester.getRect(_topBar()).bottom, closeTo(112, 0.01));
        expect(
          tester.getRect(allChip).top,
          greaterThanOrEqualTo(_barHeight + _titleExtent - 0.01),
          reason: 'favorite filter pills sit below the shared title band',
        );
        expect(find.byType(SliverAppbar), findsNothing);
        expect(find.byType(FavoritesPage), findsOneWidget);

        // ---- Explore: expanded header, its tab bar / empty state below it.
        await tester.tap(find.byIcon(Icons.explore_outlined).hitTestable());
        await settleFrames();
        _expectActionRow(tester);
        expect(find.byTooltip('More'), findsOneWidget);
        _expectExpandedTitle(tester, 'Explore');
        final exploreEmpty = find.ancestor(
          of: find.byType(NetworkError),
          matching: find.byType(AppGlassSurface),
        );
        expect(exploreEmpty, findsOneWidget);
        expect(
          tester.getTopLeft(exploreEmpty).dy,
          greaterThan(_barHeight + _titleExtent + 52),
        );

        // ---- Categories: expanded header, its tab bar / empty state below.
        await tester.tap(find.byIcon(Icons.category_outlined).hitTestable());
        await settleFrames();
        _expectActionRow(tester);
        expect(find.byTooltip('More'), findsOneWidget);
        _expectExpandedTitle(tester, 'Categories');
        expect(find.byType(NetworkError), findsOneWidget);
        expect(
          tester.getTopLeft(find.byType(NetworkError)).dy,
          greaterThanOrEqualTo(_barHeight + _titleExtent + 52 + 8),
        );

        // ---- Back Home: compact title + scroll offset are still preserved.
        await tester.tap(find.byIcon(Icons.home_outlined).hitTestable());
        await settleFrames();
        _expectCollapsedTitle(tester, 'Home');
        expect(
          tester.getRect(find.byKey(const Key('home-history-section'))).top,
          lessThan(_barHeight + _titleExtent),
          reason: 'home content stays scrolled under the pinned header',
        );
        expect(
          _scrollableOf(tester, homeScroll).position.pixels,
          collapsedPixels,
        );

        // Scrolling Home back to the top restores the expanded header.
        await tester.drag(homeScroll, const Offset(0, 200));
        await tester.pumpAndSettle();
        _expectExpandedTitle(tester, 'Home');

        // Flush Appdata's debounced settings write before the test ends.
        await tester.pump(const Duration(milliseconds: 50));
        expect(tester.takeException(), isNull);
      },
    );
  });

  _registerVisibilityTests();
}

/// Pumps a probe pane with a root capture boundary, a configurable extra
/// blurred-header extent and a caller-controlled ambient text style. The
/// ambient style mirrors Material's body style which `Text` merges underneath
/// its own style.
Future<({GlobalKey<NaviPaneState> paneKey, GlobalKey captureKey})>
_pumpCaptureProbe(
  WidgetTester tester, {
  required double extraExtent,
  double ambientLetterSpacing = 0.25,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(_pageWidth, 844);
  addTearDown(tester.view.reset);
  final navigator = GlobalKey<NavigatorState>();
  App.mainNavigatorKey = navigator;
  final paneKey = GlobalKey<NaviPaneState>();
  final captureKey = GlobalKey();
  final pointers = List<int>.filled(4, 0);
  await tester.pumpWidget(
    RepaintBoundary(
      key: captureKey,
      child: _wrapMiuix(
        Material(
          type: MaterialType.transparency,
          // Material installs its own body DefaultTextStyle, so the ambient
          // style override has to sit inside it to reach the header.
          child: DefaultTextStyle(
            style: TextStyle(
              fontFamily: 'Ahem',
              fontSize: 14,
              height: 1.43,
              letterSpacing: ambientLetterSpacing,
              color: const Color(0xFF000000),
            ),
            child: NaviPane(
              key: paneKey,
              navigatorKey: navigator,
              observer: NaviObserver(),
              paneItems: [
                for (var i = 0; i < 4; i++)
                  PaneItemEntry(
                    label: _labels[i],
                    icon: _tabIcons[i],
                    activeIcon: _tabIcons[i],
                  ),
              ],
              paneActions: [
                PaneActionEntry(
                  icon: Icons.search,
                  label: 'Search',
                  onTap: () {},
                ),
                PaneActionEntry(
                  icon: Icons.more_horiz_rounded,
                  label: 'Overflow',
                  miuixOverflow: true,
                  onTap: () {},
                ),
              ],
              miuixHeaderExtent: (page) => extraExtent,
              pageBuilder: (page) =>
                  _ProbePage(index: page, onPointer: (i) => pointers[i]++),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  return (paneKey: paneKey, captureKey: captureKey);
}

/// Paints the root capture boundary and returns the dark-ink pixels inside
/// [region] (in logical pixels), so tests assert what is actually rendered
/// instead of only where the finder reports a paragraph box.
Future<({int count, Rect? bounds})> _renderedInk(
  WidgetTester tester,
  GlobalKey captureKey,
  Rect region,
) async {
  final boundary =
      captureKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  late ui.Image image;
  late ByteData bytes;
  await tester.runAsync(() async {
    image = await boundary.toImage(pixelRatio: 1);
    bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  });
  final data = bytes.buffer.asUint8List();
  final width = image.width;
  final height = image.height;
  var count = 0;
  var minX = width, minY = height, maxX = -1, maxY = -1;
  for (var y = region.top.floor(); y < region.bottom.ceil(); y++) {
    if (y < 0 || y >= height) continue;
    for (var x = region.left.floor(); x < region.right.ceil(); x++) {
      if (x < 0 || x >= width) continue;
      final i = (y * width + x) * 4;
      final r = data[i], g = data[i + 1], b = data[i + 2], a = data[i + 3];
      if (a > 200 && r < 100 && g < 100 && b < 100) {
        count++;
        if (x < minX) minX = x;
        if (x > maxX) maxX = x;
        if (y < minY) minY = y;
        if (y > maxY) maxY = y;
      }
    }
  }
  image.dispose();
  return (
    count: count,
    bounds: count == 0
        ? null
        : Rect.fromLTRB(
            minX.toDouble(),
            minY.toDouble(),
            maxX + 1.0,
            maxY + 1.0,
          ),
  );
}

void _registerVisibilityTests() {
  testWidgets(
    'expanded title renders in full under Material ambient letter spacing',
    (tester) async {
      final handles = await _pumpCaptureProbe(
        tester,
        extraExtent: 0,
        ambientLetterSpacing: 6,
      );
      // Ahem advances 1em per glyph: 4 * 32 + 4 * 6 = 152dp. If the title box
      // were sized with a measurement that ignored the ambient letter spacing
      // it would be 128dp wide and ellipsize.
      final paragraph = tester.renderObject<RenderParagraph>(_title('Home'));
      expect(paragraph.didExceedMaxLines, isFalse);
      expect(paragraph.size.width, greaterThanOrEqualTo(152 - 0.5));
      expect(paragraph.text.style?.letterSpacing, 6);

      // Real painted pixels: dark glyphs exist inside the title band, spanning
      // the full 152dp string rather than being clipped, faded or blanked.
      final ink = await _renderedInk(
        tester,
        handles.captureKey,
        const Rect.fromLTRB(20, _barHeight + 1, 200, _barHeight + _titleExtent),
      );
      expect(ink.count, greaterThan(2000), reason: 'title glyphs are painted');
      expect(ink.bounds, isNotNull);
      // Four 32dp Ahem glyphs separated by 6dp gaps span 3 * 38 + 32 = 146dp
      // of actual ink (the trailing letter spacing adds no painted pixels).
      expect(ink.bounds!.width, greaterThanOrEqualTo(144));
      // The glyph ink starts at the 24dp gutter (plus the font's side
      // bearing).
      expect(ink.bounds!.left, inInclusiveRange(24, 30));
    },
  );

  testWidgets('shared gradient band shrinks continuously with collapse', (
    tester,
  ) async {
    const extra = 52.0;
    final handles = await _pumpCaptureProbe(tester, extraExtent: extra);
    double bandHeight() =>
        tester.getSize(find.byType(MiuixGradientTopBar)).height;
    double expected(double t) {
      // Pages with a floating pill row (extra > 0) stop the band exactly at
      // the foreground edge; Home keeps its fade overhang.
      final overhang = extra > 0 ? 0.0 : MiuixGradientBarDefaults.overhang;
      return _barHeight + _titleExtent * (1 - t) + overhang;
    }

    expect(bandHeight(), closeTo(expected(0), 0.01));
    // Expanded title ink sits in the title band.
    var ink = await _renderedInk(
      tester,
      handles.captureKey,
      const Rect.fromLTRB(20, _barHeight, 250, _barHeight + _titleExtent),
    );
    expect(ink.count, greaterThan(100));

    final scroll = find.byKey(const ValueKey('probe-scroll-0'));
    // Half-way through the collapse distance.
    await tester.drag(scroll, const Offset(0, -_collapseDistance / 2));
    await tester.pump();
    final collapse = handles.paneKey.currentState!
        .miuixHeaderCollapseFor(0)
        .value;
    expect(collapse, closeTo(0.5, 0.01));
    expect(bandHeight(), closeTo(expected(collapse), 0.01));

    // Collapsed: the band keeps the action row, the page's extra capsule
    // extent and the overhang, but no longer the title strip.
    await tester.drag(scroll, const Offset(0, -_collapseDistance));
    await tester.pump();
    expect(
      handles.paneKey.currentState!.miuixHeaderCollapseFor(0).value,
      closeTo(1, 0.001),
    );
    expect(bandHeight(), closeTo(expected(1), 0.01));
    final collapsed = tester.getRect(_title('Home'));
    expect(collapsed.center.dx, closeTo(_pageWidth / 2, 1.5));
    expect(collapsed.center.dy, closeTo(_barHeight / 2, 1.0));

    // Title ink is still painted in the action row between the buttons even
    // though the foreground window extends below the shrunken band.
    ink = await _renderedInk(
      tester,
      handles.captureKey,
      const Rect.fromLTRB(150, 0, 270, _barHeight),
    );
    expect(ink.count, greaterThan(50), reason: 'collapsed title is visible');
    expect(ink.bounds!.center.dx, closeTo(_pageWidth / 2, 4));

    // Scrolling back restores the full band and expanded title.
    await tester.drag(scroll, const Offset(0, 200));
    await tester.pump();
    expect(
      handles.paneKey.currentState!.miuixHeaderCollapseFor(0).value,
      closeTo(0, 0.001),
    );
    expect(bandHeight(), closeTo(expected(0), 0.01));
  });
}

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
