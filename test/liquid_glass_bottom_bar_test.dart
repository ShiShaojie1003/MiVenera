import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart' as miuix;
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/components.dart';
import 'package:venera/components/liquid_glass/liquid_glass_bootstrap.dart';
import 'package:venera/components/liquid_glass/miuix_liquid_glass_surface.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/translations.dart';

Widget _wrapLiquidGlassApp(Widget home) {
  final base = ThemeData(
    colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
  );
  return MaterialApp(
    theme: MiuixTheme.apply(base),
    builder: (context, child) {
      final themed = miuix.MiuixTheme(
        data: miuix.MiuixThemeData(
          colors: miuix.miuixColorsFromSeed(
            seed: Theme.of(context).colorScheme.primary,
            dark: Theme.of(context).brightness == Brightness.dark,
          ),
          textStyles: miuix.defaultTextStyles(),
          brightness: Theme.of(context).brightness,
        ),
        child: child!,
      );
      return LiquidGlassBootstrap.wrap(themed);
    },
    home: home,
  );
}

List<PaneItemEntry> _paneItems() => [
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
];

void main() {
  late Directory dataDir;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    dataDir = Directory.systemTemp.createTempSync('lg-bottom-bar-');
    App.dataPath = dataDir.path;
    await AppTranslation.init();
  });

  setUp(() {
    appdata.settings[kSystemStyleKey] = 'liquidGlass';
    appdata.settings['language'] = 'en-US';
  });

  tearDown(() {
    appdata.settings[kSystemStyleKey] = 'miuix';
  });

  tearDownAll(() {
    try {
      dataDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  Future<void> pumpPane(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _wrapLiquidGlassApp(
        NaviPane(
          navigatorKey: GlobalKey<NavigatorState>(),
          observer: NaviObserver(),
          paneItems: _paneItems(),
          paneActions: const [],
          pageBuilder: (index) => ColoredBox(
            key: ValueKey('lg-nav-page-$index'),
            color: Colors.white,
            child: Text('Body $index'),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
  }

  testWidgets(
    'Liquid Glass bottom navigation uses one package-owned GlassTabBar',
    (tester) async {
      await pumpPane(tester);
      expect(tester.takeException(), isNull);

      final barFinder = find.byKey(
        const ValueKey('miuix-bottom-navigation-bar'),
      );
      expect(barFinder, findsOneWidget);
      final glassBarFinder = find.byType(GlassTabBar);
      expect(glassBarFinder, findsOneWidget);
      expect(find.byType(miuix.MiuixGlassNavigationBar), findsNothing);

      final glassBar = tester.widget<GlassTabBar>(glassBarFinder);
      expect(glassBar.tabs.map((tab) => tab.label).toList(), [
        'Home',
        'Saved',
        'Explore',
      ]);
      expect(glassBar.selectedIndex, 0);
      expect(glassBar.onTabSelected, isNotNull);
      expect(tester.getSize(glassBarFinder).height, 64);

      // Every PaneItemEntry supplies its unselected icon under the stable
      // identifier; the selected overlay uses activeIcon without duplicating
      // the key.
      for (var i = 0; i < _paneItems().length; i++) {
        expect(find.byKey(ValueKey('miuix-nav-item-icon-$i')), findsOneWidget);
        expect(glassBar.tabs[i].icon, isA<Icon>());
        expect(glassBar.tabs[i].activeIcon, isA<Icon>());
      }

      // Every tab label is rendered, selected and unselected alike.
      final renderedLabels = tester
          .widgetList<Text>(
            find.descendant(of: glassBarFinder, matching: find.byType(Text)),
          )
          .map((text) => text.data)
          .whereType<String>()
          .toList();
      expect(renderedLabels.toSet(), {'Home', 'Saved', 'Explore'});
      for (final label in ['Home', 'Saved', 'Explore']) {
        expect(
          find.descendant(of: glassBarFinder, matching: find.text(label)),
          findsWidgets,
        );
      }

      // GlassTabBar owns its glass layer: no outer Miuix surface or
      // AdaptiveGlass wrapper remains around it.
      expect(
        find.descendant(
          of: glassBarFinder,
          matching: find.byType(MiuixLiquidGlassSurface),
        ),
        findsNothing,
      );
      expect(
        find.ancestor(
          of: glassBarFinder,
          matching: find.byType(MiuixLiquidGlassSurface),
        ),
        findsNothing,
      );
      expect(
        find.ancestor(of: glassBarFinder, matching: find.byType(AdaptiveGlass)),
        findsNothing,
      );
      expect(
        find.descendant(
          of: glassBarFinder,
          matching: find.byType(AdaptiveLiquidGlassLayer),
        ),
        findsOneWidget,
      );

      // The requested quality follows the app control convention and stays
      // under the adaptive scope installed by LiquidGlassBootstrap.wrap.
      final context = tester.element(glassBarFinder);
      expect(glassBar.quality, liquidGlassControlQuality(context));
      expect(glassBar.quality, isNot(GlassQuality.premium));
      expect(
        find.ancestor(
          of: glassBarFinder,
          matching: find.byType(GlassAdaptiveScope),
        ),
        findsOneWidget,
      );

      // Scroll hide/reveal motion and pointer/semantics gating are preserved.
      for (final key in [
        'miuix-nav-capsule-motion',
        'miuix-nav-capsule-opacity',
        'miuix-nav-capsule-ignore',
        'miuix-nav-capsule-semantics',
      ]) {
        expect(find.byKey(ValueKey(key)), findsOneWidget);
      }
      expect(find.text('Body 0'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('tapping GlassTabBar items updates the selected page', (
    tester,
  ) async {
    await pumpPane(tester);

    await tester.tap(find.byKey(const ValueKey('miuix-nav-item-icon-1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Body 1'), findsOneWidget);
    expect(
      tester.widget<GlassTabBar>(find.byType(GlassTabBar)).selectedIndex,
      1,
    );

    await tester.tap(find.byKey(const ValueKey('miuix-nav-item-icon-2')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Body 2'), findsOneWidget);
    expect(
      tester.widget<GlassTabBar>(find.byType(GlassTabBar)).selectedIndex,
      2,
    );
    expect(tester.takeException(), isNull);
  });
}
