import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/components.dart';
import 'package:venera/components/liquid_glass/liquid_glass_bootstrap.dart';
import 'package:venera/components/liquid_glass/liquid_glass_helpers.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/main.dart' as app_main;
import 'package:venera/pages/settings/settings_page.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/translations.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Lets real file IO (`appdata.saveData`) finish and drains fake_async retry
/// timers (the 20ms `_isSavingData` wait loop) so no timer survives teardown.
Future<void> _flushSaves(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

bool _blocksRefraction(Widget widget) =>
    widget is InheritedLiquidGlass && widget.avoidsRefraction;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory temp;
  var previousBackgroundTask = false;

  setUpAll(() async {
    await AppTranslation.init();
    temp = Directory.systemTemp.createTempSync('venera-lg-settings-');
    App.dataPath = temp.path;
    App.cachePath = '${temp.path}/cache';
    await appdata.init();
  });

  setUp(() {
    appdata.settings['language'] = 'en-US';
    appdata.settings['theme_mode'] = 'light';
    appdata.settings['color'] = 'system';
    appdata.settings[kSystemStyleKey] = AppSystemStyle.liquidGlass.value;
    appdata.settings['deviceSpecificSettings'] = <String, dynamic>{};
    appdata.settings['comicSpecificSettings'] = <String, dynamic>{};
    appdata.settings['readerMode'] = 'galleryLeftToRight';
    appdata.settings['holidayEffects'] = true;
    appdata.settings['enableDoubleTapToZoom'] = false;
    appdata.settings['readerScreenPicNumberForLandscape'] = 1;
    previousBackgroundTask = App.isBackgroundTask;
    // Use synchronous file persistence inside fake_async tests so
    // `appdata.saveData()` never parks on real IO + a 20ms fake retry timer.
    App.isBackgroundTask = true;
  });

  tearDown(() {
    App.isBackgroundTask = previousBackgroundTask;
    appdata.settings[kSystemStyleKey] = AppSystemStyle.material.value;
  });

  tearDownAll(() {
    if (temp.existsSync()) {
      temp.deleteSync(recursive: true);
    }
  });

  Widget wrap(Widget home) {
    final theme = app_main.getTheme(Colors.blue, null, null, Brightness.light);
    return LiquidGlassBootstrap.wrap(
      MaterialApp(
        navigatorKey: App.rootNavigatorKey,
        theme: theme,
        locale: const Locale('en', 'US'),
        supportedLocales: const [Locale('en', 'US')],
        home: home,
      ),
    );
  }

  group('Liquid Glass settings controls', () {
    testWidgets(
      'systemStyle=liquidGlass activates isLiquidGlassStyle and solid cards',
      (tester) async {
        expect(isLiquidGlassStyle, isTrue);
        expect(isMiuixStyle, isTrue);
        expect(kLiquidGlassCardSurfaceStyle, GlassSurfaceStyle.solid);

        await tester.pumpWidget(
          wrap(
            Scaffold(
              body: Center(
                child: GlassContainer.card(
                  surfaceStyle: kLiquidGlassCardSurfaceStyle,
                  child: Builder(
                    builder: (context) => Text(
                      InheritedGlassSurfaceStyle.maybeOf(context)?.name ??
                          'missing',
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await _settle(tester);
        expect(find.text('solid'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'ReaderSettings renders GlassSwitch inside non-refraction cards and toggles',
      (tester) async {
        tester.view.physicalSize = const Size(1000, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        var switchCallbacks = 0;
        await tester.pumpWidget(
          wrap(
            Scaffold(
              body: ReaderSettings(
                section: 'Gesture settings',
                onChanged: (key) {
                  if (key == 'enableDoubleTapToZoom') switchCallbacks++;
                },
              ),
            ),
          ),
        );
        await _settle(tester);

        expect(isLiquidGlassStyle, isTrue);

        final tileFinder = find.ancestor(
          of: find.text('Double tap to zoom'),
          matching: find.byType(ListTile),
        );
        expect(tileFinder, findsOneWidget);
        // The _SwitchSetting row uses GlassSwitch instead of Material Switch.
        expect(
          find.descendant(of: tileFinder, matching: find.byType(Switch)),
          findsNothing,
        );
        final glassSwitchInTile = find.descendant(
          of: tileFinder,
          matching: find.byType(GlassSwitch),
        );
        expect(glassSwitchInTile, findsOneWidget);

        // The enclosing cards must not set avoidsRefraction (no nested glass).
        final refractiveBlockers = find.ancestor(
          of: glassSwitchInTile,
          matching: find.byWidgetPredicate(_blocksRefraction),
        );
        expect(refractiveBlockers, findsNothing);

        // Programmatic onChanged persists the setting and invokes onChanged
        // (after `appdata.saveData()`, which does real file IO).
        final initialValue =
            appdata.settings['enableDoubleTapToZoom'] as bool? ?? false;
        final switchWidget = tester.widget<GlassSwitch>(glassSwitchInTile);
        expect(switchWidget.value, initialValue);
        expect(switchWidget.onChanged, isNotNull);
        await tester.runAsync(() async {
          switchWidget.onChanged!(!initialValue);
          for (var i = 0; i < 40 && switchCallbacks == 0; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 50));
          }
        });
        await tester.pump();
        expect(appdata.settings['enableDoubleTapToZoom'], !initialValue);
        expect(switchCallbacks, greaterThanOrEqualTo(1));

        // Pointer tap on GlassSwitch also toggles back to the initial value.
        await tester.ensureVisible(glassSwitchInTile);
        await _settle(tester);
        await tester.runAsync(() async {
          await tester.tap(glassSwitchInTile);
          for (
            var i = 0;
            i < 40 && appdata.settings['enableDoubleTapToZoom'] != initialValue;
            i++
          ) {
            await Future<void>.delayed(const Duration(milliseconds: 50));
          }
        });
        await _flushSaves(tester);
        expect(appdata.settings['enableDoubleTapToZoom'], initialValue);

        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('ReaderSettings renders GlassSlider and updates value', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1000, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      var callbackCount = 0;
      await tester.pumpWidget(
        wrap(
          Scaffold(
            body: ReaderSettings(
              section: 'Page layout',
              onChanged: (key) {
                if (key == 'readerScreenPicNumberForLandscape') {
                  callbackCount++;
                }
              },
            ),
          ),
        ),
      );
      await _settle(tester);

      expect(find.byType(GlassSlider), findsWidgets);
      expect(find.byType(Slider), findsNothing);

      final sliderFinder = find.byType(GlassSlider).first;
      expect(
        find.ancestor(
          of: sliderFinder,
          matching: find.byWidgetPredicate(_blocksRefraction),
        ),
        findsNothing,
      );

      final slider = tester.widget<GlassSlider>(sliderFinder);
      expect(slider.onChanged, isNotNull);
      slider.onChanged!(4.0);
      await tester.pump();

      expect(appdata.settings['readerScreenPicNumberForLandscape'], 4);
      expect(callbackCount, 1);
      await _flushSaves(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('_SettingsGroup renders solid surfaceStyle cards', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1000, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(wrap(const TranslationModelsPage()));
      await _settle(tester);

      expect(tester.takeException(), isNull);
      expect(find.byType(GlassSegmentedControl), findsWidgets);
      final solidStyleInCards = find.descendant(
        of: find.byType(GlassContainer).first,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is InheritedGlassSurfaceStyle &&
              widget.surfaceStyle == GlassSurfaceStyle.solid,
        ),
      );
      expect(solidStyleInCards, findsWidgets);
      // Solid cards never wrap their children in a refractive container.
      expect(
        find.ancestor(
          of: solidStyleInCards.first,
          matching: find.byWidgetPredicate(_blocksRefraction),
        ),
        findsNothing,
      );
    });

    testWidgets('settings search uses the shared glass field', (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(wrap(const SettingsPage()));
      await _settle(tester);

      final appSearch = find.byType(AppSearchField);
      expect(appSearch, findsOneWidget);
      expect(
        find.descendant(
          of: appSearch,
          matching: find.byType(MiuixSearchHeroSurface),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: appSearch, matching: find.byIcon(Icons.search)),
        findsOneWidget,
      );
      final searchField = find.descendant(
        of: appSearch,
        matching: find.byType(TextField),
      );
      final field = tester.widget<TextField>(searchField);
      expect(field.decoration!.filled, isFalse);
      expect(field.decoration!.fillColor, Colors.transparent);
      expect(field.decoration!.prefixIcon, isNull);
      expect(field.decoration!.suffixIcon, isNull);

      await tester.enterText(searchField, 'Language');
      await _settle(tester);
      expect(
        find.byKey(const ValueKey('settings-result-Language')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: appSearch, matching: find.byIcon(Icons.clear)),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Clear'));
      await _settle(tester);
      expect(tester.widget<TextField>(searchField).controller!.text, isEmpty);
      expect(find.byKey(const ValueKey('settings-category-1')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('SelectSetting opens glass modal sheet and applies selection', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(420, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        wrap(
          const Scaffold(
            body: SelectSetting(
              title: 'Language',
              settingKey: 'language',
              optionTranslation: {'en-US': 'English', 'zh-CN': 'Chinese'},
            ),
          ),
        ),
      );
      await _settle(tester);

      await tester.tap(find.text('Language'));
      await _settle(tester);

      expect(find.byType(GlassModalSheet), findsOneWidget);
      await tester.tap(find.text('Chinese').last);
      await _settle(tester);

      expect(appdata.settings['language'], 'zh-CN');
      await _flushSaves(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Material mode keeps legacy Material Switch on rows', (
      tester,
    ) async {
      appdata.settings[kSystemStyleKey] = AppSystemStyle.material.value;
      tester.view.physicalSize = const Size(1000, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        wrap(const Scaffold(body: ReaderSettings(section: 'Gesture settings'))),
      );
      await _settle(tester);
      expect(isLiquidGlassStyle, isFalse);
      final tileFinder = find.ancestor(
        of: find.text('Double tap to zoom'),
        matching: find.byType(ListTile),
      );
      expect(tileFinder, findsOneWidget);
      expect(
        find.descendant(of: tileFinder, matching: find.byType(Switch)),
        findsOneWidget,
      );
      expect(find.byType(GlassSwitch), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
