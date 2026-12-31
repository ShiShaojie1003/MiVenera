import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart' as fm;
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/components.dart';
import 'package:venera/components/miuix_gradient_bar.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/pages/explore_page.dart';
import 'package:venera/pages/reader/reader_glass.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/translations.dart';

Widget _wrap(
  Widget child, {
  bool highContrast = false,
  bool reduceTransparencyScope = false,
}) {
  final base = ThemeData(
    colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
  );
  Widget result = MediaQuery(
    data: MediaQueryData(highContrast: highContrast),
    child: child,
  );
  if (reduceTransparencyScope) {
    result = GlassAccessibilityScope(reduceTransparency: true, child: result);
  }
  return MaterialApp(
    theme: MiuixTheme.apply(base),
    home: Scaffold(body: result),
  );
}

Widget _shell({required Widget page, required bool dark}) {
  final navigator = GlobalKey<NavigatorState>();
  App.mainNavigatorKey = navigator;
  return MaterialApp(
    navigatorKey: App.rootNavigatorKey,
    theme: MiuixTheme.apply(
      ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.blue,
          brightness: dark ? Brightness.dark : Brightness.light,
        ),
      ),
    ),
    builder: (context, child) => fm.MiuixTheme(
      data: fm.MiuixThemeData(
        colors: hyperOsMiuixColors(
          seed: Theme.of(context).colorScheme.primary,
          dark: Theme.of(context).brightness == Brightness.dark,
        ),
        textStyles: fm.defaultTextStyles(),
        brightness: Theme.of(context).brightness,
      ),
      child: child!,
    ),
    home: NaviPane(
      navigatorKey: navigator,
      observer: NaviObserver(),
      paneItems: [
        PaneItemEntry(
          label: 'Browse',
          icon: Icons.explore_outlined,
          activeIcon: Icons.explore,
        ),
      ],
      paneActions: const [],
      miuixHeaderExtent: (page) => 52,
      pageBuilder: (_) => page,
    ),
  );
}

