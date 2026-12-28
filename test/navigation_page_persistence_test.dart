import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/components.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/foundation/cache_manager.dart';
import 'package:venera/foundation/local.dart';
import 'package:venera/foundation/sqlite_connection.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/translations.dart';

/// Regression tests for the persistent tab pages behind [NaviPane]'s
/// whole-page slide.
///
/// The old `AnimatedSwitcher` destroyed the outgoing page on every switch and
/// built a brand-new page for the incoming one, so state (counters, text
/// fields, scroll offsets) was lost and heavy pages reloaded their data on
/// each visit. Tabs are now built lazily on first visit and stay mounted
/// afterwards: inactive pages are `Offstage`, have their tickers muted, and are
/// excluded from focus, pointer input and semantics, but keep their state.

class _TabLog {
  final List<int> built = <int>[];
  final Map<int, int> inits = <int, int>{};
  final Map<int, int> disposes = <int, int>{};
}

class _StatefulTab extends StatefulWidget {
  const _StatefulTab({super.key, required this.index, required this.log});

  final int index;
  final _TabLog log;

  @override
  State<_StatefulTab> createState() => _StatefulTabState();
}

class _StatefulTabState extends State<_StatefulTab> {
  final TextEditingController field = TextEditingController();
  final ScrollController scroll = ScrollController();
  int count = 0;

  @override
  void initState() {
    super.initState();
    widget.log.inits[widget.index] = (widget.log.inits[widget.index] ?? 0) + 1;
  }

  @override
  void dispose() {
    widget.log.disposes[widget.index] =
        (widget.log.disposes[widget.index] ?? 0) + 1;
    field.dispose();
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final i = widget.index;
    return Material(
      child: Column(
        children: [
          Row(
            children: [
              Text('counter $i: $count', key: ValueKey<String>('counter-$i')),
              ElevatedButton(
                key: ValueKey<String>('inc-$i'),
                onPressed: () => setState(() => count += 1),
                child: Text('inc $i'),
              ),
            ],
          ),
          TextField(key: ValueKey<String>('field-$i'), controller: field),
          Expanded(
            child: ListView.builder(
              key: ValueKey<String>('list-$i'),
              controller: scroll,
              itemExtent: 48,
              itemCount: 80,
              itemBuilder: (context, row) => Text('row $i-$row'),
            ),
          ),
        ],
      ),
    );
  }
}

Widget _buildApp(Widget Function(int page) pageBuilder) {
  return MaterialApp(
    theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue)),
    home: NaviPane(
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
    ),
  );
}

Future<void> _pumpPane(
  WidgetTester tester,
  Widget Function(int page) pageBuilder,
) async {
  appdata.settings[kSystemStyleKey] = 'material';
  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_buildApp(pageBuilder));
  await tester.pumpAndSettle();
}

_StatefulTabState _tabState(WidgetTester tester, int index) {
  return tester.state<_StatefulTabState>(
    find.byKey(ValueKey<String>('tab-$index'), skipOffstage: false),
  );
}

Finder _layer(int index) =>
    find.byKey(ValueKey<String>('nav-page-layer-$index'), skipOffstage: false);

bool _offstageOf(WidgetTester tester, int index) {
  final finder = find
      .descendant(
        of: _layer(index),
        matching: find.byType(Offstage, skipOffstage: false),
        skipOffstage: false,
      )
      .first;
  return tester.widget<Offstage>(finder).offstage;
}

T _wrapper<T extends Widget>(WidgetTester tester, int index) {
  return tester.widget<T>(
    find
        .descendant(
          of: _layer(index),
          matching: find.byType(T, skipOffstage: false),
          skipOffstage: false,
        )
        .first,
  );
}

