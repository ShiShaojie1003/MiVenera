import 'dart:io';

import 'package:flutter/foundation.dart';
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

/// Frame-by-frame sampling tests for the whole-page tab slide:
///  * single leg: duration, `Curves.easeOutCubic` progress, full-width tiling,
///    no fade, `RepaintBoundary` around each page, clean settle;
///  * rapid taps: retargeting mid-flight keeps every page's offset continuous,
///    keeps the pages tiled exactly one page apart, never duplicates a page,
///    and converges to the last tapped tab;
///  * reduced motion: switching `disableAnimations` on finishes the slide at
///    once, while it is on new taps swap instantly, and turning it back off
///    restores the slide.

const double _pageWidth = 400.0;
const double _incomingAt60ms = 0.4924;
const double _outgoingAt60ms = -0.5077;

Widget _buildApp({
  required ValueListenable<bool> reduceMotion,
  required Widget Function(int page) pageBuilder,
}) {
  final page = NaviPane(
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
    pageBuilder: pageBuilder,
    observer: NaviObserver(),
    navigatorKey: GlobalKey<NavigatorState>(),
  );
  return MaterialApp(
    theme: MiuixTheme.apply(
      ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue)),
    ),
    builder: (context, child) {
      return ValueListenableBuilder<bool>(
        valueListenable: reduceMotion,
        builder: (context, disable, _) {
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
              data: MediaQuery.of(context).copyWith(disableAnimations: disable),
              child: child!,
            ),
          );
        },
      );
    },
    home: page,
  );
}

