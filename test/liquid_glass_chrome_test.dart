import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart' as miuix;
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/components.dart';
import 'package:venera/components/liquid_glass/liquid_glass_bootstrap.dart';
import 'package:venera/components/liquid_glass/miuix_liquid_glass_surface.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/theme/miuix/miuix_shared_motion.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/translations.dart';

Widget _wrapLiquidGlassApp({
  required Widget home,
  bool miuixTheme = true,
}) {
  final base = ThemeData(
    colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
  );
  return MaterialApp(
    theme: miuixTheme ? MiuixTheme.apply(base) : base,
    builder: (context, child) {
      Widget result = child!;
      if (miuixTheme) {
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
      return LiquidGlassBootstrap.wrap(result);
    },
    home: home,
  );
}

void main() {
  late Directory dataDir;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    dataDir = Directory.systemTemp.createTempSync('lg-chrome-');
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

  tearDownAll(() async {
    try {
      dataDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  group('AppGlassCircleButton in Liquid Glass', () {
    testWidgets('renders GlassIconButton with tooltip, size and tap callback', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        _wrapLiquidGlassApp(
          miuixTheme: false,
          home: Scaffold(
            body: Center(
              child: AppGlassCircleButton(
                key: const ValueKey('lg-circle'),
                icon: Icons.refresh,
                tooltip: 'Refresh',
                size: 44,
                iconSize: 22,
                onPressed: () => taps++,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(GlassIconButton), findsOneWidget);
      expect(find.byTooltip('Refresh'), findsOneWidget);
      expect(find.byIcon(Icons.refresh), findsOneWidget);
      expect(
        tester.getSize(find.byKey(const ValueKey('lg-circle'))),
        const Size(44, 44),
      );
      final iconButton = tester.widget<GlassIconButton>(
        find.byType(GlassIconButton),
      );
      expect(iconButton.quality, isNotNull);
      expect(iconButton.onPressed, isNotNull);

      await tester.tap(find.byType(GlassIconButton));
      await tester.pump(const Duration(milliseconds: 50));
      expect(taps, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('disabled circle button passes null onPressed and ignores taps', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        _wrapLiquidGlassApp(
          miuixTheme: false,
          home: Scaffold(
            body: Center(
              child: AppGlassCircleButton(
                icon: Icons.delete,
                onPressed: () => taps++,
                enabled: false,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final iconButton = tester.widget<GlassIconButton>(
        find.byType(GlassIconButton),
      );
      expect(iconButton.onPressed, isNull);
      await tester.tap(find.byType(GlassIconButton));
      await tester.pump(const Duration(milliseconds: 50));
      expect(taps, 0);
      expect(tester.takeException(), isNull);
    });
  });

  group('AppGlassChip and AppTabBar in Liquid Glass', () {
    testWidgets('chip keeps Text label, selected visual and onTap', (
      tester,
    ) async {
      var selected = false;
      await tester.pumpWidget(
        _wrapLiquidGlassApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => Center(
                child: AppGlassChip(
                  label: 'Completed',
                  selected: selected,
                  leadingIcon: Icons.check,
                  onTap: () => setState(() => selected = !selected),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Completed'), findsOneWidget);
      expect(find.byType(GlassButton), findsOneWidget);
      expect(tester.widget<GlassButton>(find.byType(GlassButton)).isSelected, isFalse);
      await tester.tap(find.text('Completed'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(selected, isTrue);
      expect(
        tester.widget<GlassButton>(find.byType(GlassButton)).isSelected,
        isTrue,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('AppTabBar renders glass pills without BackdropFilter and switches tabs', (
      tester,
    ) async {
      final controller = TabController(length: 3, vsync: const TestVSync());
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrapLiquidGlassApp(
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

      expect(find.byType(AppGlassSurface), findsNothing);
      expect(find.byType(BackdropFilter), findsNothing);
      expect(find.text('All'), findsOneWidget);
      expect(find.text('Manga'), findsOneWidget);

      await tester.tap(find.text('Manga'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(controller.index, 2);
      expect(tester.takeException(), isNull);
    });
  });

  group('Appbar and SliverAppbar in Liquid Glass', () {
    testWidgets('Appbar uses glass surface and glass back button without BlurEffect', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrapLiquidGlassApp(
          home: Scaffold(
            appBar: const Appbar(title: Text('Title')),
            body: const SizedBox.expand(),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(BlurEffect), findsNothing);
      expect(
        find.descendant(
          of: find.byType(Appbar),
          matching: find.byType(GlassIconButton),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('Bottom bar in Liquid Glass', () {
    testWidgets('renders one glass surface without MiuixGlassNavigationBar and tabs fire', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final paneKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        _wrapLiquidGlassApp(
          home: NaviPane(
            navigatorKey: paneKey,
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
            ],
            paneActions: const [],
            pageBuilder: (index) => ColoredBox(
              key: ValueKey('lg-page-$index'),
              color: Colors.white,
              child: Text('Body $index'),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      // No inner Miuix material bar and exactly one glass surface around it.
      expect(find.byType(miuix.MiuixGlassNavigationBar), findsNothing);
      final bar = find.byKey(const ValueKey('miuix-bottom-navigation-bar'));
      expect(bar, findsOneWidget);
      expect(
        find.ancestor(
          of: bar,
          matching: find.byType(MiuixLiquidGlassSurface),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(MiuixLiquidGlassSurface),
          matching: find.byType(MiuixLiquidGlassSurface),
        ),
        findsNothing,
      );

      // All labels stay visible as real Text widgets.
      for (final label in ['Home', 'Saved', 'Explore']) {
        expect(
          find.descendant(of: bar, matching: find.text(label)),
          findsOneWidget,
        );
      }

      // Hide-on-scroll motion/gating wrappers are preserved.
      for (final key in [
        'miuix-nav-capsule-motion',
        'miuix-nav-capsule-ignore',
        'miuix-nav-capsule-semantics',
      ]) {
        expect(find.byKey(ValueKey(key)), findsOneWidget);
      }

      // Tapping a label switches tab; tapping an icon switches tab back.
      await tester.tap(find.descendant(of: bar, matching: find.text('Saved')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      expect(find.text('Body 1'), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: bar,
          matching: find.byKey(const ValueKey('miuix-nav-item-icon-2')),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      expect(find.text('Body 2'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('AppSearchField in Liquid Glass', () {
    testWidgets('editable field renders GlassSearchBar and updates controller', (
      tester,
    ) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      final changes = <String>[];
      await tester.pumpWidget(
        _wrapLiquidGlassApp(
          miuixTheme: false,
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: AppSearchField(
                controller: controller,
                onChanged: changes.add,
                heroTag: 'lg-search-hero',
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(GlassSearchBar), findsOneWidget);
      expect(find.byType(MiuixSharedHero), findsOneWidget);

      await tester.enterText(find.byType(EditableText), 'glass');
      await tester.pump(const Duration(milliseconds: 250));
      expect(controller.text, 'glass');
      expect(changes, contains('glass'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('read-only entry fires onTap and renders trailing', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _wrapLiquidGlassApp(
          miuixTheme: false,
          home: Scaffold(
            body: AppSearchField(
              onTap: () => taps++,
              trailing: const Icon(Icons.tune),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byIcon(Icons.tune), findsOneWidget);
      expect(find.text('Search'), findsOneWidget);
      await tester.tap(find.text('Search'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(taps, 1);
      expect(tester.takeException(), isNull);
    });
  });
}
