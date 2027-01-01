import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart' as miuix;
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/liquid_glass/liquid_glass_bootstrap.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/foundation/home_layout.dart';
import 'package:venera/pages/main_page.dart';
import 'package:venera/theme/miuix/miuix_motion_coordinator.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/translations.dart';

/// Regression coverage for system dark-mode switches in the Liquid Glass shell.
///
/// The MaterialApp builder mirrors `MyApp` (Miuix theme + motion scope +
/// LiquidGlassBootstrap.wrap with a brightness resolver) so the animated
/// theme transition runs over the shared rolling header, capsule rows and
/// floating bottom bar exactly as in the app.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await AppTranslation.init();
  });

  setUp(() {
    appdata.settings['systemStyle'] = 'liquidGlass';
    appdata.settings['language'] = 'en-US';
    appdata.settings['theme_mode'] = 'system';
    appdata.settings['holidayEffects'] = false;
    appdata.settings['dismissedHoliday'] = '';
    appdata.settings['webdav'] = null;
    appdata.settings['batteryOptimizationPrompted'] = true;
    appdata.settings['initialPage'] = 0;
    appdata.settings['homeSections'] = [
      for (final section in kHomeSections)
        {'id': section.id, 'visible': false},
    ];
  });

  tearDown(() {
    appdata.settings['systemStyle'] = 'miuix';
  });

  testWidgets('system dark mode switch keeps the Liquid Glass shell building', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    App.mainNavigatorKey = App.rootNavigatorKey;

    ThemeData buildTheme(Brightness brightness) => MiuixTheme.apply(
      ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.blue,
          brightness: brightness,
        ),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: App.rootNavigatorKey,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: ThemeMode.system,
        builder: (context, child) {
          final brightness = Theme.of(context).brightness;
          final result = miuix.MiuixTheme(
            data: miuix.MiuixThemeData(
              colors: hyperOsMiuixColors(
                seed: Theme.of(context).colorScheme.primary,
                dark: brightness == Brightness.dark,
              ),
              textStyles: miuix.defaultTextStyles(),
              brightness: brightness,
            ),
            child: MiuixMotionScope(
              child: LiquidGlassBootstrap.wrap(
                child!,
                brightnessResolver: Theme.maybeBrightnessOf,
              ),
            ),
          );
          return Material(color: Colors.transparent, child: result);
        },
        home: const MainPage(),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(tester.takeException(), isNull);
    expect(find.byType(MainPage), findsOneWidget);

    for (final next in [Brightness.dark, Brightness.light]) {
      tester.platformDispatcher.platformBrightnessTestValue = next;
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(tester.takeException(), isNull);
      expect(find.byType(MainPage), findsOneWidget);
    }

    await tester.pumpWidget(const SizedBox());
  });
}
