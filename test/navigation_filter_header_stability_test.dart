import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart' as miuix;
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/components.dart';
import 'package:venera/components/miuix_gradient_bar.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/translations.dart';

/// Regression tests for requirement 3: switching a capsule filter inside a
/// Navi page (Explore / Categories / Favorites) must not rewind the rolling
/// header. A freshly shown filter tab at its top used to emit a passive
/// `ScrollMetricsNotification(pixels: 0)` which dragged the shared collapse
/// value from 1 back to 0, animating the title downwards on every switch.
const _labels = ['Home', 'Favorites', 'Explore', 'Categories'];
const _tabIcons = [
  Icons.home_outlined,
  Icons.local_activity_outlined,
  Icons.explore_outlined,
  Icons.category_outlined,
];
const _barHeight = MiuixGradientBarDefaults.barHeight;
const _titleExtent = MiuixRollingHeaderDefaults.titleExtent;
const _collapseDistance = MiuixRollingHeaderDefaults.collapseDistance;
const _overhang = MiuixGradientBarDefaults.overhang;
const _filterTabCount = 3;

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
            dark: Theme.of(context).brightness == Brightness.dark,
          ),
          textStyles: miuix.defaultTextStyles(),
          brightness: Theme.of(context).brightness,
        ),
        child: child!,
      );
    },
    home: home,
  );
}

double _headerHeight(WidgetTester tester) =>
    tester.getSize(find.byType(MiuixGradientTopBar)).height;

double _expectedHeaderHeight(double collapse) =>
    _barHeight + _titleExtent * (1 - collapse) + _overhang;

double _collapseOf(GlobalKey<NaviPaneState> paneKey) =>
    paneKey.currentState!.miuixHeaderCollapseFor(0).value;

Finder _list(int tab) => find.byKey(ValueKey('filter-list-$tab'));

Finder _chip(int index) => find.byKey(ValueKey('filter-chip-$index'));

ScrollPosition _positionOf(WidgetTester tester, Finder scrollable) {
  return tester
      .state<ScrollableState>(
        find.descendant(of: scrollable, matching: find.byType(Scrollable)),
      )
      .position;
}

