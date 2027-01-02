import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart' as miuix;
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/components.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/foundation/cache_manager.dart';
import 'package:venera/foundation/local.dart';
import 'package:venera/foundation/sqlite_connection.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/translations.dart';

/// Behaviour of the floating Miuix bottom capsule while pages scroll:
///  * it rests at its usual place and only slides down after the scroll has
///    accumulated past a tiny threshold in one direction, so sub-threshold
///    scrolls and tiny reversals never flicker it;
///  * hiding (220 ms) and revealing (180 ms) follow `Curves.easeOutCubic` and
///    only move the capsule's paint transform: layout height, the page's
///    bottom inset and the bottom safe area never change;
///  * once more than half-way out the capsule stops intercepting pointers and
///    is excluded from semantics, and the page behind it receives the tap;
///  * only vertical page scrolling drives it, including vertical lists nested
///    under a horizontal `TabBarView`; horizontal `TabBarView` swipes and
///    horizontal chip rows are ignored, as are overscroll and edge rebounds;
///  * switching the main tab (including a direct [NaviPaneState.updatePage])
///    brings the capsule back to its resting place, and reduced motion snaps
///    instead of animating.

const double _pageWidth = 400.0;
const double _pageHeight = 800.0;
const double _capsuleHeight = 64.0;
const double _capsuleBottomGap = 12.0;
const double _capsuleOvershoot = 16.0;
const double _capsuleTravel =
    _capsuleHeight + _capsuleBottomGap + _capsuleOvershoot;
const double _restingTop = _pageHeight - _capsuleBottomGap - _capsuleHeight;
const double _contentBottomInset = 76.0;

const _motionKey = ValueKey('miuix-nav-capsule-motion');
const _ignoreKey = ValueKey('miuix-nav-capsule-ignore');
const _semanticsKey = ValueKey('miuix-nav-capsule-semantics');

/// Progress of the reveal curve at [t] (0..1); the hide curve is the mirrored
/// `easeOutCubic` applied to a 0..1 hide progress.
double _easeOutCubic(double t) => Curves.easeOutCubic.transform(t);

class _TapLog {
  final Map<int, int> _counts = <int, int>{};

  void hit(int page) => _counts[page] = (_counts[page] ?? 0) + 1;

  int of(int page) => _counts[page] ?? 0;
}

Widget _buildApp({required _TapLog log, required bool reduceMotion}) {
  final pane = NaviPane(
    paneItems: [
      PaneItemEntry(
        label: 'Home',
        icon: Icons.home_outlined,
        activeIcon: Icons.home,
      ),
      PaneItemEntry(
        label: 'Saved',
        icon: Icons.favorite_outline,
        activeIcon: Icons.favorite,
      ),
      PaneItemEntry(
        label: 'Explore',
        icon: Icons.explore_outlined,
        activeIcon: Icons.explore,
      ),
      PaneItemEntry(
        label: 'Types',
        icon: Icons.category_outlined,
        activeIcon: Icons.category,
      ),
    ],
    paneActions: const [],
    pageBuilder: (index) => index == 1 || index == 3
        ? _NestedTabsProbePage(index: index, filterPager: true)
        : _NavProbePage(index: index, log: log),
    observer: NaviObserver(),
    navigatorKey: GlobalKey<NavigatorState>(),
  );
  return MaterialApp(
    theme: MiuixTheme.apply(
      ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue)),
    ),
    builder: (context, child) {
      return miuix.MiuixTheme(
        data: miuix.MiuixThemeData(
          colors: miuix.miuixColorsFromSeed(
            seed: Theme.of(context).colorScheme.primary,
            dark: Theme.of(context).brightness == Brightness.dark,
          ),
          textStyles: miuix.defaultTextStyles(),
          brightness: Theme.of(context).brightness,
        ),
        child: MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(disableAnimations: reduceMotion),
          child: child!,
        ),
      );
    },
    home: pane,
  );
}

Future<void> _pumpPane(
  WidgetTester tester,
  _TapLog log, {
  bool reduceMotion = false,
}) async {
  appdata.settings[kSystemStyleKey] = 'miuix';
  tester.view.physicalSize = const Size(_pageWidth, _pageHeight);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_buildApp(log: log, reduceMotion: reduceMotion));
  await tester.pump();
  await tester.pumpAndSettle();
}

