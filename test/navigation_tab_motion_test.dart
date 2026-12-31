import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart' as miuix;
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/components.dart';
import 'package:venera/components/liquid_glass/liquid_glass_quality_policy.dart';
import 'package:venera/components/liquid_glass/miuix_liquid_glass_surface.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/foundation/cache_manager.dart';
import 'package:venera/foundation/local.dart';
import 'package:venera/foundation/sqlite_connection.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/translations.dart';

/// Regression tests for the bottom navigation tab transition and for the
/// Miuix navigation chrome no longer capturing the whole page every frame.
///
/// Tab switches are opaque, full-width page slides: the outgoing page and the
/// incoming page travel one viewport width together inside a clipped viewport.
/// There is no fade, no shrink, and no gap between the two pages. Visited tabs
/// stay mounted so returning to them is instant and keeps their state.
///
/// The capture-backed `MiuixLayerBackdropCapture` repaints the entire page to
/// an image on every frame (including during scrolls and tab slides), which was
/// the main source of jank. The capsule now only blurs its own small area with
/// a regular `BackdropFilter`, so these tests also pin the static-widget
/// invariants that make scrolling cheap.

// Base slide duration is 300 ms with `Curves.easeOutCubic`
// (Cubic(0.215, 0.61, 0.355, 1.0)). 60 ms into a single-tab switch (t = 0.2)
// the eased progress is ~0.5077, so the incoming page is ~0.4924 pages to the
// right and the outgoing page is ~0.5077 pages to the left.
const double _incomingAt60ms = 0.4924;
const double _outgoingAt60ms = -0.5077;

Widget _buildApp({
  required bool miuixStyle,
  bool reduceMotion = false,
  bool rtl = false,
  Widget Function(int page)? pageBuilder,
}) {
  Widget page = NaviPane(
    paneItems: [
      PaneItemEntry(
        label: 'Home',
        icon: Icons.home_outlined,
        activeIcon: Icons.home,
      ),
      PaneItemEntry(
        label: 'Favorites',
        icon: Icons.favorite_outline,
        activeIcon: Icons.favorite,
      ),
      PaneItemEntry(
        label: 'Explore',
        icon: Icons.explore_outlined,
        activeIcon: Icons.explore,
      ),
      PaneItemEntry(
        label: 'Categories',
        icon: Icons.category_outlined,
        activeIcon: Icons.category,
      ),
    ],
    paneActions: const [],
    pageBuilder:
        pageBuilder ??
        (value) => ColoredBox(
          key: ValueKey('page-$value'),
          color: Colors.white,
          child: Center(child: Text('Page $value')),
        ),
    observer: NaviObserver(),
    navigatorKey: GlobalKey<NavigatorState>(),
  );
  if (rtl) {
    page = Directionality(textDirection: TextDirection.rtl, child: page);
  }
  return MaterialApp(
    theme: miuixStyle
        ? MiuixTheme.apply(
            ThemeData(
              colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
            ),
          )
        : ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue)),
    builder: (context, child) {
      Widget result = child!;
      if (miuixStyle) {
        result = miuix.MiuixTheme(
          data: miuix.MiuixThemeData(
            colors: miuix.miuixColorsFromSeed(
              seed: Theme.of(context).colorScheme.primary,
              dark: Theme.of(context).brightness == Brightness.dark,
            ),
            textStyles: miuix.defaultTextStyles(),
            brightness: Theme.of(context).brightness,
          ),
          child: result,
        );
      }
      if (reduceMotion) {
        result = MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: result,
        );
      }
      return result;
    },
    home: page,
  );
}

Future<void> _pumpPane(
  WidgetTester tester, {
  required bool miuixStyle,
  Size size = const Size(400, 800),
  bool reduceMotion = false,
  bool rtl = false,
  Widget Function(int page)? pageBuilder,
}) async {
  appdata.settings[kSystemStyleKey] = miuixStyle ? 'miuix' : 'material';
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    _buildApp(
      miuixStyle: miuixStyle,
      reduceMotion: reduceMotion,
      rtl: rtl,
      pageBuilder: pageBuilder,
    ),
  );
  await tester.pumpAndSettle();
}

Finder _inCapsuleBar(IconData icon) {
  return find.descendant(
    of: find.byType(miuix.MiuixGlassNavigationBar),
    matching: find.byIcon(icon),
  );
}