Future<GlobalKey<NaviPaneState>> _pumpFilterPane(
  WidgetTester tester, {
  bool keepAlive = false,
  List<double> initialOffsets = const [0, 0, 0],
  ScrollPhysics? physics,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 844);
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
          paneActions: const [],
          miuixHeaderExtent: (page) => 0,
          pageBuilder: (page) => _FilterProbePage(
            keepAlive: keepAlive,
            initialOffsets: initialOffsets,
            physics: physics,
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  expect(_collapseOf(paneKey), 0, reason: 'a fresh page starts expanded');
  return paneKey;
}

Future<void> _collapseCurrentTab(
  WidgetTester tester,
  GlobalKey<NaviPaneState> paneKey, {
  int tab = 0,
}) async {
  await tester.drag(_list(tab), const Offset(0, -300));
  await tester.pump();
  expect(
    _collapseOf(paneKey),
    closeTo(1, 0.001),
    reason: 'scrolling past the collapse distance fully collapses',
  );
  expect(_headerHeight(tester), closeTo(_expectedHeaderHeight(1), 0.01));
  await tester.pumpAndSettle();
}

Future<void> _switchFilter(WidgetTester tester, int index) async {
  await tester.tap(_chip(index));
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await AppTranslation.init();
  });

  tearDownAll(() {
    App.mainNavigatorKey = null;
    appdata.settings[kSystemStyleKey] = 'material';
  });

  group('filter capsule switching keeps the rolling header stable', () {
    for (final keepAlive in [false, true]) {
      testWidgets(
        'collapsed header stays put on every frame of a filter switch '
        '(keepAlive: $keepAlive)',
        (tester) async {
          final paneKey = await _pumpFilterPane(tester, keepAlive: keepAlive);
          await _collapseCurrentTab(tester, paneKey);
          final collapsedHeight = _expectedHeaderHeight(1);

          // Switch filters through the capsule (TabBarView.animateTo). The new
          // tab is built lazily at offset 0 during the horizontal animation.
          await _switchFilter(tester, 1);
          for (var frame = 0; frame < 26; frame++) {
            await tester.pump(const Duration(milliseconds: 16));
            expect(
              _collapseOf(paneKey),
              closeTo(1, 0.0001),
              reason: 'header must not rewind on animation frame $frame',
            );
            expect(
              _headerHeight(tester),
              closeTo(collapsedHeight, 0.01),
              reason: 'header must not grow downwards on frame $frame',
            );
          }
          await tester.pumpAndSettle();

          expect(_collapseOf(paneKey), closeTo(1, 0.0001));
          expect(
            _positionOf(tester, _list(1)).pixels,
            0,
            reason: 'the new tab really is resting at its top',
          );

          // Continuing to pull the new tab down restores the large title
          // smoothly while the list stays clamped at its top.
          final pullDown = await tester.startGesture(
            tester.getCenter(_list(1)),
          );
          // The touch slop only starts the drag; it does not scroll yet.
          await pullDown.moveBy(const Offset(0, 20));
          await tester.pump();
          expect(
            _collapseOf(paneKey),
            closeTo(1, 0.0001),
            reason: 'starting the pull must not rewind the header by itself',
          );
          await pullDown.moveBy(const Offset(0, 12));
          await tester.pump();
          final partial = 1 - 12 / _collapseDistance;
          expect(_collapseOf(paneKey), closeTo(partial, 0.01));
          expect(
            _headerHeight(tester),
            closeTo(_expectedHeaderHeight(partial), 0.01),
          );
          expect(partial, inExclusiveRange(0, 1));

          await pullDown.moveBy(const Offset(0, _collapseDistance));
          await tester.pump();
          expect(_collapseOf(paneKey), closeTo(0, 0.001));
          expect(
            _headerHeight(tester),
            closeTo(_expectedHeaderHeight(0), 0.01),
          );
          expect(_positionOf(tester, _list(1)).pixels, 0);

          await pullDown.up();
          await tester.pumpAndSettle();
          expect(_collapseOf(paneKey), closeTo(0, 0.001));
        },
      );
    }

    testWidgets('a tab restored part-way down reflects its offset', (
      tester,
    ) async {
      // Tab 1 comes back with a saved offset of half the collapse distance.
      final paneKey = await _pumpFilterPane(
        tester,
        initialOffsets: const [0, 28, 0],
      );

      await _switchFilter(tester, 1);
      await tester.pumpAndSettle();

      final expected = 28 / _collapseDistance;
      expect(expected, closeTo(0.5, 0.0001));
      expect(_collapseOf(paneKey), closeTo(expected, 0.005));
      expect(
        _headerHeight(tester),
        closeTo(_expectedHeaderHeight(expected), 0.01),
      );
      expect(_positionOf(tester, _list(1)).pixels, 28);
    });

    testWidgets('a tab restored past the collapse distance is collapsed', (
      tester,
    ) async {
      final paneKey = await _pumpFilterPane(
        tester,
        initialOffsets: const [0, 80, 0],
      );

      await _switchFilter(tester, 1);
      await tester.pumpAndSettle();

      expect(_collapseOf(paneKey), closeTo(1, 0.001));
      expect(_headerHeight(tester), closeTo(_expectedHeaderHeight(1), 0.01));
    });

    testWidgets('switching back to a fresh top tab keeps the current progress '
        'and pulling down restores it', (tester) async {
      final paneKey = await _pumpFilterPane(
        tester,
        initialOffsets: const [0, 28, 0],
      );
      await _switchFilter(tester, 1);
      await tester.pumpAndSettle();
      final partial = 28 / _collapseDistance;
      expect(_collapseOf(paneKey), closeTo(partial, 0.005));

      // Tab 0 is rebuilt at its top (keepAlive is off). It must not rewind
      // the half-collapsed header back down to fully expanded.
      await _switchFilter(tester, 0);
      await tester.pump();
      expect(_collapseOf(paneKey), closeTo(partial, 0.005));
      for (var frame = 0; frame < 22; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(_collapseOf(paneKey), closeTo(partial, 0.005));
      }
      await tester.pumpAndSettle();
      expect(_collapseOf(paneKey), closeTo(partial, 0.005));

      // Pulling down the remaining distance finishes the restore.
      final pull = await tester.startGesture(tester.getCenter(_list(0)));
      await pull.moveBy(const Offset(0, 20)); // touch slop: starts the drag
      await pull.moveBy(const Offset(0, 28)); // real pull-down distance
      await tester.pump();
      expect(_collapseOf(paneKey), closeTo(0, 0.01));
      await pull.up();
      await tester.pumpAndSettle();
    });

    testWidgets('switching filters mid-animation never rewinds the header', (
      tester,
    ) async {
      final paneKey = await _pumpFilterPane(tester, keepAlive: true);
      await _collapseCurrentTab(tester, paneKey);

      await _switchFilter(tester, 1);
      await tester.pump(const Duration(milliseconds: 48));
      expect(_collapseOf(paneKey), closeTo(1, 0.0001));

      // Re-target the capsule while the first horizontal slide is still
      // running: the second new tab is built too.
      await tester.tap(_chip(2));
      for (var frame = 0; frame < 30; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(_collapseOf(paneKey), closeTo(1, 0.0001));
        expect(_headerHeight(tester), closeTo(_expectedHeaderHeight(1), 0.01));
      }
      await tester.pumpAndSettle();
      expect(_collapseOf(paneKey), closeTo(1, 0.0001));
      expect(_positionOf(tester, _list(2)).pixels, 0);
    });

    testWidgets('a new top tab never expands the title while scrolling up', (
      tester,
    ) async {
      final paneKey = await _pumpFilterPane(tester, keepAlive: false);
      await _collapseCurrentTab(tester, paneKey);

      await _switchFilter(tester, 1);
      await tester.pumpAndSettle();
      expect(_collapseOf(paneKey), closeTo(1, 0.0001));

      // Pulling down a little starts to reveal the large title.
      final gesture = await tester.startGesture(tester.getCenter(_list(1)));
      await gesture.moveBy(const Offset(0, 20));
      await tester.pump();
      expect(
        _collapseOf(paneKey),
        closeTo(1, 0.0001),
        reason: 'the touch slop only starts the drag',
      );
      await gesture.moveBy(const Offset(0, 20));
      await tester.pump();
      final partial = 1 - 20 / _collapseDistance;
      expect(_collapseOf(paneKey), closeTo(partial, 0.01));

      // Scrolling the content back up must re-collapse the title smoothly
      // and never expand it further down.
      await gesture.moveBy(const Offset(0, -20));
      await tester.pump();
      expect(_collapseOf(paneKey), closeTo(1, 0.01));

      await gesture.moveBy(const Offset(0, -100));
      await tester.pump();
      expect(_collapseOf(paneKey), closeTo(1, 0.01));
      expect(_headerHeight(tester), closeTo(_expectedHeaderHeight(1), 0.01));
      expect(_positionOf(tester, _list(1)).pixels, closeTo(120, 0.01));

      await gesture.up();
      await tester.pumpAndSettle();
      expect(_collapseOf(paneKey), closeTo(1, 0.01));
    });

    testWidgets('bouncing physics: one pull-down restores the title fully', (
      tester,
    ) async {
      final paneKey = await _pumpFilterPane(
        tester,
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
      );
      await _collapseCurrentTab(tester, paneKey);

      await _switchFilter(tester, 1);
      await tester.pumpAndSettle();
      expect(_collapseOf(paneKey), closeTo(1, 0.0001));

      final gesture = await tester.startGesture(tester.getCenter(_list(1)));
      await gesture.moveBy(const Offset(0, 20));
      await tester.pump();
      expect(
        _collapseOf(paneKey),
        closeTo(1, 0.0001),
        reason: 'the touch slop only starts the drag',
      );
      // Bouncing physics resists the list offset at the top, but the header
      // follows the raw finger pull so a single drag can restore it.
      await gesture.moveBy(const Offset(0, 20));
      await tester.pump();
      final easedIn = 3.5 / 3;
      expect(_positionOf(tester, _list(1)).pixels, closeTo(-easedIn, 0.001));
      final partial = 1 - 20 / _collapseDistance;
      expect(_collapseOf(paneKey), closeTo(partial, 0.01));
      expect(
        _headerHeight(tester),
        closeTo(_expectedHeaderHeight(partial), 0.01),
      );
      expect(_positionOf(tester, _list(1)).pixels, lessThan(0));

      // Continuing the same gesture restores the title fully in one pull.
      await gesture.moveBy(const Offset(0, 40));
      await tester.pump();
      expect(_collapseOf(paneKey), closeTo(0, 0.001));
      expect(_headerHeight(tester), closeTo(_expectedHeaderHeight(0), 0.01));

      await gesture.up();
      await tester.pumpAndSettle();
      expect(_positionOf(tester, _list(1)).pixels, 0);
      // The spring back to the top must not collapse the title again.
      expect(_collapseOf(paneKey), closeTo(0, 0.001));
      expect(_headerHeight(tester), closeTo(_expectedHeaderHeight(0), 0.01));
      expect(tester.takeException(), isNull);
    });
  });
}