Finder _list(int page) => find.byKey(ValueKey('nav-list-$page'));
Finder _nestedList(int page, String tab) =>
    find.byKey(ValueKey('nested-list-$page-$tab'));
Finder _horizontalList(int page) =>
    find.byKey(ValueKey('nav-horizontal-$page'));

Finder _barIcon(IconData icon) => find.descendant(
  of: find.byType(miuix.MiuixGlassNavigationBar),
  matching: find.byIcon(icon),
);

double _barDy(WidgetTester tester) {
  final transform = tester.widget<Transform>(find.byKey(_motionKey));
  return transform.transform.getTranslation().y;
}

double _barTop(WidgetTester tester) =>
    tester.getTopLeft(find.byType(miuix.MiuixGlassNavigationBar)).dy;

bool _barIgnoresPointer(WidgetTester tester) =>
    tester.widget<IgnorePointer>(find.byKey(_ignoreKey)).ignoring;

bool _barExcludesSemantics(WidgetTester tester) =>
    tester.widget<ExcludeSemantics>(find.byKey(_semanticsKey)).excluding;

double _bottomInset(WidgetTester tester) =>
    MediaQuery.of(tester.element(_list(0))).padding.bottom;

/// Scrolls [scrollable] down by [distance] (finger up). The probe lists have
/// no competing tap recognizer, so the vertical drag recognizer wins the
/// gesture arena at pointer down and every dragged pixel is delivered.
Future<void> _scrollDown(
  WidgetTester tester,
  Finder scrollable,
  double distance,
) async {
  await tester.drag(scrollable, Offset(0, -distance));
}

/// Scrolls [scrollable] up (finger down) by [distance].
Future<void> _scrollUp(
  WidgetTester tester,
  Finder scrollable,
  double distance,
) async {
  await tester.drag(scrollable, Offset(0, distance));
}

