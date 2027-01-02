import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart' as miuix;
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/components.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/translations.dart';

Widget _app({required Widget home}) {
  return MaterialApp(
    theme: MiuixTheme.apply(
      ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue)),
    ),
    builder: (context, child) => miuix.MiuixTheme(
      data: miuix.MiuixThemeData(
        colors: miuix.miuixColorsFromSeed(
          seed: Theme.of(context).colorScheme.primary,
          dark: false,
        ),
        textStyles: miuix.defaultTextStyles(),
        brightness: Brightness.light,
      ),
      child: child!,
    ),
    home: home,
  );
}

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final lighter = la > lb ? la : lb;
  final darker = la > lb ? lb : la;
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await AppTranslation.init();
  });

  setUp(() {
    appdata.settings[kSystemStyleKey] = 'liquidGlass';
    appdata.settings['language'] = 'en-US';
  });

  tearDown(() {
    appdata.settings[kSystemStyleKey] = 'miuix';
  });

  testWidgets(
    'tab index persistence does not collide with the segmented scroll view',
    (tester) async {
      tester.view.physicalSize = const Size(390, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final bucket = PageStorageBucket();

      Widget build({required bool showTabBar}) {
        return _app(
          home: PageStorage(
            bucket: bucket,
            child: KeyedSubtree(
              key: const PageStorageKey('explore'),
              child: showTabBar
                  ? DefaultTabController(
                      length: 2,
                      child: Builder(
                        builder: (context) {
                          final controller = DefaultTabController.of(context);
                          return Scaffold(
                            body: AppTabBar(
                              key: const PageStorageKey('tabs'),
                              controller: controller,
                              tabs: const [
                                Tab(text: 'First'),
                                Tab(text: 'Second'),
                              ],
                            ),
                          );
                        },
                      ),
                    )
                  : const SizedBox(),
            ),
          ),
        );
      }

      await tester.pumpWidget(build(showTabBar: true));
      await tester.pump();
      await tester.tap(find.text('Second'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Recreating the page restores both the selected tab index and the
      // segmented track's own scroll offset from the same PageStorage bucket.
      await tester.pumpWidget(build(showTabBar: false));
      await tester.pumpWidget(build(showTabBar: true));
      await tester.pump();
      await tester.pump();

      expect(tester.takeException(), isNull);
      final context = tester.element(find.byType(AppTabBar));
      expect(DefaultTabController.of(context).index, 1);
    },
  );

  testWidgets(
    'short Discover tab list shrinks the glass track without a tail',
    (tester) async {
      tester.view.physicalSize = const Size(390, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final controller = TabController(length: 2, vsync: const TestVSync());
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _app(
          home: Scaffold(
            body: AppTabBar(
              controller: controller,
              tabs: const [
                Tab(text: 'A'),
                Tab(text: 'B'),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      final track = find.byKey(const ValueKey('liquid-segmented-track'));
      expect(track, findsOneWidget);
      // The 390px viewport is much wider than two short labels: the capsule
      // track must hug the tabs rather than stretching to the full row.
      expect(tester.getSize(track).width, lessThan(240));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'selected capsule has a pale primary rim and a high-contrast deep label',
    (tester) async {
      tester.view.physicalSize = const Size(390, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final controller = TabController(length: 3, vsync: const TestVSync());
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _app(
          home: Scaffold(
            body: AppTabBar(
              controller: controller,
              tabs: const [
                Tab(text: 'All'),
                Tab(text: 'Novel'),
                Tab(text: 'Manga'),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      final indicator = find.byKey(
        const ValueKey('liquid-segmented-selected-indicator'),
      );
      expect(indicator, findsOneWidget);
      final decoration =
          tester
                  .widget<DecoratedBox>(
                    find.descendant(
                      of: indicator,
                      matching: find.byType(DecoratedBox),
                    ),
                  )
                  .decoration
              as BoxDecoration;
      final fill = decoration.color!;
      final border = (decoration.border as Border).top.color;
      final selectedText = tester.widget<Text>(find.text('All'));
      final unselectedText = tester.widget<Text>(find.text('Manga'));

      expect(selectedText.style!.color, isNot(unselectedText.style!.color));
      expect(_contrast(selectedText.style!.color!, fill), greaterThan(4.5));
      expect(border.a, greaterThan(0.25));
      expect(fill.a, 1.0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'capsule tracks the TabBarView swipe continuously before release',
    (tester) async {
      tester.view.physicalSize = const Size(390, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      late TabController controller;
      await tester.pumpWidget(
        _app(
          home: DefaultTabController(
            length: 3,
            child: Builder(
              builder: (context) {
                controller = DefaultTabController.of(context);
                return Scaffold(
                  body: Column(
                    children: [
                      AppTabBar(
                        controller: controller,
                        tabs: const [
                          Tab(text: 'First'),
                          Tab(text: 'Second'),
                          Tab(text: 'Third'),
                        ],
                      ),
                      const Expanded(
                        child: TabBarView(
                          children: [
                            Center(child: Text('Page 1')),
                            Center(child: Text('Page 2')),
                            Center(child: Text('Page 3')),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      final indicator = find.byKey(
        const ValueKey('liquid-segmented-selected-indicator'),
      );
      final startLeft = tester.getTopLeft(indicator).dx;
      final firstTab = tester.getTopLeft(find.text('First')).dx;

      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(TabBarView)),
      );
      await gesture.moveBy(const Offset(-300, 0));
      await tester.pump();
      expect(controller.offset, greaterThan(0.1));
      final midLeft = tester.getTopLeft(indicator).dx;
      // The capsule moves with the pager drag instead of remaining on tab 0
      // until the page animation settles after release.
      expect(midLeft, greaterThan(startLeft + 8));
      expect(midLeft, lessThan(startLeft + 300));
      expect(firstTab, greaterThan(startLeft));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(controller.index, 1);
      expect(tester.getTopLeft(indicator).dx, greaterThan(startLeft));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'dragging a selected top capsule selects a sibling tab without switching the main pane',
    (tester) async {
      tester.view.physicalSize = const Size(390, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      var selected = 0;
      final navKey = GlobalKey<NaviPaneState>();

      await tester.pumpWidget(
        _app(
          home: Material(
            type: MaterialType.transparency,
            child: NaviPane(
              key: navKey,
              navigatorKey: GlobalKey<NavigatorState>(),
              observer: NaviObserver(),
              paneItems: [
                PaneItemEntry(
                  label: 'One',
                  icon: Icons.home_outlined,
                  activeIcon: Icons.home,
                ),
                PaneItemEntry(
                  label: 'Two',
                  icon: Icons.star_outline,
                  activeIcon: Icons.star,
                ),
              ],
              paneActions: const [],
              pageBuilder: (index) {
                if (index != 0) return Center(child: Text('Main $index'));
                return StatefulBuilder(
                  builder: (context, setState) => Center(
                    child: AppLiquidSegmentedTabs(
                      segments: const [
                        AppLiquidSegment(label: 'One'),
                        AppLiquidSegment(label: 'Two'),
                        AppLiquidSegment(label: 'Three'),
                      ],
                      selectedIndex: selected,
                      onSelected: (value) {
                        setState(() => selected = value);
                      },
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      final tab = find.descendant(
        of: find.byType(AppLiquidSegmentedTabs),
        matching: find.text('One'),
      );
      final rect = tester.getRect(tab);
      final gesture = await tester.startGesture(rect.center);
      await gesture.moveBy(const Offset(200, 0));
      await tester.pump(const Duration(milliseconds: 16));
      await gesture.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(navKey.currentState!.currentPage, 0);
      expect(find.text('Main 1'), findsNothing);
      expect(selected, greaterThanOrEqualTo(1));
      expect(tester.takeException(), isNull);
    },
  );
}