/// Horizontal slide fraction of the transition wrapping [page].
double _slideDxOf(WidgetTester tester, Finder page) {
  final translation = tester.widget<FractionalTranslation>(_slideOf(page));
  expect(translation.translation.dy, 0.0);
  return translation.translation.dx;
}

/// The page-switch translation wrapper (the nav bar's own press indicators
/// also use [FractionalTranslation], so match the transition's key).
Finder _slideOf(Finder page) {
  return find.ancestor(
    of: page,
    matching: find.byWidgetPredicate(
      (widget) =>
          widget is FractionalTranslation &&
          widget.key is ValueKey<String> &&
          (widget.key! as ValueKey<String>).value.startsWith('nav-page-slide-'),
    ),
  );
}

/// Rail translation of the layer for tab [index], whether or not it is onstage.
double _railDxOf(WidgetTester tester, int index) {
  final slide = tester.widget<FractionalTranslation>(
    find.byKey(ValueKey<String>('nav-page-slide-$index'), skipOffstage: false),
  );
  expect(slide.translation.dy, 0.0);
  return slide.translation.dx;
}

/// The whole-page slide must not fade either page: every layer is opaque and
/// only the horizontal translation changes. Route-level transitions live
/// outside the page layers and are intentionally not inspected here.
void _expectNoFadeInsidePageLayer(WidgetTester tester, int index) {
  final layer = find.byKey(
    ValueKey<String>('nav-page-layer-$index'),
    skipOffstage: false,
  );
  expect(layer, findsOneWidget);
  expect(
    find.descendant(of: layer, matching: find.byType(FadeTransition)),
    findsNothing,
  );
  expect(
    find.descendant(of: layer, matching: find.byType(AnimatedOpacity)),
    findsNothing,
  );
  expect(
    find.descendant(of: layer, matching: find.byType(Opacity)),
    findsNothing,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory temporary;

  setUpAll(() async {
    temporary = Directory.systemTemp.createTempSync('nav-tab-motion-');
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
    appdata.settings[kSystemStyleKey] = 'material';
    appdata.settings['deviceSpecificSettings'] = <String, dynamic>{};
    appdata.settings['comicSpecificSettings'] = <String, dynamic>{};
  });

  tearDown(() {
    appdata.settings[kSystemStyleKey] = 'material';
  });

  testWidgets(
    'Miuix tabs slide the full page width without fading; capsule blurs without capturing the page',
    (tester) async {
      await _pumpPane(tester, miuixStyle: true);

      // No render-to-image capture anywhere in the Miuix navigation chrome.
      expect(find.byType(miuix.MiuixLayerBackdropCapture), findsNothing);
      final bar = tester.widget<miuix.MiuixGlassNavigationBar>(
        find.byType(miuix.MiuixGlassNavigationBar),
      );
      expect(bar.backdrop, isNull);

      // Exactly two lightweight BackdropFilters: the existing top gradient bar
      // and the small capsule surface. The capsule is the shared liquid glass
      // widget (which falls back to one frosted BackdropFilter when custom
      // shaders are unavailable, as in the test renderer).
      expect(find.byType(BackdropFilter), findsNWidgets(2));
      final capsuleGlass = tester.widget<MiuixLiquidGlassSurface>(
        find.byKey(const ValueKey('miuix-nav-capsule-blur')),
      );
      expect(capsuleGlass.role, LiquidGlassRole.bottomBar);
      expect(find.text('Page 0'), findsOneWidget);

      // Only the initial tab is built at startup; the other tabs stay unmounted
      // until first visited.
      expect(find.text('Page 1', skipOffstage: false), findsNothing);
      expect(find.text('Page 2', skipOffstage: false), findsNothing);
      expect(find.text('Page 3', skipOffstage: false), findsNothing);

      // Forward: 0 -> 1. Incoming enters from the right, outgoing exits left.
      await tester.tap(_inCapsuleBar(Icons.favorite_outline));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));

      expect(find.byType(miuix.MiuixLayerBackdropCapture), findsNothing);
      expect(find.byType(BackdropFilter), findsNWidgets(2));
      expect(find.text('Page 1'), findsOneWidget);
      expect(find.text('Page 0'), findsOneWidget);
      final inForward = _slideDxOf(tester, find.text('Page 1'));
      final outForward = _slideDxOf(tester, find.text('Page 0'));
      // Whole-page travel: at 60 ms of 300 ms easeOutCubic the pages have
      // already covered ~51% of the viewport, exactly one page apart.
      expect(inForward, closeTo(_incomingAt60ms, 0.01));
      expect(outForward, closeTo(_outgoingAt60ms, 0.01));
      expect(inForward - outForward, closeTo(1.0, 0.0001));

      // Both pages are opaque and full-size; they tile the viewport with no
      // gap, no overlap and no fade.
      _expectNoFadeInsidePageLayer(tester, 0);
      _expectNoFadeInsidePageLayer(tester, 1);
      final outRect = tester.getRect(find.byKey(const ValueKey('page-0')));
      final inRect = tester.getRect(find.byKey(const ValueKey('page-1')));
      expect(outRect.size, const Size(400, 800));
      expect(inRect.size, const Size(400, 800));
      expect(inRect.left, closeTo(outRect.right, 0.01));
      expect(inRect.left, closeTo(400 * inForward, 0.05));
      expect(outRect.left, lessThan(0));
      expect(inRect.right, greaterThan(400));
      // The visible viewport [0, 400] is fully covered by the two pages.
      expect(outRect.left, lessThanOrEqualTo(0));
      expect(inRect.right, greaterThanOrEqualTo(400));

      await tester.pumpAndSettle();
      expect(find.text('Page 1'), findsOneWidget);
      expect(find.text('Page 0'), findsNothing);
      // Visited pages stay mounted (offstage) instead of being destroyed.
      expect(find.text('Page 0', skipOffstage: false), findsOneWidget);
      expect(_slideDxOf(tester, find.text('Page 1')), 0.0);
      expect(
        tester.getRect(find.byKey(const ValueKey('page-1'))),
        const Rect.fromLTWH(0, 0, 400, 800),
      );

      // Backward: 1 -> 0. Incoming enters from the left, outgoing exits right.
      await tester.tap(_inCapsuleBar(Icons.home_outlined));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));

      expect(find.text('Page 0'), findsOneWidget);
      expect(find.text('Page 1'), findsOneWidget);
      expect(find.text('Page 0', skipOffstage: false), findsOneWidget);
      final inBackward = _slideDxOf(tester, find.text('Page 0'));
      final outBackward = _slideDxOf(tester, find.text('Page 1'));
      expect(inBackward, closeTo(-_incomingAt60ms, 0.01));
      expect(outBackward, closeTo(-_outgoingAt60ms, 0.01));
      expect(outBackward - inBackward, closeTo(1.0, 0.0001));
      _expectNoFadeInsidePageLayer(tester, 0);
      _expectNoFadeInsidePageLayer(tester, 1);

      final backInRect = tester.getRect(find.byKey(const ValueKey('page-0')));
      final backOutRect = tester.getRect(find.byKey(const ValueKey('page-1')));
      expect(backInRect.right, closeTo(backOutRect.left, 0.01));
      expect(backInRect.left, lessThan(0));
      expect(backOutRect.right, greaterThan(400));

      await tester.pumpAndSettle();
      expect(find.text('Page 0'), findsOneWidget);
      expect(find.text('Page 1'), findsNothing);
      expect(find.text('Page 1', skipOffstage: false), findsOneWidget);
      expect(_slideDxOf(tester, find.text('Page 0')), 0.0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'rapid Miuix tab switches retarget without jumps, duplicates or exceptions',
    (tester) async {
      await _pumpPane(tester, miuixStyle: true);

      // 0 -> 1, then 1 -> 2 before the first slide has finished.
      await tester.tap(_inCapsuleBar(Icons.favorite_outline));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(_railDxOf(tester, 1), closeTo(_incomingAt60ms, 0.01));
      expect(_railDxOf(tester, 0), closeTo(_outgoingAt60ms, 0.01));
      expect(find.text('Page 1'), findsOneWidget);

      await tester.tap(_inCapsuleBar(Icons.explore_outlined));
      await tester.pump();
      // Retarget frame: the rail continues from its current position, so the
      // pages do not jump when the new target is picked up.
      expect(tester.takeException(), isNull);
      expect(_railDxOf(tester, 1), closeTo(_incomingAt60ms, 0.01));
      expect(_railDxOf(tester, 0), closeTo(_outgoingAt60ms, 0.01));
      // The new page is staged one slot further along the same rail.
      expect(_railDxOf(tester, 2), closeTo(2 + _outgoingAt60ms, 0.01));

      await tester.pump(const Duration(milliseconds: 120));
      expect(tester.takeException(), isNull);
      final dx2 = _railDxOf(tester, 2);
      // Page 2 is now entering from the right while page 1 exits left.
      expect(dx2, inExclusiveRange(0.0, 1.0));
      expect(_railDxOf(tester, 1), closeTo(dx2 - 1.0, 0.0001));
      // Page 0 has already left the viewport and is offstage but still mounted.
      expect(_railDxOf(tester, 0), lessThan(-1.0));
      expect(find.text('Page 0'), findsNothing);
      expect(find.text('Page 0', skipOffstage: false), findsOneWidget);
      expect(find.text('Page 1'), findsOneWidget);
      expect(find.text('Page 2'), findsOneWidget);

      // Exactly one layer per visited tab; no duplicate subtree for a tab.
      for (var i = 0; i <= 2; i++) {
        expect(
          find.byKey(
            ValueKey<String>('nav-page-slide-$i'),
            skipOffstage: false,
          ),
          findsOneWidget,
          reason: 'tab $i must have exactly one slide layer',
        );
        expect(
          find.text('Page $i', skipOffstage: false),
          findsOneWidget,
          reason: 'tab $i must be mounted exactly once',
        );
      }
      // The two visible pages tile the viewport with no gap.
      final rect1 = tester.getRect(find.byKey(const ValueKey('page-1')));
      final rect2 = tester.getRect(find.byKey(const ValueKey('page-2')));
      expect(rect1.right, closeTo(rect2.left, 0.01));
      expect(rect1.left, lessThan(0));
      expect(rect2.right, greaterThan(400));
      expect(find.byType(miuix.MiuixLayerBackdropCapture), findsNothing);
      expect(find.byType(BackdropFilter), findsNWidgets(2));

      await tester.pumpAndSettle();
      expect(find.text('Page 2'), findsOneWidget);
      expect(find.text('Page 0'), findsNothing);
      expect(find.text('Page 1'), findsNothing);
      expect(find.text('Page 0', skipOffstage: false), findsOneWidget);
      expect(find.text('Page 1', skipOffstage: false), findsOneWidget);
      expect(find.text('Page 3', skipOffstage: false), findsNothing);
      expect(_railDxOf(tester, 2), 0.0);

      // 2 -> 3.
      await tester.tap(_inCapsuleBar(Icons.category_outlined));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(_railDxOf(tester, 3), closeTo(_incomingAt60ms, 0.01));
      expect(_railDxOf(tester, 2), closeTo(_outgoingAt60ms, 0.01));
      expect(find.text('Page 3'), findsOneWidget);
      expect(find.text('Page 2'), findsOneWidget);
      expect(find.text('Page 0', skipOffstage: false), findsOneWidget);
      expect(find.text('Page 1', skipOffstage: false), findsOneWidget);

      await tester.pumpAndSettle();
      expect(find.text('Page 3'), findsOneWidget);
      expect(find.text('Page 2'), findsNothing);
      expect(find.text('Page 2', skipOffstage: false), findsOneWidget);
      expect(_railDxOf(tester, 3), 0.0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'switching back to the tab that is sliding out reverses smoothly',
    (tester) async {
      await _pumpPane(tester, miuixStyle: true);

      // 0 -> 1.
      await tester.tap(_inCapsuleBar(Icons.favorite_outline));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(_railDxOf(tester, 1), closeTo(_incomingAt60ms, 0.01));
      expect(find.text('Page 1'), findsOneWidget);

      // 1 -> 0 while page 0 is still on its way out to the left. The target is
      // the page already on the rail, so the same instance reverses direction.
      await tester.tap(_inCapsuleBar(Icons.home_outlined));
      await tester.pump();
      expect(_railDxOf(tester, 0), closeTo(_outgoingAt60ms, 0.01));
      expect(_railDxOf(tester, 1), closeTo(_incomingAt60ms, 0.01));

      await tester.pump(const Duration(milliseconds: 40));
      expect(tester.takeException(), isNull);
      // Short reverse leg: ~0.5077 pages left to travel at 300 ms per page,
      // clamped to the 0.7 minimum scale -> 210 ms. At 40 ms (t = 0.1905) the
      // eased progress is ~0.4883 from the current offset, leaving page 0 at
      // ~-0.250 and page 1 at ~+0.750.
      final dx0 = _railDxOf(tester, 0);
      final dx1 = _railDxOf(tester, 1);
      expect(dx0, closeTo(-0.250, 0.01));
      expect(dx1, closeTo(0.750, 0.01));
      expect(dx1 - dx0, closeTo(1.0, 0.0001));
      // Page 1 now exits to the right, having reversed in place.
      expect(dx1, greaterThan(_incomingAt60ms));

      // Each tab exists exactly once while it re-enters/exits; no faded ghost.
      expect(find.text('Page 0', skipOffstage: false), findsOneWidget);
      expect(find.text('Page 1', skipOffstage: false), findsOneWidget);
      expect(find.text('Page 0'), findsOneWidget);
      expect(find.text('Page 1'), findsOneWidget);
      _expectNoFadeInsidePageLayer(tester, 0);
      _expectNoFadeInsidePageLayer(tester, 1);
      final rect0 = tester.getRect(find.byKey(const ValueKey('page-0')));
      final rect1 = tester.getRect(find.byKey(const ValueKey('page-1')));
      expect(rect1.left, closeTo(rect0.right, 0.01));

      await tester.pumpAndSettle();
      expect(find.text('Page 0'), findsOneWidget);
      expect(find.text('Page 1'), findsNothing);
      expect(find.text('Page 1', skipOffstage: false), findsOneWidget);
      expect(_railDxOf(tester, 0), 0.0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'MaterialDesign mode slides even when consecutive pages share a runtime type',
    (tester) async {
      await _pumpPane(
        tester,
        miuixStyle: false,
        // StatelessWidget without an explicit key: each tab must still get its
        // own persistent subtree instead of swapping content in place.
        pageBuilder: (value) => _PlainPage(label: 'Plain $value'),
      );
      expect(find.text('Plain 0'), findsOneWidget);
      expect(find.text('Plain 1', skipOffstage: false), findsNothing);

      // The side rail stays mounted off-screen for the fold animation, so
      // target the visible bottom-bar instance.
      await tester.tap(find.byIcon(Icons.favorite_outline).hitTestable());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(find.text('Plain 1'), findsOneWidget);
      expect(find.text('Plain 0'), findsOneWidget);
      expect(
        _slideDxOf(tester, find.text('Plain 1')),
        closeTo(_incomingAt60ms, 0.01),
      );
      expect(
        _slideDxOf(tester, find.text('Plain 0')),
        closeTo(_outgoingAt60ms, 0.01),
      );
      _expectNoFadeInsidePageLayer(tester, 0);
      _expectNoFadeInsidePageLayer(tester, 1);

      await tester.pumpAndSettle();
      expect(find.text('Plain 1'), findsOneWidget);
      expect(find.text('Plain 0'), findsNothing);
      expect(find.text('Plain 0', skipOffstage: false), findsOneWidget);
      expect(_slideDxOf(tester, find.text('Plain 1')), 0.0);

      await tester.tap(find.byIcon(Icons.home_outlined).hitTestable());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(
        _slideDxOf(tester, find.text('Plain 0')),
        closeTo(-_incomingAt60ms, 0.01),
      );
      expect(
        _slideDxOf(tester, find.text('Plain 1')),
        closeTo(-_outgoingAt60ms, 0.01),
      );
      expect(find.text('Plain 0', skipOffstage: false), findsOneWidget);
      expect(find.text('Plain 1', skipOffstage: false), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('Plain 0'), findsOneWidget);
      expect(find.text('Plain 1'), findsNothing);
      expect(find.text('Plain 1', skipOffstage: false), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('RTL mirrors the full-width horizontal slide direction', (
    tester,
  ) async {
    await _pumpPane(tester, miuixStyle: true, rtl: true);

    await tester.tap(_inCapsuleBar(Icons.favorite_outline));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    // In RTL a later tab enters from the left and the old page exits right.
    expect(
      _slideDxOf(tester, find.text('Page 1')),
      closeTo(-_incomingAt60ms, 0.01),
    );
    expect(
      _slideDxOf(tester, find.text('Page 0')),
      closeTo(-_outgoingAt60ms, 0.01),
    );
    final rtlOut = tester.getRect(find.byKey(const ValueKey('page-0')));
    final rtlIn = tester.getRect(find.byKey(const ValueKey('page-1')));
    expect(rtlIn.size, const Size(400, 800));
    expect(rtlOut.size, const Size(400, 800));
    expect(rtlIn.right, closeTo(rtlOut.left, 0.01));
    expect(rtlIn.left, lessThan(0));
    expect(rtlOut.right, greaterThan(400));

    await tester.pumpAndSettle();
    expect(find.text('Page 1'), findsOneWidget);
    expect(find.text('Page 0'), findsNothing);
    expect(_slideDxOf(tester, find.text('Page 1')), 0.0);

    // Backward 1 -> 0 in RTL: page 0 enters from the right, page 1 exits left.
    await tester.tap(_inCapsuleBar(Icons.home_outlined));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(
      _slideDxOf(tester, find.text('Page 0')),
      closeTo(_incomingAt60ms, 0.01),
    );
    expect(
      _slideDxOf(tester, find.text('Page 1')),
      closeTo(_outgoingAt60ms, 0.01),
    );
    final rtlBackIn = tester.getRect(find.byKey(const ValueKey('page-0')));
    final rtlBackOut = tester.getRect(find.byKey(const ValueKey('page-1')));
    expect(rtlBackIn.left, closeTo(rtlBackOut.right, 0.01));
    expect(find.text('Page 0', skipOffstage: false), findsOneWidget);
    expect(find.text('Page 1', skipOffstage: false), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.text('Page 0'), findsOneWidget);
    expect(find.text('Page 1'), findsNothing);
    expect(_slideDxOf(tester, find.text('Page 0')), 0.0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'reduced motion swaps tabs instantly without the horizontal slide',
    (tester) async {
      await _pumpPane(tester, miuixStyle: true, reduceMotion: true);

      await tester.tap(_inCapsuleBar(Icons.favorite_outline));
      // A single frame is enough: the new page is already centered and the old
      // page is offstage, with no slide wrapper built at all.
      await tester.pump();
      expect(find.text('Page 1'), findsOneWidget);
      expect(find.text('Page 0'), findsNothing);
      expect(find.text('Page 0', skipOffstage: false), findsOneWidget);
      expect(
        tester.getRect(find.byKey(const ValueKey('page-1'))),
        const Rect.fromLTWH(0, 0, 400, 800),
      );
      expect(
        find.byKey(const ValueKey('nav-page-slide-1'), skipOffstage: false),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('nav-page-slide-0'), skipOffstage: false),
        findsNothing,
      );

      await tester.tap(_inCapsuleBar(Icons.home_outlined));
      await tester.pump();
      expect(find.text('Page 0'), findsOneWidget);
      expect(find.text('Page 1'), findsNothing);
      expect(
        find.byKey(const ValueKey('nav-page-slide-0'), skipOffstage: false),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('nav-page-slide-1'), skipOffstage: false),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
    },
  );

  testWidgets('wide Miuix layout keeps the side rail and slides whole pages', (
    tester,
  ) async {
    await _pumpPane(tester, miuixStyle: true, size: const Size(1024, 768));

    // On wide layouts the bottom capsule is replaced by the side rail.
    expect(find.byKey(const ValueKey('miuix-nav-capsule-blur')), findsNothing);
    expect(find.byType(miuix.MiuixLayerBackdropCapture), findsNothing);
    expect(find.text('Page 0'), findsOneWidget);

    // Wide layouts fold to the icon rail (value 2), so select the tab by
    // its icon in the side rail.
    await tester.tap(find.byIcon(Icons.favorite_outline).hitTestable());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.text('Page 1'), findsOneWidget);
    expect(
      _slideDxOf(tester, find.text('Page 1')),
      closeTo(_incomingAt60ms, 0.01),
    );
    expect(
      _slideDxOf(tester, find.text('Page 0')),
      closeTo(_outgoingAt60ms, 0.01),
    );
    final wideOut = tester.getRect(find.byKey(const ValueKey('page-0')));
    final wideIn = tester.getRect(find.byKey(const ValueKey('page-1')));
    expect(wideOut.width, wideIn.width);
    expect(wideOut.height, 768);
    expect(wideIn.left, closeTo(wideOut.right, 0.01));
    expect(wideOut.left, lessThan(0));

    await tester.pumpAndSettle();
    expect(find.text('Page 1'), findsOneWidget);
    expect(find.text('Page 0'), findsNothing);
    expect(find.text('Page 0', skipOffstage: false), findsOneWidget);
    expect(_slideDxOf(tester, find.text('Page 1')), 0.0);
    expect(tester.takeException(), isNull);
  });
}

class _PlainPage extends StatelessWidget {
  const _PlainPage({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.white,
      child: Center(child: Text(label)),
    );
  }
}