Future<void> _tapTab(WidgetTester tester, IconData icon) async {
  final target = find.byIcon(icon).hitTestable();
  expect(target, findsOneWidget);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

bool _focusInsideLayer(String layerKey) {
  final focused = FocusManager.instance.primaryFocus;
  final context = focused?.context;
  if (context == null) return false;
  var inside = false;
  (context as Element).visitAncestorElements((ancestor) {
    if (ancestor.widget.key == ValueKey<String>(layerKey)) {
      inside = true;
      return false;
    }
    return true;
  });
  return inside;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory temporary;

  setUpAll(() async {
    temporary = Directory.systemTemp.createTempSync('nav-page-persist-');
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

  testWidgets(
    'tabs build lazily once, stay mounted offstage and keep state on return',
    (tester) async {
      final log = _TabLog();
      await _pumpPane(tester, (page) {
        log.built.add(page);
        return _StatefulTab(
          key: ValueKey<String>('tab-$page'),
          index: page,
          log: log,
        );
      });

      // Lazy first visit: only Home is built at startup.
      expect(log.built, [0]);
      expect(log.inits, {0: 1});
      expect(find.byKey(const ValueKey('tab-0')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('tab-1'), skipOffstage: false),
        findsNothing,
      );

      // Change Home state: counter, text field and scroll position.
      await tester.tap(find.byKey(const ValueKey('inc-0')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('field-0')), 'keep me');
      await tester.pump();
      await tester.drag(
        find.byKey(const ValueKey('list-0')),
        const Offset(0, -360),
      );
      await tester.pumpAndSettle();
      final scrollBefore = _tabState(tester, 0).scroll.offset;
      expect(scrollBefore, greaterThan(0));
      expect(_tabState(tester, 0).count, 1);
      expect(_tabState(tester, 0).field.text, 'keep me');

      final semantics = tester.ensureSemantics();

      // First visit to Explore (index 2): Favorites (index 1) stays unmounted.
      await _tapTab(tester, Icons.explore_outlined);
      expect(log.built, [0, 2]);
      expect(log.inits, {0: 1, 2: 1});
      expect(
        find.byKey(const ValueKey('tab-1'), skipOffstage: false),
        findsNothing,
      );
      expect(_offstageOf(tester, 2), isFalse);
      expect(_offstageOf(tester, 0), isTrue);
      expect(
        find.byKey(const ValueKey('tab-0'), skipOffstage: false),
        findsOneWidget,
      );
      // Page 0 is mounted but hidden, its text is not visible or in semantics.
      expect(find.byKey(const ValueKey('counter-0')), findsNothing);
      expect(find.bySemanticsLabel('counter 0: 1'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('inc-2')));
      await tester.pumpAndSettle();
      expect(find.text('counter 2: 1'), findsOneWidget);
      expect(find.bySemanticsLabel('counter 2: 1'), findsOneWidget);

      // Return to Home: instant reuse, everything is still there.
      await _tapTab(tester, Icons.home_outlined);
      expect(log.built, [0, 2]);
      expect(log.inits, {0: 1, 2: 1});
      expect(log.disposes, isEmpty);
      expect(find.text('counter 0: 1'), findsOneWidget);
      expect(find.bySemanticsLabel('counter 0: 1'), findsOneWidget);
      expect(find.bySemanticsLabel('counter 2: 1'), findsNothing);
      expect(_tabState(tester, 0).count, 1);
      expect(_tabState(tester, 0).field.text, 'keep me');
      expect(_tabState(tester, 0).scroll.offset, closeTo(scrollBefore, 0.5));
      expect(_offstageOf(tester, 0), isFalse);
      expect(_offstageOf(tester, 2), isTrue);

      // Explore still has its incremented counter and was never rebuilt.
      await _tapTab(tester, Icons.explore_outlined);
      expect(log.built, [0, 2]);
      expect(log.inits, {0: 1, 2: 1});
      expect(find.text('counter 2: 1'), findsOneWidget);
      expect(find.text('counter 0: 1'), findsNothing);
      expect(_tabState(tester, 2).count, 1);

      // Remaining tabs mount lazily on first visit.
      await _tapTab(tester, Icons.favorite_outline);
      expect(log.built, [0, 2, 1]);
      expect(log.inits, {0: 1, 2: 1, 1: 1});
      expect(_offstageOf(tester, 1), isFalse);

      await _tapTab(tester, Icons.category_outlined);
      expect(log.built, [0, 2, 1, 3]);
      expect(log.inits, {0: 1, 2: 1, 1: 1, 3: 1});
      expect(log.disposes, isEmpty);
      for (final index in [0, 1, 2, 3]) {
        expect(
          find.byKey(ValueKey<String>('tab-$index'), skipOffstage: false),
          findsOneWidget,
        );
      }
      expect(_offstageOf(tester, 3), isFalse);
      semantics.dispose();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'inactive tabs are excluded from focus, pointer input, tickers and semantics',
    (tester) async {
      final log = _TabLog();
      await _pumpPane(tester, (page) {
        log.built.add(page);
        return _StatefulTab(
          key: ValueKey<String>('tab-$page'),
          index: page,
          log: log,
        );
      });

      // Visit Explore and type into its text field.
      await _tapTab(tester, Icons.explore_outlined);
      await tester.tap(find.byKey(const ValueKey('field-2')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('field-2')), 'two');
      await tester.pump();
      expect(_focusInsideLayer('nav-page-layer-2'), isTrue);

      // Wrappers for the current page: focusable, hit-testable, ticking and in
      // the semantics tree. Home is offstage on every one of those axes.
      expect(_wrapper<TickerMode>(tester, 2).enabled, isTrue);
      expect(_wrapper<TickerMode>(tester, 0).enabled, isFalse);
      expect(_wrapper<ExcludeFocus>(tester, 2).excluding, isFalse);
      expect(_wrapper<ExcludeFocus>(tester, 0).excluding, isTrue);
      expect(_wrapper<IgnorePointer>(tester, 2).ignoring, isFalse);
      expect(_wrapper<IgnorePointer>(tester, 0).ignoring, isTrue);
      expect(_wrapper<ExcludeSemantics>(tester, 2).excluding, isFalse);
      expect(_wrapper<ExcludeSemantics>(tester, 0).excluding, isTrue);

      // Switching away drops focus from the now-hidden field.
      await _tapTab(tester, Icons.home_outlined);
      expect(_focusInsideLayer('nav-page-layer-2'), isFalse);
      expect(_offstageOf(tester, 2), isTrue);

      // Current-page wrappers flipped; the new page accepts focus and typing.
      expect(_wrapper<TickerMode>(tester, 0).enabled, isTrue);
      expect(_wrapper<ExcludeFocus>(tester, 0).excluding, isFalse);
      expect(_wrapper<IgnorePointer>(tester, 0).ignoring, isFalse);
      await tester.tap(find.byKey(const ValueKey('field-0')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('field-0')), 'zero');
      await tester.pump();
      expect(_focusInsideLayer('nav-page-layer-0'), isTrue);
      expect(_tabState(tester, 0).field.text, 'zero');

      // Returning restores the old text without rebuilding the page.
      await _tapTab(tester, Icons.explore_outlined);
      expect(_focusInsideLayer('nav-page-layer-0'), isFalse);
      final field2 = tester.widget<EditableText>(
        find.descendant(
          of: find.byKey(const ValueKey('field-2')),
          matching: find.byType(EditableText),
        ),
      );
      expect(field2.controller.text, 'two');
      expect(_tabState(tester, 2).field.text, 'two');
      expect(_tabState(tester, 0).field.text, 'zero');
      expect(log.inits, {0: 1, 2: 1});
      expect(log.built, [0, 2]);
      expect(tester.takeException(), isNull);
    },
  );
}
