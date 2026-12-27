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
import 'package:venera/pages/settings/settings_page.dart';
import 'package:venera/theme/miuix/miuix_page_transitions.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/translations.dart';

Widget _miuixNaviApp(ThemeData theme) {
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
      paneActions: const [],
      pageBuilder: (page) => ColoredBox(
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
    appdata.settings['language'] = 'en-US';
    appdata.settings['theme_mode'] = 'light';
    appdata.settings['color'] = 'blue';
    appdata.settings[kSystemStyleKey] = 'default';
    appdata.settings['deviceSpecificSettings'] = <String, dynamic>{};
    appdata.settings['comicSpecificSettings'] = <String, dynamic>{};
  });

  tearDown(() {
    appdata.settings[kSystemStyleKey] = 'default';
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

    appdata.settings[kSystemStyleKey] = 'default';
    expect(currentSystemStyle, AppSystemStyle.defaultStyle);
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
    final defaultCard = find.byKey(const ValueKey('system-style-default'));
    final miuixCard = find.byKey(const ValueKey('system-style-miuix'));
    await tester.scrollUntilVisible(miuixCard, 200, scrollable: scrollable);
    await tester.pumpAndSettle();
    expect(defaultCard, findsOneWidget);
    expect(miuixCard, findsOneWidget);
    expect(find.text('Default style'), findsOneWidget);
    expect(find.text('Miuix / HyperOS 4 style'), findsOneWidget);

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
    expect(find.byType(miuix.MiuixLayerBackdropCapture), findsOneWidget);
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
    final captureRect = tester.getRect(
      find.byType(miuix.MiuixLayerBackdropCapture),
    );
    final pageRect = tester.getRect(find.byKey(const ValueKey('page-0')));
    final pageContext = tester.element(find.byKey(const ValueKey('page-0')));
    expect(rect.height, 64);
    expect(rect.left, closeTo(14, 0.5));
    expect(rect.right, closeTo(400 - 14, 0.5));
    expect(rect.bottom, closeTo(800 - 12, 0.5));
    expect(rect.width, lessThanOrEqualTo(440));

    // The capsule is overlaid on the content instead of reserving a 64px
    // Column slot, so the page extends beneath it.
    expect(captureRect.top, 48);
    expect(captureRect.bottom, 800);
    expect(pageRect.top, captureRect.top);
    expect(pageRect.bottom, captureRect.bottom);
    expect(pageRect.height, 800 - 48);
    expect(rect.top, greaterThan(pageRect.top));
    expect(rect.bottom, lessThanOrEqualTo(pageRect.bottom));
    expect(find.text('Page 0'), findsOneWidget);
    expect(find.text('Page 1'), findsNothing);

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
    final captureRect = tester.getRect(
      find.byType(miuix.MiuixLayerBackdropCapture),
    );
    expect(captureRect.left, 0);
    expect(captureRect.right, 600);
    expect(captureRect.top, 48);
    expect(captureRect.bottom, 800);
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
}