Future<void> _pumpPane(
  WidgetTester tester, {
  required ValueListenable<bool> reduceMotion,
}) async {
  appdata.settings[kSystemStyleKey] = 'miuix';
  tester.view.physicalSize = const Size(_pageWidth, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    _buildApp(
      reduceMotion: reduceMotion,
      pageBuilder: (value) => ColoredBox(
        key: ValueKey('page-$value'),
        color: Colors.white,
        child: Center(child: Text('Page $value')),
      ),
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

double _railDxOf(WidgetTester tester, int index) {
  final slide = tester.widget<FractionalTranslation>(
    find.byKey(ValueKey<String>('nav-page-slide-$index'), skipOffstage: false),
  );
  expect(slide.translation.dy, 0.0);
  return slide.translation.dx;
}

bool _hasSlide(int index) {
  return find
      .byKey(ValueKey<String>('nav-page-slide-$index'), skipOffstage: false)
      .evaluate()
      .isNotEmpty;
}

Finder _page(int index) => find.byKey(ValueKey('page-$index'));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory temporary;

  setUpAll(() async {
    temporary = Directory.systemTemp.createTempSync('nav-slide-');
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

  testWidgets(
    'one tab leg spans 300ms easeOutCubic across the full page width and settles cleanly',
    (tester) async {
      final reduceMotion = ValueNotifier<bool>(false);
      addTearDown(reduceMotion.dispose);
      await _pumpPane(tester, reduceMotion: reduceMotion);
      expect(find.byType(miuix.MiuixLayerBackdropCapture), findsNothing);
      expect(find.byType(BackdropFilter), findsNWidgets(2));

      await tester.tap(_inCapsuleBar(Icons.favorite_outline));
      // Start frame: the incoming page sits exactly one page to the right.
      await tester.pump();
      expect(_railDxOf(tester, 1), 1.0);
      expect(_railDxOf(tester, 0), 0.0);
      expect(find.byType(BackdropFilter), findsNWidgets(2));

      // 75 ms -> t = 0.25: eased progress 0.6003.
      await tester.pump(const Duration(milliseconds: 75));
      expect(_railDxOf(tester, 1), closeTo(0.3997, 0.01));
      expect(_railDxOf(tester, 0), closeTo(-0.6003, 0.01));
      final inRect = tester.getRect(_page(1));
      final outRect = tester.getRect(_page(0));
      expect(inRect.size, const Size(_pageWidth, 800));
      expect(outRect.size, const Size(_pageWidth, 800));
      // Opaque pages tile the viewport: incoming left edge touches outgoing
      // right edge, so there is never a blank or faded gap between them.
      expect(inRect.left, closeTo(outRect.right, 0.01));
      expect(inRect.top, 0.0);
      expect(inRect.bottom, 800.0);
      expect(outRect.top, 0.0);
      expect(outRect.bottom, 800.0);
      // Every page is wrapped in its own RepaintBoundary inside the slide
      // wrapper, so per-frame work is a layer transform only.
      expect(
        find.descendant(
          of: find.byKey(
            const ValueKey<String>('nav-page-layer-1'),
            skipOffstage: false,
          ),
          matching: find.byType(RepaintBoundary),
        ),
        findsOneWidget,
      );
      expect(find.byType(miuix.MiuixLayerBackdropCapture), findsNothing);
      expect(find.byType(BackdropFilter), findsNWidgets(2));

      // 150 ms -> t = 0.5: eased progress 0.8751.
      await tester.pump(const Duration(milliseconds: 75));
      expect(_railDxOf(tester, 1), closeTo(0.1249, 0.01));
      expect(_railDxOf(tester, 0), closeTo(-0.8751, 0.01));

      // Sample the rest of the leg frame by frame: monotonic deceleration,
      // constant one-page spacing, and never more than one instance per tab.
      var previousIn = _railDxOf(tester, 1);
      var previousOut = _railDxOf(tester, 0);
      for (var step = 0; step < 9; step++) {
        await tester.pump(const Duration(milliseconds: 16));
        final dxIn = _railDxOf(tester, 1);
        final dxOut = _railDxOf(tester, 0);
        expect(dxIn, lessThanOrEqualTo(previousIn + 1e-6));
        expect(dxOut, lessThanOrEqualTo(previousOut + 1e-6));
        expect(dxIn - dxOut, closeTo(1.0, 1e-4));
        expect(
          find.byKey(const ValueKey('nav-page-slide-0'), skipOffstage: false),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('nav-page-slide-1'), skipOffstage: false),
          findsOneWidget,
        );
        expect(find.text('Page 0', skipOffstage: false), findsOneWidget);
        expect(find.text('Page 1', skipOffstage: false), findsOneWidget);
        previousIn = dxIn;
        previousOut = dxOut;
      }
      // 294 ms in: still short of 300 ms, almost settled but not yet snapped.
      expect(previousIn, inInclusiveRange(0.0, 0.01));
      expect(previousOut, lessThan(-0.99));
      expect(previousOut, greaterThan(-1.0));

      // 310 ms: the leg is done, the rail is normalized to the new page.
      await tester.pump(const Duration(milliseconds: 16));
      expect(
        find.byKey(const ValueKey('page-0'), skipOffstage: false),
        findsOneWidget,
      );
      expect(_page(0), findsNothing);
      expect(_railDxOf(tester, 1), 0.0);
      expect(tester.getRect(_page(1)), const Rect.fromLTWH(0, 0, 400, 800));
      expect(find.byType(miuix.MiuixLayerBackdropCapture), findsNothing);
      expect(find.byType(BackdropFilter), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'rapid taps retarget continuously with tiled pages and a single instance per tab',
    (tester) async {
      final reduceMotion = ValueNotifier<bool>(false);
      addTearDown(reduceMotion.dispose);
      await _pumpPane(tester, reduceMotion: reduceMotion);

      await tester.tap(_inCapsuleBar(Icons.favorite_outline));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(_railDxOf(tester, 0), closeTo(_outgoingAt60ms, 0.01));
      expect(_railDxOf(tester, 1), closeTo(_incomingAt60ms, 0.01));

      // Tap the tab two steps away while the first leg is 51% done.
      await tester.tap(_inCapsuleBar(Icons.explore_outlined));
      await tester.pump();
      // Retarget frame: nothing jumps, the new page is staged just off the
      // right edge (2 - 0.5077), still exactly one page from page 1.
      expect(_railDxOf(tester, 0), closeTo(_outgoingAt60ms, 0.01));
      expect(_railDxOf(tester, 1), closeTo(_incomingAt60ms, 0.01));
      expect(_railDxOf(tester, 2), closeTo(2 + _outgoingAt60ms, 0.01));
      expect(_railDxOf(tester, 1) - _railDxOf(tester, 0), closeTo(1.0, 1e-4));
      expect(_railDxOf(tester, 2) - _railDxOf(tester, 1), closeTo(1.0, 1e-4));

      // 120 ms into the retargeted leg (duration 390 ms): both 1 and 2 are
      // onstage while 0 has slid fully off the left edge.
      await tester.pump(const Duration(milliseconds: 120));
      final dx1 = _railDxOf(tester, 1);
      final dx2 = _railDxOf(tester, 2);
      expect(dx1, inExclusiveRange(-1.0, 0.0));
      expect(dx2, inExclusiveRange(0.0, 1.0));
      expect(dx2 - dx1, closeTo(1.0, 1e-4));
      expect(_railDxOf(tester, 0), lessThan(-1.0));
      expect(find.text('Page 0'), findsNothing);
      expect(find.text('Page 1'), findsOneWidget);
      expect(find.text('Page 2'), findsOneWidget);
      expect(find.text('Page 0', skipOffstage: false), findsOneWidget);
      for (var i = 0; i <= 2; i++) {
        expect(
          find.byKey(ValueKey('nav-page-slide-$i'), skipOffstage: false),
          findsOneWidget,
        );
        expect(
          find.byKey(ValueKey('page-$i'), skipOffstage: false),
          findsOneWidget,
        );
        expect(find.text('Page $i', skipOffstage: false), findsOneWidget);
      }
      // The unvisited fourth tab is still lazily unmounted.
      expect(
        find.byKey(const ValueKey('page-3'), skipOffstage: false),
        findsNothing,
      );
      expect(find.byType(miuix.MiuixLayerBackdropCapture), findsNothing);
      expect(find.byType(BackdropFilter), findsNWidgets(2));

      await tester.pumpAndSettle();
      expect(_railDxOf(tester, 2), 0.0);
      expect(find.text('Page 2'), findsOneWidget);
      expect(find.text('Page 0'), findsNothing);
      expect(find.text('Page 1'), findsNothing);
      expect(find.text('Page 0', skipOffstage: false), findsOneWidget);
      expect(find.text('Page 1', skipOffstage: false), findsOneWidget);
      expect(find.text('Page 2', skipOffstage: false), findsOneWidget);
      expect(find.byType(BackdropFilter), findsNWidgets(2));

      // From page 2, start towards 3, then immediately tap the page that is
      // sliding out (2) again: the leg reverses back to it.
      await tester.tap(_inCapsuleBar(Icons.category_outlined));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(_railDxOf(tester, 2), closeTo(_outgoingAt60ms, 0.01));
      expect(_railDxOf(tester, 3), closeTo(_incomingAt60ms, 0.01));

      await tester.tap(_inCapsuleBar(Icons.explore_outlined));
      await tester.pump();
      expect(_railDxOf(tester, 2), closeTo(_outgoingAt60ms, 0.01));
      expect(_railDxOf(tester, 3), closeTo(_incomingAt60ms, 0.01));
      expect(find.text('Page 2', skipOffstage: false), findsOneWidget);
      expect(find.text('Page 3', skipOffstage: false), findsOneWidget);
      await tester.pumpAndSettle();
      expect(_railDxOf(tester, 2), 0.0);
      expect(find.text('Page 2'), findsOneWidget);
      expect(find.text('Page 3'), findsNothing);
      expect(find.text('Page 3', skipOffstage: false), findsOneWidget);
      expect(find.byType(BackdropFilter), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'disableAnimations snaps a running slide and swaps following taps instantly',
    (tester) async {
      final reduceMotion = ValueNotifier<bool>(false);
      addTearDown(reduceMotion.dispose);
      await _pumpPane(tester, reduceMotion: reduceMotion);

      await tester.tap(_inCapsuleBar(Icons.favorite_outline));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(_hasSlide(0), isTrue);
      expect(_hasSlide(1), isTrue);
      expect(_railDxOf(tester, 0), closeTo(_outgoingAt60ms, 0.01));
      expect(_railDxOf(tester, 1), closeTo(_incomingAt60ms, 0.01));

      // Turning reduced motion on mid-flight completes the move immediately.
      reduceMotion.value = true;
      await tester.pump();
      expect(_page(1), findsOneWidget);
      expect(tester.getRect(_page(1)), const Rect.fromLTWH(0, 0, 400, 800));
      expect(_page(0), findsNothing);
      expect(
        find.byKey(const ValueKey('page-0'), skipOffstage: false),
        findsOneWidget,
      );
      expect(_hasSlide(0), isFalse);
      expect(_hasSlide(1), isFalse);

      // While reduced motion is on, new taps swap without any slide wrapper.
      await tester.tap(_inCapsuleBar(Icons.explore_outlined));
      await tester.pump();
      expect(_page(2), findsOneWidget);
      expect(tester.getRect(_page(2)), const Rect.fromLTWH(0, 0, 400, 800));
      expect(_page(1), findsNothing);
      expect(
        find.byKey(const ValueKey('page-1'), skipOffstage: false),
        findsOneWidget,
      );
      expect(_hasSlide(2), isFalse);
      expect(_hasSlide(1), isFalse);
      expect(find.byType(BackdropFilter), findsNWidgets(2));

      // Turning reduced motion back off restores the animated whole-page slide.
      reduceMotion.value = false;
      await tester.pump();
      await tester.tap(_inCapsuleBar(Icons.category_outlined));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(_railDxOf(tester, 2), closeTo(_outgoingAt60ms, 0.01));
      expect(_railDxOf(tester, 3), closeTo(_incomingAt60ms, 0.01));
      expect(_hasSlide(3), isTrue);
      await tester.pumpAndSettle();
      expect(_railDxOf(tester, 3), 0.0);
      expect(find.text('Page 3'), findsOneWidget);
      expect(find.text('Page 2'), findsNothing);
      expect(find.text('Page 2', skipOffstage: false), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
