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

Widget _miuixApp(Widget home, {bool reduceMotion = false}) {
  final theme = MiuixTheme.apply(
    ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue)),
  );
  return MaterialApp(
    theme: theme,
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
        child: MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(disableAnimations: reduceMotion),
          child: child!,
        ),
      );
    },
    home: home,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory temporary;

  setUpAll(() async {
    temporary = Directory.systemTemp.createTempSync('miuix-motion-');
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
  });

  tearDown(() {
    appdata.settings[kSystemStyleKey] = 'material';
  });

  testWidgets('side sheet slides, fades its barrier and closes as one motion', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _miuixApp(
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                key: const ValueKey('open-sheet'),
                onPressed: () => showSideBar(
                  context,
                  const SizedBox(
                    key: ValueKey('sheet-body'),
                    child: Center(child: Text('Sheet')),
                  ),
                  width: 300,
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('open-sheet')));
    await tester.pump();
    // PageRoute installs its overlay entry on the first frame; advance one
    // frame so the sheet is on stage before sampling its starting position.
    await tester.pump();
    final panel = find.byKey(const ValueKey('miuix-side-sheet-panel'));
    expect(panel, findsOneWidget);
    final startX = tester.getTopLeft(panel).dx;
    expect(startX, closeTo(400, 1));

    await tester.pump(const Duration(milliseconds: 70));
    final earlyX = tester.getTopLeft(panel).dx;
    expect(earlyX, lessThan(startX));
    final earlyBarrier = tester
        .widgetList<ModalBarrier>(find.byType(ModalBarrier))
        .last
        .color!;
    await tester.pump(const Duration(milliseconds: 70));
    final midX = tester.getTopLeft(panel).dx;
    expect(midX, lessThan(earlyX));
    final midBarrier = tester
        .widgetList<ModalBarrier>(find.byType(ModalBarrier))
        .last
        .color!;
    expect(midBarrier.a, greaterThan(earlyBarrier.a));

    await tester.pumpAndSettle();
    expect(tester.getTopLeft(panel).dx, closeTo(100, 0.01));
    final settledBarrier = tester
        .widgetList<ModalBarrier>(find.byType(ModalBarrier))
        .last
        .color!;
    expect(settledBarrier.a, closeTo(Colors.black54.a, 0.01));

    // Closing runs the reverse progress from the current position and the
    // route returns to a clean stack.
    Navigator.of(tester.element(panel)).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    final closingX = tester.getTopLeft(panel).dx;
    expect(closingX, greaterThan(100));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('sheet-body')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('side sheet respects reduced motion', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _miuixApp(
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              key: const ValueKey('open-sheet'),
              onPressed: () => showSideBar(
                context,
                const SizedBox(key: ValueKey('sheet-body')),
                width: 300,
              ),
              child: const Text('Open'),
            ),
          ),
        ),
        reduceMotion: true,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('open-sheet')));
    await tester.pump();
    await tester.pump();
    final panel = find.byKey(const ValueKey('miuix-side-sheet-panel'));
    expect(
      MediaQuery.disableAnimationsOf(tester.element(panel)),
      isTrue,
      reason: 'test harness should request reduced motion',
    );
    expect(tester.getTopLeft(panel).dx, closeTo(100, 0.01));
    final barrier = tester
        .widgetList<ModalBarrier>(find.byType(ModalBarrier))
        .last
        .color!;
    expect(barrier.a, closeTo(Colors.black54.a, 0.01));
  });

  testWidgets('docked sidebar and content share one monotonic progress', (
    tester,
  ) async {
    await tester.pumpWidget(
      _miuixApp(const Scaffold(body: _DockedSidebarProbe())),
    );
    await tester.pumpAndSettle();
    final sidebar = find.byKey(const ValueKey('docked-sidebar'));
    final startX = tester.getTopLeft(sidebar).dx;
    expect(startX, lessThan(-199));

    await tester.tap(find.byKey(const ValueKey('toggle-docked')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 70));
    final x1 = tester.getTopLeft(sidebar).dx;
    await tester.pump(const Duration(milliseconds: 70));
    final x2 = tester.getTopLeft(sidebar).dx;
    expect(x1, greaterThan(startX));
    expect(x2, greaterThan(x1));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(sidebar).dx - startX, closeTo(200, 0.01));
  });

  testWidgets(
    'header controller derives every visual property from one value',
    (tester) async {
      final controller = MiuixHeaderController();
      addTearDown(controller.dispose);
      expect(controller.collapseProgress, 0);
      expect(controller.isExpanded, isTrue);
      expect(
        controller.contentTopInset,
        MiuixRollingHeaderDefaults.titleExtent,
      );
      controller.update(0.5);
      expect(controller.blurProgress, controller.collapseProgress);
      expect(controller.tintProgress, controller.collapseProgress);
      expect(controller.titleProgress, controller.collapseProgress);
      expect(
        controller.contentTopInset,
        closeTo(MiuixRollingHeaderDefaults.titleExtent / 2, 0.001),
      );
      controller.update(2.0, exact: true);
      expect(controller.value, 1);
      expect(controller.isCollapsed, isTrue);
      controller.update(-1.0, exact: true);
      expect(controller.value, 0);
      expect(controller.isExpanded, isTrue);
    },
  );

  testWidgets(
    'rolling header follows drag reversal and settles exactly at bounds',
    (tester) async {
      final controller = MiuixHeaderController();
      addTearDown(controller.dispose);
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MiuixRollingHeaderScope(
              collapse: controller,
              pageIndex: 0,
              child: MiuixRollingHeaderScrollListener(
                child: ListView.builder(
                  key: const ValueKey('header-list'),
                  controller: scroll,
                  physics: const AlwaysScrollableScrollPhysics(),
                  itemExtent: 60,
                  itemCount: 50,
                  itemBuilder: (_, i) => Text('row $i'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('header-list'))),
      );
      await gesture.moveBy(const Offset(0, -30));
      await tester.pump();
      await gesture.moveBy(const Offset(0, -20));
      await tester.pump();
      final forward = controller.value;
      expect(forward, greaterThan(0.2));
      expect(forward, lessThan(1));

      await gesture.moveBy(const Offset(0, 15));
      await tester.pump();
      expect(controller.value, lessThan(forward));

      // Continue scrolling past the collapse distance and settle: the header
      // must end exactly at 1 rather than stopping mid-animation.
      await gesture.moveBy(const Offset(0, -160));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();
      expect(
        scroll.offset,
        greaterThanOrEqualTo(MiuixRollingHeaderDefaults.collapseDistance),
      );
      expect(controller.value, 1);
      expect(controller.isCollapsed, isTrue);

      scroll.jumpTo(0);
      await tester.pump();
      await tester.pumpAndSettle();
      expect(controller.value, 0);
      expect(controller.isExpanded, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'bottom capsule retargets rapid taps and keeps stable item keys',
    (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        _miuixApp(
          Material(
            type: MaterialType.transparency,
            child: NaviPane(
              navigatorKey: navigator,
              observer: NaviObserver(),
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
                  label: 'Categories',
                  icon: Icons.category_outlined,
                  activeIcon: Icons.category,
                ),
              ],
              paneActions: const [],
              pageBuilder: (page) => ColoredBox(
                key: ValueKey('nav-test-page-$page'),
                color: Colors.white,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final bar = find.byKey(const ValueKey('miuix-bottom-navigation-bar'));
      expect(bar, findsOneWidget);
      for (var i = 0; i < 4; i++) {
        expect(find.byKey(ValueKey('miuix-nav-item-icon-$i')), findsOneWidget);
      }
      await tester.tap(find.byKey(const ValueKey('miuix-nav-item-icon-1')));
      await tester.pump(const Duration(milliseconds: 24));
      await tester.tap(find.byKey(const ValueKey('miuix-nav-item-icon-2')));
      await tester.pump(const Duration(milliseconds: 24));
      await tester.tap(find.byKey(const ValueKey('miuix-nav-item-icon-3')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<miuix.MiuixGlassNavigationBar>(bar).selectedIndex,
        3,
      );
      expect(find.byKey(const ValueKey('nav-test-page-3')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

class _DockedSidebarProbe extends StatefulWidget {
  const _DockedSidebarProbe();

  @override
  State<_DockedSidebarProbe> createState() => _DockedSidebarProbeState();
}

class _DockedSidebarProbeState extends State<_DockedSidebarProbe> {
  bool shown = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TextButton(
          key: const ValueKey('toggle-docked'),
          onPressed: () => setState(() => shown = !shown),
          child: const Text('Toggle'),
        ),
        Expanded(
          child: MiuixDockedSidebarLayout(
            showSidebar: shown,
            sidebarWidth: 200,
            sidebar: const ColoredBox(
              key: ValueKey('docked-sidebar'),
              color: Colors.blue,
            ),
            child: const ColoredBox(
              key: ValueKey('docked-content'),
              color: Colors.white,
            ),
          ),
        ),
      ],
    );
  }
}