/// A minimal Explore/Categories-like page: a capsule row above a horizontal
/// [TabBarView] whose filter tabs own vertical lists wrapped in the shared
/// rolling header listener.
class _FilterProbePage extends StatefulWidget {
  const _FilterProbePage({
    required this.keepAlive,
    required this.initialOffsets,
    this.physics,
  });

  final bool keepAlive;
  final List<double> initialOffsets;
  final ScrollPhysics? physics;

  @override
  State<_FilterProbePage> createState() => _FilterProbePageState();
}

class _FilterProbePageState extends State<_FilterProbePage>
    with SingleTickerProviderStateMixin {
  late final TabController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TabController(length: _filterTabCount, vsync: this);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: Padding(
        // Keep the capsule row clear of the shared top bar.
        padding: const EdgeInsets.only(top: 110),
        child: Column(
          children: [
            SizedBox(
              height: 44,
              child: Row(
                children: [
                  for (var i = 0; i < _filterTabCount; i++)
                    Expanded(
                      child: TextButton(
                        key: ValueKey('filter-chip-$i'),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(0, 40),
                          padding: EdgeInsets.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () => _controller.animateTo(i),
                        child: Text(
                          'Filter $i',
                          maxLines: 1,
                          overflow: TextOverflow.clip,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                controller: _controller,
                children: [
                  for (var i = 0; i < _filterTabCount; i++)
                    _FilterList(
                      tabIndex: i,
                      keepAlive: widget.keepAlive,
                      initialOffset: widget.initialOffsets[i],
                      physics: widget.physics,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterList extends StatefulWidget {
  const _FilterList({
    required this.tabIndex,
    required this.keepAlive,
    required this.initialOffset,
    this.physics,
  });

  final int tabIndex;
  final bool keepAlive;
  final double initialOffset;
  final ScrollPhysics? physics;

  @override
  State<_FilterList> createState() => _FilterListState();
}

class _FilterListState extends State<_FilterList>
    with AutomaticKeepAliveClientMixin {
  late final ScrollController _controller = ScrollController(
    initialScrollOffset: widget.initialOffset,
  );

  @override
  bool get wantKeepAlive => widget.keepAlive;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return MiuixRollingHeaderScrollListener(
      child: ListView.builder(
        key: ValueKey('filter-list-${widget.tabIndex}'),
        controller: _controller,
        physics: widget.physics ?? const AlwaysScrollableScrollPhysics(),
        itemExtent: 72,
        itemCount: 40,
        itemBuilder: (context, i) => Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.only(left: 16),
            child: Text('Filter tab ${widget.tabIndex} row $i'),
          ),
        ),
      ),
    );
  }
}
