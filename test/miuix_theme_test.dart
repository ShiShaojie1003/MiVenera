import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart' as miuix;
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/components.dart';
import 'package:venera/components/miuix_gradient_bar.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/app_page_route.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/foundation/cache_manager.dart';
import 'package:venera/foundation/local.dart';
import 'package:venera/foundation/sqlite_connection.dart';
import 'package:venera/pages/settings/settings_page.dart';
import 'package:venera/theme/miuix/miuix_page_transitions.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/translations.dart';

Widget _miuixNaviApp(
  ThemeData theme, {
  List<PaneActionEntry> paneActions = const [],
  Widget Function(int page)? pageBuilder,
}) {
  return MaterialApp(
    theme: theme,
    builder: (context, child) => miuix.MiuixTheme(
      data: miuix.MiuixThemeData(
        colors: miuix.miuixColorsFromSeed(
          seed: Theme.of(context).colorScheme.primary,
          dark: Theme.of(context).brightness == Brightness.dark,
        ),
        textStyles: miuix.defaultTextStyles(),
        brightness: Theme.of(context).brightness,
      ),
      child: child!,
    ),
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
      paneActions: paneActions,
      pageBuilder:
          pageBuilder ??
          (page) => ColoredBox(
            key: ValueKey('page-$page'),
            color: Colors.white,
            child: Center(child: Text('Page $page')),
          ),
      observer: NaviObserver(),
      navigatorKey: GlobalKey<NavigatorState>(),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory temporary;

  setUpAll(() async {
    temporary = Directory.systemTemp.createTempSync('miuix-style-');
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
    MiuixGradientBarDefaults.debugForceFallback = true;
    appdata.settings['language'] = 'en-US';
    appdata.settings['theme_mode'] = 'light';
    appdata.settings['color'] = 'blue';
    appdata.settings[kSystemStyleKey] = 'material';
    appdata.settings['deviceSpecificSettings'] = <String, dynamic>{};
    appdata.settings['comicSpecificSettings'] = <String, dynamic>{};
  });

  tearDown(() {
    MiuixGradientBarDefaults.debugForceFallback = false;
    appdata.settings[kSystemStyleKey] = 'material';
  });

  ThemeData miuixTheme({bool dark = false}) {
    return MiuixTheme.apply(
      ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.blue,
          brightness: dark ? Brightness.dark : Brightness.light,
        ),
      ),
    );
  }

  test('Miuix theme installs tokens and the Miuix page transition', () {
    appdata.settings[kSystemStyleKey] = 'miuix';
    expect(currentSystemStyle, AppSystemStyle.miuix);
    expect(isMiuixStyle, isTrue);

    final theme = miuixTheme();
    expect(theme.extension<MiuixTokens>(), isNotNull);
    expect(theme.splashFactory, NoSplash.splashFactory);
    expect(
      theme.pageTransitionsTheme.builders.values,
      everyElement(isA<MiuixPageTransitionsBuilder>()),
    );

    appdata.settings[kSystemStyleKey] = 'material';
    expect(currentSystemStyle, AppSystemStyle.material);
    expect(isMiuixStyle, isFalse);
  });

  test('system style defaults to Miuix and migrates the legacy value', () {
    // No stored value (fresh installs and tests that never set the key).
    appdata.settings[kSystemStyleKey] = null;
    expect(currentSystemStyle, AppSystemStyle.miuix);
    expect(isMiuixStyle, isTrue);
    expect(AppSystemStyle.fromValue(null), AppSystemStyle.miuix);

    // Current Miuix value.
    expect(AppSystemStyle.fromValue('miuix'), AppSystemStyle.miuix);
    expect(
      AppSystemStyle.fromValue(AppSystemStyle.miuix.value),
      AppSystemStyle.miuix,
    );

    // New MaterialDesign value and the legacy 'default' value both resolve to
    // the Material style.
    expect(AppSystemStyle.fromValue('material'), AppSystemStyle.material);
    expect(AppSystemStyle.fromValue('default'), AppSystemStyle.material);
    expect(AppSystemStyle.material.value, 'material');
    expect(AppSystemStyle.material.label, 'MaterialDesign');
    expect(AppSystemStyle.miuix.value, 'miuix');

    appdata.settings[kSystemStyleKey] = 'default';
    expect(currentSystemStyle, AppSystemStyle.material);
    expect(isMiuixStyle, isFalse);
  });

  test('HyperOS Miuix colors keep the neutral canvas and grouped surfaces', () {
    final dark = hyperOsMiuixColors(seed: Colors.blue, dark: true);
    expect(dark.background, const Color(0xFF000000));
    expect(dark.surface, const Color(0xFF000000));
    expect(dark.surfaceContainer, const Color(0xFF1C1C1E));
    expect(dark.surfaceContainerHigh, const Color(0xFF2C2C2E));
    expect(dark.surfaceContainerHighest, const Color(0xFF3A3A3C));

    final light = hyperOsMiuixColors(seed: Colors.blue, dark: false);
    expect(light.background, const Color(0xFFF2F2F7));
    expect(light.surface, const Color(0xFFF2F2F7));
    expect(light.surfaceContainer, const Color(0xFFFFFFFF));
    expect(light.surfaceContainerHigh, const Color(0xFFE5E5EA));
    expect(light.surfaceContainerHighest, const Color(0xFFD1D1D6));
  });

  testWidgets('Appearance shows a style selector and saves the Miuix choice', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: miuixTheme(),
        home: const SettingsPage(initialPage: 0),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('settings-category-0')));
    await tester.pumpAndSettle();

    final scrollable = find
        .descendant(
          of: find.byType(SmoothCustomScrollView),
          matching: find.byType(Scrollable),
        )
        .first;
    final materialCard = find.byKey(const ValueKey('system-style-material'));
    final miuixCard = find.byKey(const ValueKey('system-style-miuix'));
    await tester.scrollUntilVisible(materialCard, 200, scrollable: scrollable);
    await tester.pumpAndSettle();
    expect(materialCard, findsOneWidget);
    expect(miuixCard, findsOneWidget);
    expect(find.text('MaterialDesign'), findsOneWidget);
    expect(find.text('Miuix / HyperOS 4 style'), findsOneWidget);
    // System style is the first group, above Theme Mode.
    expect(
      tester.getTopLeft(find.text('System style')).dy,
      lessThan(tester.getTopLeft(find.text('Theme Mode')).dy),
    );
    // Miuix is the left/first option and MaterialDesign the right/second one.
    expect(
      tester.getCenter(miuixCard).dx,
      lessThan(tester.getCenter(materialCard).dx),
    );
    expect(
      find.textContaining('Miuix style brings HyperOS components'),
      findsNothing,
    );

    // Tapping the MaterialDesign card persists the new 'material' value.
    await tester.tap(materialCard);
    await tester.pumpAndSettle();
    expect(appdata.settings[kSystemStyleKey], 'material');
    expect(isMiuixStyle, isFalse);

    // Tapping the Miuix card persists 'miuix'.
    await tester.runAsync(() async {
      await tester.tap(miuixCard);
      await appdata.saveData(false);
    });
    await tester.pumpAndSettle();
    expect(appdata.settings[kSystemStyleKey], 'miuix');
    expect(isMiuixStyle, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Miuix navigation floats a glass capsule with a selected label', (
    tester,
  ) async {
    appdata.settings[kSystemStyleKey] = 'miuix';
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_miuixNaviApp(miuixTheme()));
    await tester.pumpAndSettle();

    final bar = find.byType(miuix.MiuixGlassNavigationBar);
    expect(bar, findsOneWidget);
    expect(find.byType(miuix.MiuixGlassTopAppBar), findsNothing);
    // The capsule blurs in real time instead of capturing the whole page
    // every frame, so the old per-frame backdrop capture must stay gone.
    expect(find.byType(miuix.MiuixLayerBackdropCapture), findsNothing);
    expect(tester.widget<miuix.MiuixGlassNavigationBar>(bar).backdrop, isNull);
    // The top bar keeps the current page title, and the floating capsule
    // repeats the label only for the selected destination.
    expect(find.text('Home'), findsNWidgets(2));
    expect(
      find.descendant(of: bar, matching: find.text('Home')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: bar, matching: find.text('Favorites')),
      findsNothing,
    );
    expect(
      find.descendant(of: bar, matching: find.text('Explore')),
      findsNothing,
    );
    expect(
      find.descendant(of: bar, matching: find.text('Categories')),
      findsNothing,
    );

    final rect = tester.getRect(bar);
    final pageRect = tester.getRect(find.byKey(const ValueKey('page-0')));
    final pageContext = tester.element(find.byKey(const ValueKey('page-0')));
    expect(rect.height, 64);
    expect(rect.left, closeTo(14, 0.5));
    expect(rect.right, closeTo(400 - 14, 0.5));
    expect(rect.bottom, closeTo(800 - 12, 0.5));
    expect(rect.width, lessThanOrEqualTo(440));

    // Both the gradient-blur top bar and the floating capsule are overlaid on
    // the content instead of reserving Column slots, so the page spans the
    // whole pane and scrolls beneath both.
    expect(find.byType(MiuixGradientTopBar), findsOneWidget);
    expect(pageRect.top, 0);
    expect(pageRect.bottom, 800);
    expect(pageRect.height, 800);
    expect(rect.top, greaterThan(pageRect.top));
    expect(rect.bottom, lessThanOrEqualTo(pageRect.bottom));
    expect(find.text('Page 0'), findsOneWidget);
    expect(find.text('Page 1'), findsNothing);

    // Pages still receive the bar footprint through MediaQuery so their first
    // scrollable item starts below the gradient-blur top bar.
    expect(
      MediaQuery.paddingOf(pageContext).top,
      MiuixGradientBarDefaults.barHeight +
          MiuixRollingHeaderDefaults.titleExtent,
      reason:
          'content MediaQuery must reserve the action row and rolling-title band',
    );

    // Scrollable pages must be told to keep their last item above the floating
    // capsule: the page's effective bottom padding includes the bar footprint.
    expect(
      MediaQuery.paddingOf(pageContext).bottom,
      greaterThanOrEqualTo(76),
      reason: 'content MediaQuery must reserve the floating bar footprint',
    );

    await tester.tap(
      find.descendant(of: bar, matching: find.byIcon(Icons.favorite_outline)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Page 1'), findsOneWidget);
    expect(find.text('Page 0'), findsNothing);
    // The pill and the single visible bar label move to the new destination.
    expect(tester.widget<miuix.MiuixGlassNavigationBar>(bar).selectedIndex, 1);
    expect(find.descendant(of: bar, matching: find.text('Home')), findsNothing);
    expect(
      find.descendant(of: bar, matching: find.text('Favorites')),
      findsOneWidget,
    );
    expect(find.text('Favorites'), findsNWidgets(2));
    expect(
      MediaQuery.paddingOf(
        tester.element(find.byKey(const ValueKey('page-1'))),
      ).bottom,
      greaterThanOrEqualTo(76),
    );
    expect(
      MediaQuery.paddingOf(
        tester.element(find.byKey(const ValueKey('page-1'))),
      ).top,
      MiuixGradientBarDefaults.barHeight +
          MiuixRollingHeaderDefaults.titleExtent,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Miuix floating capsule is centered and capped at 440px', (
    tester,
  ) async {
    appdata.settings[kSystemStyleKey] = 'miuix';
    // 600px is the widest layout that still uses the mobile app bar.
    tester.view.physicalSize = const Size(600, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_miuixNaviApp(miuixTheme()));
    await tester.pumpAndSettle();

    final bar = find.byType(miuix.MiuixGlassNavigationBar);
    expect(bar, findsOneWidget);
    final rect = tester.getRect(bar);
    expect(rect.height, 64);
    expect(rect.width, closeTo(440, 0.5));
    expect(rect.left, closeTo(80, 0.5));
    expect(rect.right, closeTo(520, 0.5));
    expect(rect.bottom, closeTo(788, 0.5));
    expect(find.byType(miuix.MiuixLayerBackdropCapture), findsNothing);
    expect(tester.widget<miuix.MiuixGlassNavigationBar>(bar).backdrop, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Miuix top bar is a fading blur band under the status bar', (
    tester,
  ) async {
    appdata.settings[kSystemStyleKey] = 'miuix';
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 24);
    addTearDown(tester.view.reset);

    var pageTaps = 0;
    var actionTaps = 0;
    await tester.pumpWidget(
      _miuixNaviApp(
        miuixTheme(),
        paneActions: [
          PaneActionEntry(
            label: 'Search',
            icon: Icons.search,
            onTap: () => actionTaps++,
          ),
        ],
        pageBuilder: (page) => GestureDetector(
          key: ValueKey('page-$page'),
          behavior: HitTestBehavior.opaque,
          onTap: () => pageTaps++,
          child: const SizedBox.expand(child: ColoredBox(color: Colors.white)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    const barHeight = MiuixGradientBarDefaults.barHeight;
    const titleExtent = MiuixRollingHeaderDefaults.titleExtent;
    const overhang = MiuixGradientBarDefaults.overhang;
    final topBar = find.byType(MiuixGradientTopBar);
    expect(topBar, findsOneWidget);
    final topBarRect = tester.getRect(topBar);
    // The band starts at the very top: status bar + action row + title band +
    // fade overhang.
    expect(topBarRect.top, 0);
    expect(topBarRect.left, 0);
    expect(topBarRect.right, 400);
    expect(
      topBarRect.height,
      closeTo(24 + barHeight + titleExtent + overhang, 0.5),
    );

    // Title and actions stay clear: the actions sit in the row below the status
    // bar while the expanded title is left-aligned in the title band below it.
    final title = find.descendant(of: topBar, matching: find.text('Home'));
    expect(title, findsOneWidget);
    final titleRect = tester.getRect(title);
    expect(titleRect.top, greaterThanOrEqualTo(24 + barHeight));
    expect(titleRect.center.dy, closeTo(24 + barHeight + titleExtent / 2, 2));
    expect(titleRect.left, closeTo(24, 1.5));
    expect(
      find.descendant(of: topBar, matching: find.byIcon(Icons.search)),
      findsOneWidget,
    );

    // The page fills the pane and reads the status bar plus the bar row as its
    // top inset, so its first item is never covered by the bar.
    final pageRect = tester.getRect(find.byKey(const ValueKey('page-0')));
    expect(pageRect.top, 0);
    expect(pageRect.height, 800);
    expect(
      MediaQuery.paddingOf(
        tester.element(find.byKey(const ValueKey('page-0'))),
      ).top,
      closeTo(24 + barHeight + titleExtent, 0.5),
    );

    final backdrop = find.byType(MiuixGradientBarBackdrop);
    expect(backdrop, findsOneWidget);
    final filters = tester
        .widgetList<BackdropFilter>(
          find.descendant(of: backdrop, matching: find.byType(BackdropFilter)),
        )
        .toList();
    expect(filters.length, 1);
    expect(
      filters.first.filter,
      ui.ImageFilter.blur(
        sigmaX: MiuixGradientBarDefaults.blurSigma,
        sigmaY: MiuixGradientBarDefaults.blurSigma,
        tileMode: ui.TileMode.mirror,
      ),
    );
    expect(
      find.descendant(of: backdrop, matching: find.byType(ShaderMask)),
      findsOneWidget,
    );
    expect(MiuixGradientBarDefaults.blurHold, .55);
    final tint =
        tester
                .widget<DecoratedBox>(
                  find.descendant(
                    of: backdrop,
                    matching: find.byType(DecoratedBox),
                  ),
                )
                .decoration
            as BoxDecoration;
    final gradient = tint.gradient! as LinearGradient;
    expect(gradient.stops, [0, .45, .58, .72, .86, 1]);
    expect(
      gradient.colors.first.a,
      closeTo(MiuixGradientBarDefaults.tintAlpha, .001),
    );
    expect(gradient.colors.last.a, 0);

    // Only actions take touches from the overlay: taps on the title and on the
    // fade overhang below the bar row reach the page instead.
    await tester.tapAt(tester.getCenter(title));
    await tester.pump();
    expect(pageTaps, 1);
    await tester.tapAt(const Offset(200, 24 + barHeight + overhang / 2));
    await tester.pump();
    expect(pageTaps, 2);
    await tester.tap(
      find.descendant(of: topBar, matching: find.byIcon(Icons.search)),
    );
    await tester.pumpAndSettle();
    expect(actionTaps, 1);
    expect(pageTaps, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Miuix page transition slides the incoming page in', (
    tester,
  ) async {
    appdata.settings[kSystemStyleKey] = 'miuix';
    await tester.pumpWidget(
      MaterialApp(
        theme: miuixTheme(),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const Scaffold(
                        body: Center(child: Text('Second page')),
                      ),
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final offsets = tester
        .widgetList<FractionalTranslation>(find.byType(FractionalTranslation))
        .map((widget) => widget.translation.dx);
    expect(offsets.any((dx) => dx > 0 && dx < 1), isTrue);
    expect(find.text('Second page'), findsOneWidget);

    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'AppPageRoute transition override keeps Miuix side push with predictive back',
    (tester) async {
      final previous = appdata.settings['enablePredictiveBack'];
      appdata.settings[kSystemStyleKey] = 'miuix';
      appdata.settings['enablePredictiveBack'] = true;
      addTearDown(() => appdata.settings['enablePredictiveBack'] = previous);

      await tester.pumpWidget(
        MaterialApp(
          theme: miuixTheme(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      AppPageRoute<void>(
                        pageTransitionsBuilder:
                            const MiuixPageTransitionsBuilder(),
                        builder: (_) => const Scaffold(
                          body: Center(child: Text('Settings')),
                        ),
                      ),
                    );
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final offsets = tester
          .widgetList<FractionalTranslation>(find.byType(FractionalTranslation))
          .map((widget) => widget.translation.dx);
      expect(offsets.any((dx) => dx > 0 && dx < 1), isTrue);
      expect(find.text('Settings'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
}
