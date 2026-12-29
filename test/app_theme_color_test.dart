import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/main.dart' as app_main;
import 'package:venera/pages/settings/settings_page.dart';
import 'package:venera/theme/app_theme_color.dart';
import 'package:venera/theme/color_picker.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/translations.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory temp;

  setUpAll(() async {
    await AppTranslation.init();
    temp = Directory.systemTemp.createTempSync('venera-theme-color-');
    App.dataPath = temp.path;
    App.cachePath = '${temp.path}/cache';
    await appdata.init();
  });

  setUp(() async {
    appdata.settings['language'] = 'en-US';
    appdata.settings['color'] = 'system';
    appdata.settings[AppThemeColor.customColorSettingKey] =
        AppThemeColor.encodeCustomColor(AppThemeColor.defaultCustomColor);
    appdata.settings[kSystemStyleKey] = 'material';
    appdata.settings['theme_mode'] = 'light';
  });

  tearDownAll(() async {
    await appdata.saveData(false);
    await temp.delete(recursive: true);
  });

  group('AppThemeColor', () {
    test('all eight preset colors resolve', () {
      expect(AppThemeColor.presets.length, 8);
      for (final entry in AppThemeColor.presets.entries) {
        expect(
          AppThemeColor.resolve(colorSetting: entry.key, customColor: null),
          entry.value,
          reason: entry.key,
        );
      }
      expect(AppThemeColor.isCustomSetting(AppThemeColor.custom), isTrue);
      expect(AppThemeColor.isSystemSetting(AppThemeColor.system), isTrue);
    });

    test('system and unknown values fall back without using custom color', () {
      const custom = 0xFFFF0000;
      expect(
        AppThemeColor.resolve(colorSetting: 'system', customColor: custom),
        Colors.blue,
      );
      expect(
        AppThemeColor.resolve(
          colorSetting: 'not-a-preset',
          customColor: custom,
        ),
        Colors.blue,
      );
      expect(
        AppThemeColor.resolve(
          colorSetting: 'not-a-preset',
          customColor: custom,
          fallback: Colors.purple,
        ),
        Colors.purple,
      );
      expect(
        AppThemeColor.resolve(colorSetting: null, customColor: custom),
        Colors.blue,
      );
    });

    test('custom color is parsed from int, hex, string and list forms', () {
      const picked = Color(0xFF12AB34);
      final encoded = AppThemeColor.encodeCustomColor(picked);
      expect(encoded, picked.toARGB32());

      expect(
        AppThemeColor.resolve(colorSetting: 'custom', customColor: encoded),
        picked,
      );
      expect(
        AppThemeColor.resolve(colorSetting: 'custom', customColor: '#12ab34'),
        picked,
      );
      expect(
        AppThemeColor.resolve(colorSetting: 'custom', customColor: '#FF12AB34'),
        picked,
      );
      expect(
        AppThemeColor.resolve(
          colorSetting: 'custom',
          customColor: '0xFF12AB34',
        ),
        picked,
      );
      // Bare decimal strings stay decimal even when they have 6 or 8 digits.
      expect(AppThemeColor.parseCustomColor('123456')!.toARGB32(), 0xFF01E240);
      expect(
        AppThemeColor.parseCustomColor('12345678')!.toARGB32(),
        0xFFBC614E,
      );
      expect(
        AppThemeColor.resolve(
          colorSetting: 'custom',
          customColor: [0x12, 0xAB, 0x34],
        ),
        picked,
      );
      expect(
        AppThemeColor.resolve(
          colorSetting: 'custom',
          customColor: [0x12, 0xAB, 0x34, 255],
        ),
        picked,
      );
    });

    test('malformed or missing custom color falls back to default', () {
      for (final raw in <Object?>[
        null,
        '',
        'not-a-color',
        '#12345',
        true,
        [1, 2],
        [1, 2, 3, 4, 5],
        {'r': 1},
      ]) {
        expect(
          AppThemeColor.resolve(colorSetting: 'custom', customColor: raw),
          AppThemeColor.defaultCustomColor,
          reason: '$raw',
        );
      }
    });

    test('alpha is normalized to opaque and invalid values return null', () {
      expect(
        AppThemeColor.parseCustomColor('#80FF0000')!.toARGB32(),
        0xFFFF0000,
      );
      expect(
        AppThemeColor.parseCustomColor([1, 2, 3, 128])!.toARGB32(),
        0xFF010203,
      );
      expect(AppThemeColor.parseCustomColor(-1)!.toARGB32(), 0xFFFFFFFF);
      expect(AppThemeColor.parseCustomColor(null), isNull);
      expect(AppThemeColor.parseCustomColor(''), isNull);
      expect(AppThemeColor.parseCustomColor('garbage'), isNull);
      expect(AppThemeColor.parseCustomColor('#12345'), isNull);
      expect(AppThemeColor.parseCustomColor([1, 2]), isNull);
      expect(AppThemeColor.parseCustomColor(true), isNull);
    });
  });

  group('theme primary', () {
    test('translateColorSetting resolves presets and custom colors', () {
      appdata.settings['color'] = 'red';
      expect(app_main.translateColorSetting(), Colors.red);

      const picked = Color(0xFF12AB34);
      appdata.settings['color'] = 'custom';
      appdata.settings[AppThemeColor.customColorSettingKey] =
          AppThemeColor.encodeCustomColor(picked);
      expect(app_main.translateColorSetting(), picked);

      appdata.settings[AppThemeColor.customColorSettingKey] = 'broken';
      expect(
        app_main.translateColorSetting(),
        AppThemeColor.defaultCustomColor,
      );

      // A malformed color value must never throw.
      appdata.settings['color'] = 42;
      expect(app_main.translateColorSetting(), Colors.blue);
    });

    test('getTheme primary follows the custom theme color', () {
      const picked = Color(0xFF12AB34);
      appdata.settings['color'] = 'custom';
      appdata.settings[AppThemeColor.customColorSettingKey] =
          AppThemeColor.encodeCustomColor(picked);
      final customTheme = app_main.getTheme(
        app_main.translateColorSetting(),
        null,
        null,
        Brightness.light,
      );
      expect(customTheme.colorScheme.primary, isNot(Colors.blue));

      appdata.settings['color'] = 'red';
      final redTheme = app_main.getTheme(
        app_main.translateColorSetting(),
        null,
        null,
        Brightness.light,
      );
      expect(
        customTheme.colorScheme.primary,
        isNot(redTheme.colorScheme.primary),
      );

      // MiuixTheme tokens consume the same primary.
      final miuixTheme = MiuixTheme.apply(customTheme);
      expect(miuixTheme.colorScheme.primary, customTheme.colorScheme.primary);
      expect(miuixTheme.primaryColor, customTheme.colorScheme.primary);
    });

    test('custom color and mode survive a settings save/reload', () async {
      const picked = Color(0xFF3D7BFF);
      appdata.settings['color'] = 'custom';
      appdata.settings[AppThemeColor.customColorSettingKey] =
          AppThemeColor.encodeCustomColor(picked);
      await appdata.saveData(false);

      final saved =
          jsonDecode(await File('${App.dataPath}/appdata.json').readAsString())
              as Map<String, dynamic>;
      final savedSettings = saved['settings'] as Map<String, dynamic>;
      expect(savedSettings['color'], 'custom');
      expect(savedSettings['customThemeColor'], picked.toARGB32());

      // Simulate a restart: reset in-memory values, reload from disk.
      appdata.settings['color'] = 'system';
      appdata.settings[AppThemeColor.customColorSettingKey] = 0;
      await appdata.doInit();

      expect(appdata.settings['color'], 'custom');
      expect(app_main.translateColorSetting(), picked);
    });
  });

  group('color picker', () {
    testWidgets('tap and drag update the selected color', (tester) async {
      Color? lastChange;
      Color? lastEnd;
      await tester.pumpWidget(
        MaterialApp(
          theme: app_main.getTheme(Colors.blue, null, null, Brightness.light),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 300,
                child: AppColorPicker(
                  initialColor: const Color(0xFFFF0000),
                  onChanged: (color) => lastChange = color,
                  onChangeEnd: (color) => lastEnd = color,
                ),
              ),
            ),
          ),
        ),
      );

      // A simple tap on the saturation/value panel must apply immediately.
      final svRect = tester.getRect(find.byKey(AppColorPicker.svPanelKey));
      await tester.tapAt(
        Offset(svRect.left + svRect.width * 0.5, svRect.top + 1),
      );
      await tester.pump();
      expect(lastEnd, isNotNull);
      final afterTap = HSVColor.fromColor(lastEnd!);
      expect(afterTap.hue, closeTo(0, 1));
      expect(afterTap.saturation, closeTo(0.5, 0.03));
      expect(afterTap.value, closeTo(1.0, 0.02));
      expect(find.byKey(AppColorPicker.previewKey), findsOneWidget);
      expect(find.byKey(AppColorPicker.hexLabelKey), findsOneWidget);

      // Tapping the hue bar changes the hue while keeping saturation/value.
      final hueRect = tester.getRect(find.byKey(AppColorPicker.hueSliderKey));
      lastEnd = null;
      await tester.tapAt(
        Offset(hueRect.left + hueRect.width * 0.75, hueRect.center.dy),
      );
      await tester.pump();
      expect(lastEnd, isNotNull);
      final afterHue = HSVColor.fromColor(lastEnd!);
      expect(afterHue.hue, closeTo(270, 3));
      expect(afterHue.saturation, closeTo(0.5, 0.03));
      expect(afterHue.value, closeTo(1.0, 0.02));
      expect(lastChange, lastEnd);

      // Dragging on the saturation/value panel updates live and commits on
      // release.
      lastEnd = null;
      final gesture = await tester.startGesture(
        Offset(svRect.left + 2, svRect.top + 2),
      );
      await gesture.moveTo(
        Offset(
          svRect.left + svRect.width * 0.8,
          svRect.top + svRect.height * 0.7,
        ),
      );
      await tester.pump();
      expect(lastChange, isNotNull);
      expect(lastEnd, isNull);
      await gesture.up();
      await tester.pump();
      expect(lastEnd, isNotNull);
      final afterDrag = HSVColor.fromColor(lastEnd!);
      expect(afterDrag.hue, closeTo(270, 3));
      expect(afterDrag.saturation, closeTo(0.8, 0.03));
      expect(afterDrag.value, closeTo(0.3, 0.03));
    });

    testWidgets(
      'custom color saves on demand, collapses and can be deleted',
      (tester) async {
        appdata.settings['color'] = 'custom';
        const initial = Color(0xFFFF0000);
        appdata.settings[AppThemeColor.customColorSettingKey] =
            AppThemeColor.encodeCustomColor(initial);
        appdata.settings[AppThemeColor.customColorsSettingKey] = <int>[];
        final dataFile = File('${App.dataPath}/appdata.json');
        await tester.runAsync(() async {
          if (await dataFile.exists()) await dataFile.delete();
        });
        final beforeTheme = app_main.getTheme(
          app_main.translateColorSetting(),
          null,
          null,
          Brightness.light,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: beforeTheme,
            home: const Scaffold(
              body: SingleChildScrollView(child: ThemeColorSetting()),
            ),
          ),
        );
        // A previously saved custom colour must not auto-open the picker on
        // revisiting the settings page; open it explicitly through Edit.
        expect(find.byKey(const ValueKey('custom_color_panel')), findsNothing);
        final editButton = find.byKey(const ValueKey('custom_color_edit'));
        expect(editButton, findsOneWidget);
        await tester.tap(editButton);
        await tester.pump();
        expect(find.byKey(const ValueKey('custom_color_panel')), findsOneWidget);

        final hueRect = tester.getRect(find.byKey(AppColorPicker.hueSliderKey));
        await tester.tapAt(
          Offset(hueRect.left + hueRect.width * 0.5, hueRect.center.dy),
        );
        await tester.pump();
        // Picking only stages the color; nothing is persisted until Save.
        expect(
          appdata.settings[AppThemeColor.customColorSettingKey],
          AppThemeColor.encodeCustomColor(initial),
        );
        expect(
          appdata.settings[AppThemeColor.customColorsSettingKey],
          isEmpty,
        );

        await tester.tap(find.byKey(const ValueKey('custom_color_save')));
        await tester.pump();
        // The save is real file IO started from the tap handler. Give each
        // async step (write temp file, rename) a real event-loop turn and a
        // pump so the fake-async zone can advance its continuations.
        for (var i = 0; i < 40 && !dataFile.existsSync(); i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pump();
        }
        await tester.pumpAndSettle();

        final persisted = appdata.settings[AppThemeColor.customColorSettingKey];
        expect(persisted, isA<int>());
        final picked = Color(persisted as int);
        expect(picked.toARGB32(), isNot(initial.toARGB32()));
        expect(HSVColor.fromColor(picked).hue, closeTo(180, 3));
        expect(app_main.translateColorSetting().toARGB32(), picked.toARGB32());
        expect(
          AppThemeColor.savedCustomColors(
            appdata.settings[AppThemeColor.customColorsSettingKey],
          ).map((color) => color.toARGB32()),
          contains(picked.toARGB32()),
        );
        // Saving collapses the picker and exposes the saved color chip.
        expect(find.byKey(const ValueKey('custom_color_panel')), findsNothing);
        final savedChip = find.byKey(
          ValueKey('saved_theme_color_${picked.toARGB32()}'),
        );
        expect(savedChip, findsOneWidget);

        final afterTheme = app_main.getTheme(
          app_main.translateColorSetting(),
          null,
          null,
          Brightness.light,
        );
        expect(
          afterTheme.colorScheme.primary,
          isNot(beforeTheme.colorScheme.primary),
        );

        final saved =
            jsonDecode(await tester.runAsync(dataFile.readAsString) ?? '{}')
                as Map<String, dynamic>;
        expect(
          (saved['settings'] as Map)[AppThemeColor.customColorSettingKey],
          persisted,
        );
        expect(
          (saved['settings'] as Map)[AppThemeColor.customColorsSettingKey],
          contains(persisted),
        );

        await tester.tap(
          find.byKey(ValueKey('delete_theme_color_${picked.toARGB32()}')),
        );
        await tester.pump();
        for (var i = 0; i < 10; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 30)),
          );
          await tester.pump();
        }
        expect(
          appdata.settings[AppThemeColor.customColorsSettingKey],
          isEmpty,
        );
        expect(appdata.settings['color'], AppThemeColor.system);
      },
    );

    testWidgets('theme color setting reveals the picker only for custom', (
      tester,
    ) async {
      appdata.settings['color'] = 'blue';
      await tester.pumpWidget(
        MaterialApp(
          theme: app_main.getTheme(Colors.blue, null, null, Brightness.light),
          home: const Scaffold(
            body: SingleChildScrollView(child: ThemeColorSetting()),
          ),
        ),
      );
      expect(find.byKey(const ValueKey('custom_color_panel')), findsNothing);

      appdata.settings['color'] = 'custom';
      appdata.settings[AppThemeColor.customColorSettingKey] =
          AppThemeColor.encodeCustomColor(const Color(0xFF12AB34));
      await tester.pump();
      expect(find.byKey(const ValueKey('custom_color_panel')), findsOneWidget);
      expect(find.byType(AppColorPicker), findsOneWidget);
    });
  });
}