Future<void> _hide(WidgetTester tester, {int page = 0}) async {
  await _scrollDown(tester, _list(page), 120);
  await tester.pump();
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory temporary;

  setUpAll(() async {
    temporary = Directory.systemTemp.createTempSync('nav-bottom-scroll-');
    App.dataPath = temporary.path;
    App.cachePath = '${temporary.path}/cache';
    LocalManager().path = '${temporary.path}/comics';
    await AppTranslation.init();
    await CacheManager().ready;
  });

  tearDownAll(() async {
    await appdata.saveData(false);
    DatabaseGateway.instance.closeManaged('${App.dataPath}/cache.db');
    CacheManager.instance = null;
    await temporary.delete(recursive: true);
  });

  setUp(() {
    appdata.settings['language'] = 'en-US';
    appdata.settings['theme_mode'] = 'light';
    appdata.settings['color'] = 'blue';
    appdata.settings[kSystemStyleKey] = 'miuix';
    appdata.settings['deviceSpecificSettings'] = <String, dynamic>{};
    appdata.settings['comicSpecificSettings'] = <String, dynamic>{};
  });

  tearDown(() {
    appdata.settings[kSystemStyleKey] = 'material';
  });

  testWidgets('rests at its usual place and hides on forward scroll', (
    tester,
  ) async {
    final log = _TapLog();
    await _pumpPane(tester, log);
    expect(_barTop(tester), closeTo(_restingTop, 0.01));
    expect(_barDy(tester), 0.0);
    expect(_barIgnoresPointer(tester), isFalse);
    expect(_barExcludesSemantics(tester), isFalse);
    expect(_bottomInset(tester), _contentBottomInset);

    // Matches Explore's refresh FAB: any forward page scroll hides it at once.
    await _scrollDown(tester, _list(0), 100);
    await tester.pump();
    await tester.pumpAndSettle();
    expect(_barDy(tester), closeTo(_capsuleTravel, 0.01));
    expect(_barTop(tester), closeTo(_restingTop + _capsuleTravel, 0.01));
    expect(_barIgnoresPointer(tester), isTrue);
    expect(_barExcludesSemantics(tester), isTrue);

    // Scrolling back up less than 50px keeps it hidden.
    await _scrollUp(tester, _list(0), 40);
    await tester.pumpAndSettle();
    expect(_barDy(tester), closeTo(_capsuleTravel, 0.01));
    expect(_barIgnoresPointer(tester), isTrue);
  });

  testWidgets('reveals after 50px upward travel like the Explore FAB', (
    tester,
  ) async {
    final log = _TapLog();
    await _pumpPane(tester, log);
    await _scrollDown(tester, _list(0), 100);
    await tester.pumpAndSettle();
    expect(_barDy(tester), closeTo(_capsuleTravel, 0.01));

    // 40px up is still below the 50px reveal threshold.
    await _scrollUp(tester, _list(0), 40);
    await tester.pumpAndSettle();
    expect(_barDy(tester), closeTo(_capsuleTravel, 0.01));
    expect(_barIgnoresPointer(tester), isTrue);

    // 20 more px up crosses 50px and reveals it again.
    await _scrollUp(tester, _list(0), 20);
    await tester.pump();
    await tester.pumpAndSettle();
    expect(_barDy(tester), 0.0);
    expect(_barTop(tester), closeTo(_restingTop, 0.01));
    expect(_barIgnoresPointer(tester), isFalse);
    expect(_barExcludesSemantics(tester), isFalse);
  });

  testWidgets(
    'hide (220 ms) and reveal (180 ms) follow easeOutCubic without touching layout',
    (tester) async {
      final log = _TapLog();
      await _pumpPane(tester, log);
      final listRect = tester.getRect(_list(0));
      final ignoreRect = tester.getRect(find.byKey(_ignoreKey));
      expect(ignoreRect.top, closeTo(_restingTop, 0.01));
      expect(ignoreRect.height, _capsuleHeight);

      await _scrollDown(tester, _list(0), 100);
      // Start frame of the hide animation: still at rest.
      await tester.pump();
      expect(_barDy(tester), closeTo(0, 0.01));
      expect(_barIgnoresPointer(tester), isFalse);

      // 60 ms: Curves.easeOutCubic at 60 / 220 is ~0.6372.
      await tester.pump(const Duration(milliseconds: 60));
      var progress = _easeOutCubic(60 / 220);
      expect(progress, closeTo(0.6372, 0.0005));
      expect(progress, greaterThan(0.5));
      expect(_barDy(tester), closeTo(progress * _capsuleTravel, 0.05));
      expect(
        _barTop(tester),
        closeTo(_restingTop + progress * _capsuleTravel, 0.05),
      );
      expect(_barIgnoresPointer(tester), isTrue);
      expect(_barExcludesSemantics(tester), isTrue);

      // 120 ms: further along the same ease-out hide curve.
      await tester.pump(const Duration(milliseconds: 60));
      final midProgress = _easeOutCubic(120 / 220);
      expect(midProgress, greaterThan(progress));
      progress = midProgress;
      expect(_barDy(tester), closeTo(progress * _capsuleTravel, 0.05));

      // 160 ms: nearly settled, never overshooting.
      await tester.pump(const Duration(milliseconds: 40));
      final lateProgress = _easeOutCubic(160 / 220);
      expect(lateProgress, greaterThan(progress));
      expect(lateProgress, lessThanOrEqualTo(1.0));
      progress = lateProgress;
      expect(_barDy(tester), closeTo(progress * _capsuleTravel, 0.05));

      await tester.pumpAndSettle();
      expect(_barDy(tester), closeTo(_capsuleTravel, 0.01));
      expect(_barTop(tester), closeTo(_restingTop + _capsuleTravel, 0.01));
      // The capsule is completely below the viewport once hidden.
      expect(_barTop(tester), greaterThan(_pageHeight));
      expect(_barIgnoresPointer(tester), isTrue);
      expect(_barExcludesSemantics(tester), isTrue);

      // Layout, page inset and bottom safe area are untouched by the motion.
      expect(tester.getRect(_list(0)), listRect);
      expect(tester.getRect(find.byKey(_ignoreKey)), ignoreRect);
      expect(_bottomInset(tester), _contentBottomInset);

      // Reveal: show duration is 180 ms (60px up crosses the 50px threshold).
      await _scrollUp(tester, _list(0), 60);
      await tester.pump();
      expect(_barDy(tester), closeTo(_capsuleTravel, 0.01));
      expect(_barIgnoresPointer(tester), isTrue);

      // 60 ms: progress = 1 - Curves.easeOutCubic(60 / 180) ~= 0.2773.
      await tester.pump(const Duration(milliseconds: 60));
      progress = 1 - _easeOutCubic(60 / 180);
      expect(progress, closeTo(0.2773, 0.0005));
      expect(_barDy(tester), closeTo(progress * _capsuleTravel, 0.05));
      expect(
        _barTop(tester),
        closeTo(_restingTop + progress * _capsuleTravel, 0.05),
      );
      expect(_barIgnoresPointer(tester), isFalse);
      expect(_barExcludesSemantics(tester), isFalse);

      // 100 ms: further along the same ease-out reveal curve.
      await tester.pump(const Duration(milliseconds: 40));
      final lateShowProgress = 1 - _easeOutCubic(100 / 180);
      expect(lateShowProgress, lessThan(progress));
      expect(lateShowProgress, greaterThanOrEqualTo(0.0));
      progress = lateShowProgress;
      expect(_barDy(tester), closeTo(progress * _capsuleTravel, 0.05));

      await tester.pumpAndSettle();
      expect(_barDy(tester), 0.0);
      expect(_barTop(tester), closeTo(_restingTop, 0.01));
      expect(_barIgnoresPointer(tester), isFalse);
      expect(_barExcludesSemantics(tester), isFalse);
      expect(tester.getRect(_list(0)), listRect);
    },
  );

  testWidgets(
    'a mostly hidden capsule stops intercepting pointers and exposing semantics',
    (tester) async {
      final log = _TapLog();
      final semantics = tester.ensureSemantics();
      await _pumpPane(tester, log);
      // The capsule exposes its item labels ("Saved" is only rendered by
      // the capsule on this probe page, whose own header title is "Home").
      expect(find.semantics.byLabel(RegExp('Saved')), findsWidgets);

      // While resting, the capsule covers the page button at (100, 770), so
      // the tap never reaches the page behind it.
      await tester.tapAt(const Offset(100, 770));
      await tester.pump();
      expect(log.of(0), 0);

      await _scrollDown(tester, _list(0), 100);
      await tester.pump();
      // 30 ms into hiding: still below half of the hide progress.
      await tester.pump(const Duration(milliseconds: 30));
      expect(_easeOutCubic(30 / 220), lessThanOrEqualTo(0.5));
      expect(_barIgnoresPointer(tester), isFalse);
      expect(_barExcludesSemantics(tester), isFalse);

      // 60 ms (~0.6372): past half, pointer and semantics are released while
      // the translated capsule still covers y = 790 on screen.
      await tester.pump(const Duration(milliseconds: 30));
      final progress = _easeOutCubic(60 / 220);
      final top = _restingTop + progress * _capsuleTravel;
      expect(top, lessThan(790));
      expect(top + _capsuleHeight, greaterThanOrEqualTo(790));
      expect(_barIgnoresPointer(tester), isTrue);
      expect(_barExcludesSemantics(tester), isTrue);
      expect(
        find.semantics.byLabel(RegExp('Saved')),
        findsNothing,
        reason: 'the hidden capsule must be removed from the semantics tree',
      );
      await tester.tapAt(const Offset(100, 790));
      await tester.pump();
      expect(
        log.of(0),
        1,
        reason: 'the released capsule must pass taps through',
      );
      // The tap went to the page, not to a capsule item: nothing reset it.
      await tester.pumpAndSettle();
      expect(_barTop(tester), greaterThan(_pageHeight));
      expect(_barIgnoresPointer(tester), isTrue);

      // Once fully out of view, the same resting point reaches the page.
      await tester.tapAt(const Offset(100, 770));
      await tester.pump();
      expect(log.of(0), 2);
      expect(_barDy(tester), closeTo(_capsuleTravel, 0.01));
      semantics.dispose();
    },
  );

  testWidgets(
    'horizontal TabBarView swipes, chip rows and nested vertical lists never move it',
    (tester) async {
      final log = _TapLog();
      await _pumpPane(tester, log);

      // Horizontal chip row on page 0 scrolls, yet the capsule stays put.
      final chipPosition = tester
          .state<ScrollableState>(
            find.descendant(
              of: _horizontalList(0),
              matching: find.byType(Scrollable),
            ),
          )
          .position;
      await tester.drag(_horizontalList(0), const Offset(-200, 0));
      await tester.pumpAndSettle();
      expect(chipPosition.pixels, greaterThan(100));
      expect(_barDy(tester), 0.0);
      expect(_barIgnoresPointer(tester), isFalse);

      // Switch to the page whose vertical lists live inside a TabBarView.
      await tester.tap(_barIcon(Icons.favorite_outline));
      await tester.pump();
      await tester.pumpAndSettle();
      expect(_nestedList(1, 'a'), findsOneWidget);
      expect(_barDy(tester), 0.0);

      // A horizontal swipe on the nested list pages the TabBarView instead.
      await tester.drag(_nestedList(1, 'a'), const Offset(-260, 0));
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(_nestedList(1, 'b')).dx,
        closeTo(0, 0.5),
        reason: 'the horizontal swipe must have switched TabBarView pages',
      );
      expect(_barDy(tester), 0.0);
      expect(_barIgnoresPointer(tester), isFalse);

      // Vertical scrolling of a nested list (depth > 0) must not move the
      // main capsule; only the page's outermost vertical scroll may hide it.
      await _scrollDown(tester, _nestedList(1, 'b'), 120);
      await tester.pump();
      await tester.pumpAndSettle();
      expect(_barDy(tester), 0.0);
      expect(_barIgnoresPointer(tester), isFalse);
    },
  );

  testWidgets('overscroll and edge rebounds never toggle the capsule', (
    tester,
  ) async {
    final log = _TapLog();
    await _pumpPane(tester, log);

    // Clamping overscroll at the top: the list reports overscroll, not a
    // scroll update; the capsule must stay visible.
    await tester.drag(_list(0), const Offset(0, 80));
    await tester.pumpAndSettle();
    expect(_barDy(tester), 0.0);
    expect(_barIgnoresPointer(tester), isFalse);

    // Drag far past the bottom edge: scrolls to the end and hides.
    await tester.drag(_list(0), const Offset(0, -5000));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(_barDy(tester), closeTo(_capsuleTravel, 0.01));
    expect(_barIgnoresPointer(tester), isTrue);

    // Additional downward drag at the bottom edge is just overscroll.
    await tester.drag(_list(0), const Offset(0, -120));
    await tester.pumpAndSettle();
    expect(_barDy(tester), closeTo(_capsuleTravel, 0.01));
    expect(_barIgnoresPointer(tester), isTrue);

    // Real upward scrolling from the edge reveals it.
    await _scrollUp(tester, _list(0), 80);
    await tester.pump();
    await tester.pumpAndSettle();
    expect(_barDy(tester), 0.0);
    expect(_barIgnoresPointer(tester), isFalse);
  });

  testWidgets(
    'switching the main tab resets the capsule to visible, including direct updatePage calls',
    (tester) async {
      final log = _TapLog();
      await _pumpPane(tester, log);
      await _hide(tester);
      expect(_barDy(tester), closeTo(_capsuleTravel, 0.01));
      expect(_barIgnoresPointer(tester), isTrue);

      // A navigation that bypassed the capsule (e.g. deep link or back).
      tester.state<NaviPaneState>(find.byType(NaviPane)).updatePage(1);
      await tester.pump();
      expect(_barDy(tester), closeTo(_capsuleTravel, 0.01));
      // 60 ms into the 180 ms reveal.
      await tester.pump(const Duration(milliseconds: 60));
      final progress = 1 - _easeOutCubic(60 / 180);
      expect(_barDy(tester), closeTo(progress * _capsuleTravel, 0.05));
      expect(_barIgnoresPointer(tester), isFalse);
      expect(_barExcludesSemantics(tester), isFalse);
      await tester.pumpAndSettle();
      expect(_barDy(tester), 0.0);
      expect(_barTop(tester), closeTo(_restingTop, 0.01));
      expect(_nestedList(1, 'a'), findsOneWidget);

      // Switching tabs with the capsule itself keeps it resting visible.
      await tester.tap(_barIcon(Icons.explore_outlined));
      await tester.pump();
      await tester.pumpAndSettle();
      expect(_barDy(tester), 0.0);
      expect(_barIgnoresPointer(tester), isFalse);
      expect(_list(2), findsOneWidget);
    },
  );

  testWidgets(
    'horizontal content swipe switches the bottom tab and lifts a hidden capsule',
    (tester) async {
      final log = _TapLog();
      await _pumpPane(tester, log);
      await _hide(tester);
      expect(_barDy(tester), closeTo(_capsuleTravel, 0.01));
      expect(_barIgnoresPointer(tester), isTrue);

      final gesture = await tester.startGesture(tester.getCenter(_list(0)));
      await gesture.moveBy(const Offset(-30, 0));
      await tester.pump();
      // Once the swipe is recognised the capsule begins lifting back in.
      await tester.pump(const Duration(milliseconds: 90));
      expect(_barDy(tester), lessThan(_capsuleTravel));
      expect(_barIgnoresPointer(tester), isFalse);

      await gesture.moveBy(const Offset(-150, 0));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      expect(_nestedList(1, 'a'), findsOneWidget);
      expect(_barDy(tester), 0.0);
      expect(_barIgnoresPointer(tester), isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'filter pager swipe keeps the capsule visible without switching main tab',
    (tester) async {
      final log = _TapLog();
      await _pumpPane(tester, log);
      await tester.tap(_barIcon(Icons.category_outlined));
      await tester.pumpAndSettle();
      expect(_nestedList(3, 'a'), findsOneWidget);
      expect(_barDy(tester), 0.0);

      // A nested vertical list inside the horizontal filter pager cannot hide
      // the main capsule.
      await _scrollDown(tester, _nestedList(3, 'a'), 120);
      await tester.pump();
      await tester.pumpAndSettle();
      expect(_barDy(tester), 0.0);
      expect(_barIgnoresPointer(tester), isFalse);

      await tester.drag(_nestedList(3, 'a'), const Offset(-260, 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));
      expect(_barDy(tester), lessThan(_capsuleTravel));
      await tester.pumpAndSettle();

      expect(_barDy(tester), 0.0);
      expect(_barIgnoresPointer(tester), isFalse);
      expect(tester.state<NaviPaneState>(find.byType(NaviPane)).currentPage, 3);
      expect(_nestedList(3, 'b'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'filter pager edge swipe continues into the adjacent main pages without wrapping',
    (tester) async {
      final log = _TapLog();
      await _pumpPane(tester, log);
      final pane = tester.state<NaviPaneState>(find.byType(NaviPane));

      // Favorites (page 1), first filter page: swiping right continues back
      // to Home instead of bouncing on the first folder chip.
      await tester.tap(_barIcon(Icons.favorite_outline));
      await tester.pumpAndSettle();
      expect(_nestedList(1, 'a'), findsOneWidget);
      await tester.drag(_nestedList(1, 'a'), const Offset(260, 0));
      await tester.pumpAndSettle();
      expect(pane.currentPage, 0);
      expect(_list(0), findsOneWidget);

      // Swiping inside the pager still moves only the filter capsule until
      // the pager reaches its last page...
      await tester.tap(_barIcon(Icons.favorite_outline));
      await tester.pumpAndSettle();
      expect(_nestedList(1, 'a'), findsOneWidget);
      await tester.drag(_nestedList(1, 'a'), const Offset(-260, 0));
      await tester.pumpAndSettle();
      expect(pane.currentPage, 1);
      expect(
        tester.getTopLeft(_nestedList(1, 'b')).dx,
        closeTo(0, 0.5),
      );

      // ...then continuing left at the last page switches to Explore.
      await tester.drag(_nestedList(1, 'b'), const Offset(-260, 0));
      await tester.pumpAndSettle();
      expect(pane.currentPage, 2);
      expect(_list(2), findsOneWidget);

      // Categories is the last main page: swiping left at its last category
      // must not loop back to Home.
      await tester.tap(_barIcon(Icons.category_outlined));
      await tester.pumpAndSettle();
      expect(_nestedList(3, 'a'), findsOneWidget);
      await tester.drag(_nestedList(3, 'a'), const Offset(-260, 0));
      await tester.pumpAndSettle();
      expect(pane.currentPage, 3);
      expect(_nestedList(3, 'b'), findsOneWidget);
      await tester.drag(_nestedList(3, 'b'), const Offset(-260, 0));
      await tester.pumpAndSettle();
      expect(
        pane.currentPage,
        3,
        reason: 'Categories must not loop around to Home',
      );
      expect(_nestedList(3, 'b'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'horizontal page drag follows the finger and springs back below threshold',
    (tester) async {
      final log = _TapLog();
      await _pumpPane(tester, log);

      final gesture = await tester.startGesture(tester.getCenter(_list(0)));
      await gesture.moveBy(
        const Offset(-40, 0),
        timeStamp: const Duration(milliseconds: 200),
      );
      await tester.pump();

      final source = tester.widget<FractionalTranslation>(
        find.byKey(const ValueKey('nav-page-slide-0')),
      );
      final target = tester.widget<FractionalTranslation>(
        find.byKey(const ValueKey('nav-page-slide-1')),
      );
      expect(source.translation.dx, closeTo(-0.1, 0.01));
      expect(target.translation.dx, closeTo(0.9, 0.01));

      await gesture.up();
      await tester.pumpAndSettle();
      expect(_list(0), findsOneWidget);
      expect(find.byKey(const ValueKey('nav-page-slide-1')), findsNothing);
      expect(
        tester
            .widget<FractionalTranslation>(
              find.byKey(const ValueKey('nav-page-slide-0')),
            )
            .translation
            .dx,
        0.0,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('reduced motion snaps the capsule without animating', (
    tester,
  ) async {
    final log = _TapLog();
    await _pumpPane(tester, log, reduceMotion: true);

    await _scrollDown(tester, _list(0), 100);
    await tester.pump();
    expect(_barDy(tester), closeTo(_capsuleTravel, 0.01));
    expect(_barIgnoresPointer(tester), isTrue);
    expect(_barExcludesSemantics(tester), isTrue);

    await _scrollUp(tester, _list(0), 80);
    await tester.pump();
    expect(_barDy(tester), 0.0);
    expect(_barIgnoresPointer(tester), isFalse);
    expect(_barExcludesSemantics(tester), isFalse);
  });
}

class _NavProbePage extends StatelessWidget {
  const _NavProbePage({required this.index, required this.log});

  final int index;
  final _TapLog log;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: Column(
            children: [
              Expanded(
                child: ListView.builder(
                  key: ValueKey('nav-list-$index'),
                  itemExtent: 60,
                  itemCount: 40,
                  itemBuilder: (context, i) => Center(child: Text('row $i')),
                ),
              ),
              SizedBox(
                height: 90,
                child: ListView.builder(
                  key: ValueKey('nav-horizontal-$index'),
                  scrollDirection: Axis.horizontal,
                  itemExtent: 100,
                  itemCount: 30,
                  itemBuilder: (context, i) => Center(child: Text('chip $i')),
                ),
              ),
              // Keeps the horizontal list clear of the floating capsule so a
              // horizontal drag on it never starts on the capsule.
              const SizedBox(height: 120),
            ],
          ),
        ),
        // A page control that sits underneath the resting capsule.
        Positioned(
          left: 0,
          bottom: 0,
          child: GestureDetector(
            key: ValueKey('nav-page-$index-tap'),
            behavior: HitTestBehavior.opaque,
            onTap: () => log.hit(index),
            child: const SizedBox(width: 180, height: 128),
          ),
        ),
      ],
    );
  }
}

/// A page whose vertical lists live one viewport deep inside a horizontal
/// `TabBarView`, mirroring the browse pages' nested scrolling layout.
class _NestedTabsProbePage extends StatelessWidget {
  const _NestedTabsProbePage({required this.index, this.filterPager = false});

  final int index;
  final bool filterPager;

  @override
  Widget build(BuildContext context) {
    final tabs = TabBarView(
      children: [
        for (final tab in const ['a', 'b'])
          ListView.builder(
            key: ValueKey('nested-list-$index-$tab'),
            itemExtent: 60,
            itemCount: 40,
            itemBuilder: (context, i) => Center(child: Text('nested $tab $i')),
          ),
      ],
    );
    return DefaultTabController(
      length: 2,
      child: filterPager ? MiuixFilterPager(child: tabs) : tabs,
    );
  }
}
