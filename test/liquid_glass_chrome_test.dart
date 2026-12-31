import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart' as miuix;
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/components.dart';
import 'package:venera/components/miuix_gradient_bar.dart';
import 'package:venera/components/liquid_glass/liquid_glass_bootstrap.dart';
import 'package:venera/components/liquid_glass/miuix_liquid_glass_surface.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/theme/miuix/miuix_shared_motion.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/translations.dart';

Widget _wrapLiquidGlassApp({required Widget home, bool miuixTheme = true}) {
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

    testWidgets(
      'disabled circle button passes null onPressed and ignores taps',
      (tester) async {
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
      },
    );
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
      expect(
        tester.widget<GlassButton>(find.byType(GlassButton)).surfaceStyle,
        GlassSurfaceStyle.solid,
      );
      expect(
        tester.widget<GlassButton>(find.byType(GlassButton)).isSelected,
        isFalse,
      );
      await tester.tap(find.text('Completed'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(selected, isTrue);
      expect(
        tester.widget<GlassButton>(find.byType(GlassButton)).isSelected,
        isTrue,
      );
      // The chip itself never mounts refraction/blur for its solid surface.
      expect(
        find.descendant(
          of: find.byType(AppGlassChip),
          matching: find.byType(AdaptiveGlass),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(AppGlassChip),
          matching: find.byType(BackdropFilter),
        ),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'AppTabBar renders glass pills without BackdropFilter and switches tabs',
      (tester) async {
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
      },
    );
  });

  group('Appbar and SliverAppbar in Liquid Glass', () {
    testWidgets(
      'Appbar top bar scopes controls to solid beneath one glass platter',
      (tester) async {
        var taps = 0;
        await tester.pumpWidget(
          _wrapLiquidGlassApp(
            home: Scaffold(
              appBar: Appbar(
                title: const Text('Title'),
                actions: [
                  AppGlassCircleButton(
                    key: const ValueKey('lg-appbar-action'),
                    icon: Icons.refresh,
                    tooltip: 'Refresh',
                    size: 40,
                    iconSize: 20,
                    onPressed: () => taps++,
                  ),
                ],
              ),
              body: const SizedBox.expand(),
            ),
          ),
        );
        await tester.pump();

        expect(find.byType(BlurEffect), findsNothing);
        // Edge-to-edge bars use the borderless progressive gradient rather
        // than a refractive platter whose shader paints a rectangular rim.
        expect(
          find.descendant(
            of: find.byType(Appbar),
            matching: find.byType(MiuixLiquidGlassSurface),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: find.byType(Appbar),
            matching: find.byType(MiuixGradientBarBackdrop),
          ),
          findsOneWidget,
        );
        final backButton = find.descendant(
          of: find.byType(Appbar),
          matching: find.byType(GlassIconButton),
        );
        expect(backButton, findsNWidgets(2));
        final action = find.descendant(
          of: find.byKey(const ValueKey('lg-appbar-action')),
          matching: find.byType(GlassIconButton),
        );
        expect(action, findsOneWidget);
        expect(
          tester.getSize(find.byKey(const ValueKey('lg-appbar-action'))),
          const Size(40, 40),
        );

        // Neither the back button nor the action runs its own refraction inside
        // the refractive top bar platter.
        for (final button in [backButton.first, action]) {
          expect(
            find
                .ancestor(
                  of: button,
                  matching: find.byType(InheritedGlassSurfaceStyle),
                )
                .evaluate()
                .any(
                  (element) =>
                      (element.widget as InheritedGlassSurfaceStyle)
                          .surfaceStyle ==
                      GlassSurfaceStyle.solid,
                ),
            isTrue,
          );
          expect(
            find.descendant(of: button, matching: find.byType(AdaptiveGlass)),
            findsNothing,
          );
          expect(
            find.descendant(of: button, matching: find.byType(BackdropFilter)),
            findsNothing,
          );
        }

        await tester.tap(action);
        await tester.pump(const Duration(milliseconds: 50));
        expect(taps, 1);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'SliverAppbar scopes its leading control to solid glass styling',
      (tester) async {
        await tester.pumpWidget(
          _wrapLiquidGlassApp(
            home: Scaffold(
              body: CustomScrollView(
                slivers: [
                  SliverAppbar(
                    title: const Text('Title'),
                    leading: AppGlassCircleButton(
                      icon: Icons.menu,
                      tooltip: 'Menu',
                      size: 40,
                      onPressed: () {},
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pump();

        final button = find.descendant(
          of: find.byType(SliverAppbar),
          matching: find.byType(GlassIconButton),
        );
        expect(button, findsOneWidget);
        expect(
          find
              .ancestor(
                of: button,
                matching: find.byType(InheritedGlassSurfaceStyle),
              )
              .evaluate()
              .any(
                (element) =>
                    (element.widget as InheritedGlassSurfaceStyle)
                        .surfaceStyle ==
                    GlassSurfaceStyle.solid,
              ),
          isTrue,
        );
        expect(
          find.descendant(of: button, matching: find.byType(AdaptiveGlass)),
          findsNothing,
        );
        expect(
          find.descendant(of: button, matching: find.byType(BackdropFilter)),
          findsNothing,
        );
        expect(
          find.descendant(
            of: find.byType(SliverAppbar),
            matching: find.byType(MiuixLiquidGlassSurface),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: find.byType(SliverAppbar),
            matching: find.byType(MiuixGradientBarBackdrop),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('MiuixSearchHeroSurface in Liquid Glass', () {
    testWidgets('solid fallback under reduce transparency mounts no blur', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrapLiquidGlassApp(
          miuixTheme: false,
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(highContrast: true),
              child: const Scaffold(
                body: Center(
                  child: SizedBox(
                    width: 42,
                    child: MiuixSearchHeroSurface(progress: 0),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(AppGlassSurface), findsOneWidget);
      expect(find.byType(AdaptiveGlass), findsNothing);
      expect(find.byType(BackdropFilter), findsNothing);
      expect(
        tester.widget<AppGlassSurface>(find.byType(AppGlassSurface)).blur,
        0,
      );
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('Miuix search hero keeps its legacy AppGlassSurface', (
    tester,
  ) async {
    appdata.settings[kSystemStyleKey] = 'miuix';
    await tester.pumpWidget(
      _wrapLiquidGlassApp(
        home: const Scaffold(
          body: Center(
            child: SizedBox(
              width: 42,
              child: MiuixSearchHeroSurface(progress: 0),
            ),
          ),
        ),
      ),
    );
    expect(find.byType(AppGlassSurface), findsOneWidget);
    expect(find.byType(AdaptiveGlass), findsNothing);
    expect(
      tester.widget<AppGlassSurface>(find.byType(AppGlassSurface)).blur,
      greaterThan(0),
    );
    expect(tester.takeException(), isNull);
  });

  group('Bottom bar in Liquid Glass', () {
    testWidgets(
      'renders one glass surface without MiuixGlassNavigationBar and tabs fire',
      (tester) async {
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

        // The upstream tab bar owns its one glass layer; no nested custom surface.
        expect(find.byType(miuix.MiuixGlassNavigationBar), findsNothing);
        expect(find.byType(GlassTabBar), findsOneWidget);
        final bar = find.byKey(const ValueKey('miuix-bottom-navigation-bar'));
        expect(bar, findsOneWidget);
        expect(
          find.ancestor(
            of: bar,
            matching: find.byType(MiuixLiquidGlassSurface),
          ),
          findsNothing,
        );

        // All labels stay visible as real Text widgets.
        for (final label in ['Home', 'Saved', 'Explore']) {
          expect(
            find.descendant(of: bar, matching: find.text(label)),
            findsWidgets,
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
        await tester.tap(
          find.descendant(of: bar, matching: find.text('Saved')).first,
        );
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
      },
    );
  });

  group('AppSearchField in Liquid Glass', () {
    testWidgets(
      'editable field renders the shared glass surface and updates controller',
      (tester) async {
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

        expect(find.byType(GlassSearchBar), findsNothing);
        expect(find.byType(MiuixLiquidGlassSurface), findsOneWidget);
        expect(find.byType(MiuixSharedHero), findsOneWidget);
        final field = tester.widget<TextField>(find.byType(TextField));
        expect(field.decoration!.filled, isFalse);
        expect(field.decoration!.fillColor, Colors.transparent);

        await tester.enterText(find.byType(EditableText), 'glass');
        await tester.pump(const Duration(milliseconds: 250));
        expect(controller.text, 'glass');
        expect(changes, contains('glass'));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('read-only entry fires onTap and renders trailing', (
      tester,
    ) async {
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