void main() {
  late Directory dataDir;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    dataDir = Directory.systemTemp.createTempSync('lg-content-fallbacks-');
    App.dataPath = dataDir.path;
    await AppTranslation.init();
  });

  setUp(() {
    MiuixGradientBarDefaults.debugForceFallback = true;
    appdata.settings['systemStyle'] = AppSystemStyle.liquidGlass.value;
    appdata.settings['language'] = 'en-US';
    appdata.settings['explore_pages'] = <String>[];
  });

  tearDownAll(() async {
    MiuixGradientBarDefaults.debugForceFallback = false;
    for (var attempt = 0; attempt < 20; attempt++) {
      try {
        dataDir.deleteSync(recursive: true);
        return;
      } on FileSystemException {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }
    dataDir.deleteSync(recursive: true);
  });

  group('MiuixGradientBarBackdrop content fallback', () {
    testWidgets('Liquid high contrast paints a flat band without any blur', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const SizedBox(
            width: 300,
            height: 100,
            child: MiuixGradientBarBackdrop(color: Colors.white),
          ),
          highContrast: true,
        ),
      );

      expect(
        find.byKey(const ValueKey('miuix-gradient-bar-flat-fallback')),
        findsOneWidget,
      );
      expect(find.byType(BackdropFilter), findsNothing);
      expect(find.byType(ShaderMask), findsNothing);
      final flat = tester.widget<DecoratedBox>(
        find.byKey(const ValueKey('miuix-gradient-bar-flat-fallback')),
      );
      final gradient =
          (flat.decoration as BoxDecoration).gradient! as LinearGradient;
      expect(gradient.colors.first.a, 1);
    });

    testWidgets(
      'Liquid GlassAccessibilityData reduceTransparency drops the blur',
      (tester) async {
        await tester.pumpWidget(
          _wrap(
            const SizedBox(
              width: 300,
              height: 100,
              child: MiuixGradientBarBackdrop(color: Colors.white),
            ),
            reduceTransparencyScope: true,
          ),
        );

        expect(
          find.byKey(const ValueKey('miuix-gradient-bar-flat-fallback')),
          findsOneWidget,
        );
        expect(find.byType(BackdropFilter), findsNothing);
        expect(find.byType(ShaderMask), findsNothing);
      },
    );

    testWidgets('Miuix keeps the original progressive blur band', (
      tester,
    ) async {
      appdata.settings['systemStyle'] = AppSystemStyle.miuix.value;
      await tester.pumpWidget(
        _wrap(
          const SizedBox(
            width: 300,
            height: 100,
            child: MiuixGradientBarBackdrop(color: Colors.white),
          ),
          highContrast: true,
        ),
      );

      expect(
        find.byKey(const ValueKey('miuix-gradient-bar-flat-fallback')),
        findsNothing,
      );
      expect(find.byType(BackdropFilter), findsOneWidget);
      expect(find.byType(ShaderMask), findsOneWidget);
    });
  });

  group('ReaderGlassTopFade', () {
    testWidgets('Liquid omits the raw backdrop blur but keeps the scrim', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(const SizedBox.expand(child: ReaderGlassTopFade())),
      );

      expect(find.byType(BackdropFilter), findsNothing);
      expect(find.byType(ShaderMask), findsNothing);
      expect(
        find.descendant(
          of: find.byType(ReaderGlassTopFade),
          matching: find.byType(DecoratedBox),
        ),
        findsWidgets,
      );
    });

    testWidgets('Miuix keeps the blurred top fade', (tester) async {
      appdata.settings['systemStyle'] = AppSystemStyle.miuix.value;
      await tester.pumpWidget(
        _wrap(const SizedBox.expand(child: ReaderGlassTopFade())),
      );

      expect(find.byType(BackdropFilter), findsOneWidget);
      expect(find.byType(ShaderMask), findsOneWidget);
    });

    testWidgets('Material keeps the blurred top fade', (tester) async {
      appdata.settings['systemStyle'] = AppSystemStyle.material.value;
      await tester.pumpWidget(
        _wrap(const SizedBox.expand(child: ReaderGlassTopFade())),
      );

      expect(find.byType(BackdropFilter), findsOneWidget);
      expect(find.byType(ShaderMask), findsOneWidget);
    });

    testWidgets('reduced transparency drops the blur on Miuix', (tester) async {
      appdata.settings['systemStyle'] = AppSystemStyle.miuix.value;
      await tester.pumpWidget(
        _wrap(
          const SizedBox.expand(child: ReaderGlassTopFade()),
          highContrast: true,
        ),
      );

      expect(find.byType(BackdropFilter), findsNothing);
      expect(find.byType(ShaderMask), findsNothing);
    });
  });

  group('Explore liquid content card', () {
    testWidgets('Liquid empty state uses a flat matte card, not blur glass', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_shell(page: const ExplorePage(), dark: false));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 50));

      final matte = find.byKey(const ValueKey('explore-liquid-matte-surface'));
      expect(matte, findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ExplorePage),
          matching: find.byType(AppGlassSurface),
        ),
        findsNothing,
      );
      expect(
        find.descendant(of: matte, matching: find.byType(BackdropFilter)),
        findsNothing,
      );
      expect(
        find.descendant(of: matte, matching: find.byType(ShaderMask)),
        findsNothing,
      );
      final decoration =
          tester.widget<DecoratedBox>(matte).decoration as BoxDecoration;
      expect(decoration.color, isNotNull);
      expect(decoration.color!.a, 1);
    });

    testWidgets('Miuix empty state keeps the original glass card', (
      tester,
    ) async {
      appdata.settings['systemStyle'] = AppSystemStyle.miuix.value;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_shell(page: const ExplorePage(), dark: false));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 50));

      expect(
        find.byKey(const ValueKey('explore-liquid-matte-surface')),
        findsNothing,
      );
      final glass = find.descendant(
        of: find.byType(ExplorePage),
        matching: find.byType(AppGlassSurface),
      );
      expect(glass, findsOneWidget);
      expect(tester.widget<AppGlassSurface>(glass).blur, 20);
      expect(
        find.descendant(of: glass, matching: find.byType(BackdropFilter)),
        findsOneWidget,
      );
    });
  });
}
