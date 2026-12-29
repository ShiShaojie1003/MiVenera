import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart' as miuix;
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/main.dart' as app_main;
import 'package:venera/pages/settings/settings_page.dart';
import 'package:venera/theme/app_theme_color.dart';
import 'package:venera/theme/custom_font.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/translations.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory temp;
  final fontBytes = File('assets/holidays/greeting_sc.ttf').readAsBytesSync();

  setUpAll(() async {
    await AppTranslation.init();
    temp = Directory.systemTemp.createTempSync('venera-custom-font-');
    App.dataPath = temp.path;
    App.cachePath = '${temp.path}/cache';
    await appdata.init();
  });

  setUp(() async {
    appdata.settings['language'] = 'en-US';
    appdata.settings['color'] = 'blue';
    appdata.settings[AppThemeColor.customColorSettingKey] =
        AppThemeColor.encodeCustomColor(AppThemeColor.defaultCustomColor);
    appdata.settings[CustomFontManager.pathSettingKey] = '';
    appdata.settings[CustomFontManager.nameSettingKey] = '';
    CustomFontManager.instance.resetForTest();
    final dir = Directory('${App.dataPath}/custom_fonts');
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  tearDownAll(() async {
    CustomFontManager.instance.resetForTest();
    await appdata.saveData(false);
    await temp.delete(recursive: true);
  });

  String copiedPath() {
    final stored = appdata.settings[CustomFontManager.pathSettingKey] as String;
    return '${App.dataPath}${Platform.pathSeparator}'
        '${stored.replaceAll('/', Platform.pathSeparator)}';
  }

  group('CustomFontManager', () {
    test('imports, copies, registers and persists a valid font', () async {
      final manager = CustomFontManager.instance;
      final result = await manager.importFont(
        CustomFontFile(name: 'My Handwriting.ttf', bytes: fontBytes),
      );
      expect(result, CustomFontApplyResult.success);
      expect(manager.hasCustomFont, isTrue);
      expect(manager.activeName, 'My Handwriting.ttf');

      final stored =
          appdata.settings[CustomFontManager.pathSettingKey] as String;
      expect(stored, startsWith('custom_fonts/'));
      expect(stored, endsWith('.ttf'));
      expect(manager.activeFamily, CustomFontManager.familyForPath(stored));
      expect(
        appdata.settings[CustomFontManager.nameSettingKey],
        'My Handwriting.ttf',
      );

      final copied = File(copiedPath());
      expect(copied.existsSync(), isTrue);
      expect(copied.readAsBytesSync(), fontBytes);

      final saved =
          jsonDecode(await File('${App.dataPath}/appdata.json').readAsString())
              as Map<String, dynamic>;
      final savedSettings = saved['settings'] as Map;
      expect(savedSettings[CustomFontManager.pathSettingKey], stored);
      expect(
        savedSettings[CustomFontManager.nameSettingKey],
        'My Handwriting.ttf',
      );
    });

    test('rejects invalid bytes and unsupported extensions', () async {
      final manager = CustomFontManager.instance;
      final badBytes = await manager.importFont(
        CustomFontFile(
          name: 'broken.ttf',
          bytes: Uint8List.fromList([1, 2, 3, 4, 5, 6]),
        ),
      );
      expect(badBytes, CustomFontApplyResult.invalid);
      expect(manager.hasCustomFont, isFalse);
      expect(appdata.settings[CustomFontManager.pathSettingKey], '');

      final badExt = await manager.importFont(
        CustomFontFile(name: 'font.woff', bytes: fontBytes),
      );
      expect(badExt, CustomFontApplyResult.invalid);
      expect(manager.hasCustomFont, isFalse);
      expect(appdata.settings[CustomFontManager.pathSettingKey], '');

      final noExt = await manager.importFont(
        CustomFontFile(name: 'font', bytes: fontBytes),
      );
      expect(noExt, CustomFontApplyResult.invalid);
      expect(manager.hasCustomFont, isFalse);
      expect(appdata.settings[CustomFontManager.pathSettingKey], '');

      final dir = Directory('${App.dataPath}/custom_fonts');
      expect(dir.existsSync() && dir.listSync().isNotEmpty, isFalse);
    });

    test(
      'file picker cancel and errors leave the current font unchanged',
      () async {
        final manager = CustomFontManager.instance;
        await manager.importFont(
          CustomFontFile(name: 'Current.ttf', bytes: fontBytes),
        );
        final family = manager.activeFamily;
        final stored = appdata.settings[CustomFontManager.pathSettingKey];

        manager.pickerOverride = () async => null;
        expect(
          await manager.pickAndApplyFont(),
          CustomFontApplyResult.cancelled,
        );
        expect(manager.activeFamily, family);
        expect(appdata.settings[CustomFontManager.pathSettingKey], stored);

        manager.pickerOverride = () async => throw StateError('picker boom');
        expect(await manager.pickAndApplyFont(), CustomFontApplyResult.failed);
        expect(manager.activeFamily, family);
        expect(appdata.settings[CustomFontManager.pathSettingKey], stored);
      },
    );

    test('pickAndApplyFont imports the picked font', () async {
      final manager = CustomFontManager.instance;
      manager.pickerOverride = () async =>
          CustomFontFile(name: 'Picked.otf', bytes: fontBytes);
      expect(await manager.pickAndApplyFont(), CustomFontApplyResult.success);
      expect(manager.activeName, 'Picked.otf');
      expect(manager.hasCustomFont, isTrue);
    });

    test('clearing restores defaults and deletes the copied file', () async {
      final manager = CustomFontManager.instance;
      await manager.importFont(
        CustomFontFile(name: 'Font A.ttf', bytes: fontBytes),
      );
      final copied = File(copiedPath());
      expect(copied.existsSync(), isTrue);

      await manager.clearFont();
      expect(manager.hasCustomFont, isFalse);
      expect(manager.activeFamily, isNull);
      expect(manager.activeName, isNull);
      expect(appdata.settings[CustomFontManager.pathSettingKey], '');
      expect(appdata.settings[CustomFontManager.nameSettingKey], '');
      expect(copied.existsSync(), isFalse);
    });

    test('saved font is restored on startup', () async {
      final manager = CustomFontManager.instance;
      await manager.importFont(
        CustomFontFile(name: 'Persisted.ttf', bytes: fontBytes),
      );
      final stored = appdata.settings[CustomFontManager.pathSettingKey];
      manager.resetForTest();
      expect(manager.hasCustomFont, isFalse);

      expect(await manager.loadSavedFont(), isTrue);
      expect(
        manager.activeFamily,
        CustomFontManager.familyForPath(stored as String),
      );
      expect(manager.activeName, 'Persisted.ttf');
    });

    test(
      'missing persisted font falls back to default without throwing',
      () async {
        final manager = CustomFontManager.instance;
        appdata.settings[CustomFontManager.pathSettingKey] =
            'custom_fonts/missing.ttf';
        appdata.settings[CustomFontManager.nameSettingKey] = 'Missing.ttf';

        expect(await manager.loadSavedFont(), isFalse);
        expect(manager.hasCustomFont, isFalse);
        expect(manager.activeFamily, isNull);
        expect(appdata.settings[CustomFontManager.pathSettingKey], '');
        expect(appdata.settings[CustomFontManager.nameSettingKey], '');
      },
    );

    test(
      'persisted font without an extension falls back without throwing',
      () async {
        final manager = CustomFontManager.instance;
        final dir = Directory('${App.dataPath}/custom_fonts')
          ..createSync(recursive: true);
        File('${dir.path}/font').writeAsBytesSync(fontBytes);
        appdata.settings[CustomFontManager.pathSettingKey] =
            'custom_fonts/font';
        appdata.settings[CustomFontManager.nameSettingKey] = 'font';

        expect(await manager.loadSavedFont(), isFalse);
        expect(manager.hasCustomFont, isFalse);
        expect(appdata.settings[CustomFontManager.pathSettingKey], '');
        expect(appdata.settings[CustomFontManager.nameSettingKey], '');
      },
    );

    test(
      'invalid persisted font falls back to default without throwing',
      () async {
        final manager = CustomFontManager.instance;
        final dir = Directory('${App.dataPath}/custom_fonts')
          ..createSync(recursive: true);
        File('${dir.path}/bad.ttf').writeAsBytesSync([0, 1, 2, 3]);
        appdata.settings[CustomFontManager.pathSettingKey] =
            'custom_fonts/bad.ttf';
        appdata.settings[CustomFontManager.nameSettingKey] = 'bad.ttf';

        expect(await manager.loadSavedFont(), isFalse);
        expect(manager.hasCustomFont, isFalse);
        expect(appdata.settings[CustomFontManager.pathSettingKey], '');
        expect(appdata.settings[CustomFontManager.nameSettingKey], '');
      },
    );

    test('corrupt persisted value type falls back without throwing', () async {
      final manager = CustomFontManager.instance;
      appdata.settings[CustomFontManager.pathSettingKey] = 123;
      expect(await manager.loadSavedFont(), isFalse);
      expect(manager.hasCustomFont, isFalse);
    });

    test('persisted font outside app storage is rejected', () async {
      final manager = CustomFontManager.instance;
      final outside = File('${temp.path}/outside.ttf')
        ..writeAsBytesSync(fontBytes);
      appdata.settings[CustomFontManager.pathSettingKey] = outside.path;
      appdata.settings[CustomFontManager.nameSettingKey] = 'outside.ttf';

      expect(await manager.loadSavedFont(), isFalse);
      expect(manager.hasCustomFont, isFalse);
      expect(appdata.settings[CustomFontManager.pathSettingKey], '');
      expect(outside.existsSync(), isTrue);
    });
  });

  group('global font application', () {
    test('active font overrides Material and Miuix text styles', () async {
      final manager = CustomFontManager.instance;
      final before = MiuixTheme.apply(
        app_main.getTheme(Colors.blue, null, null, Brightness.light),
      );
      expect(
        before.textTheme.bodyMedium?.fontFamily,
        isNot(startsWith('VeneraCustomFont_')),
      );

      await manager.importFont(
        CustomFontFile(name: 'Global.ttf', bytes: fontBytes),
      );
      final family = manager.activeFamily!;

      final materialTheme = app_main.getTheme(
        Colors.blue,
        null,
        null,
        Brightness.light,
      );
      expect(materialTheme.textTheme.bodyMedium?.fontFamily, family);
      expect(materialTheme.textTheme.titleLarge?.fontFamily, family);
      expect(materialTheme.primaryTextTheme.bodyMedium?.fontFamily, family);

      final miuixTheme = MiuixTheme.apply(materialTheme);
      expect(miuixTheme.textTheme.bodyMedium?.fontFamily, family);
      expect(miuixTheme.textTheme.titleLarge?.fontFamily, family);
      expect(miuixTheme.textTheme.labelLarge?.fontFamily, family);
      expect(miuixTheme.primaryTextTheme.bodyMedium?.fontFamily, family);
      expect(miuixTheme.colorScheme.primary, materialTheme.colorScheme.primary);

      final applied = applyAppFontToMiuixTextStyles(miuix.defaultTextStyles());
      for (final style in [
        applied.main,
        applied.paragraph,
        applied.body1,
        applied.body2,
        applied.button,
        applied.footnote1,
        applied.footnote2,
        applied.headline1,
        applied.headline2,
        applied.subtitle,
        applied.title1,
        applied.title2,
        applied.title3,
        applied.title4,
      ]) {
        expect(style.fontFamily, family);
      }
      expect(applyAppFont(const TextStyle(fontSize: 12)).fontFamily, family);

      await manager.clearFont();
      final restoredTheme = MiuixTheme.apply(
        app_main.getTheme(Colors.blue, null, null, Brightness.light),
      );
      expect(restoredTheme.textTheme.bodyMedium?.fontFamily, isNot(family));
      expect(
        applyAppFont(const TextStyle(fontSize: 12)).fontFamily,
        isNot(family),
      );
      final untouched = applyAppFontToMiuixTextStyles(
        miuix.defaultTextStyles(),
      );
      expect(untouched.main.fontFamily, isNot(family));
    });
  });

  group('CustomFontSetting row', () {
    Widget buildApp() {
      return MaterialApp(
        theme: MiuixTheme.apply(
          app_main.getTheme(Colors.blue, null, null, Brightness.light),
        ),
        home: const Scaffold(body: CustomFontSetting()),
      );
    }

    Future<void> settleUntil(
      WidgetTester tester,
      bool Function() condition,
    ) async {
      for (var i = 0; i < 100; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
        if (condition()) return;
      }
      fail('Timed out waiting for custom font action');
    }

    testWidgets('shows default state and applies then clears a picked font', (
      tester,
    ) async {
      final manager = CustomFontManager.instance;
      manager.pickerOverride = () async =>
          CustomFontFile(name: 'My_Hand.ttf', bytes: fontBytes);

      await tester.pumpWidget(buildApp());
      expect(find.text('Custom Font'), findsOneWidget);
      expect(find.text('Default font'), findsOneWidget);
      expect(find.byKey(const ValueKey('custom_font_clear')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('custom_font_select')));
      await tester.pump();
      await settleUntil(
        tester,
        () =>
            manager.hasCustomFont &&
            find.text('My_Hand.ttf').evaluate().isNotEmpty,
      );
      expect(find.text('Default font'), findsNothing);
      expect(find.byKey(const ValueKey('custom_font_clear')), findsOneWidget);
      expect(appdata.settings[CustomFontManager.nameSettingKey], 'My_Hand.ttf');

      await tester.tap(find.byKey(const ValueKey('custom_font_clear')));
      await tester.pump();
      await settleUntil(
        tester,
        () =>
            !manager.hasCustomFont &&
            find.text('Default font').evaluate().isNotEmpty,
      );
      expect(find.text('My_Hand.ttf'), findsNothing);
      expect(find.byKey(const ValueKey('custom_font_clear')), findsNothing);
      expect(appdata.settings[CustomFontManager.pathSettingKey], '');
      // Let the persistence started by clear finish before the test ends.
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump();
      }
    });

    testWidgets('invalid file and cancelled picker keep the default state', (
      tester,
    ) async {
      final manager = CustomFontManager.instance;
      manager.pickerOverride = () async => CustomFontFile(
        name: 'Broken.ttf',
        bytes: Uint8List.fromList([0, 0, 0, 0]),
      );

      await tester.pumpWidget(buildApp());
      await tester.tap(find.byKey(const ValueKey('custom_font_select')));
      await tester.pump();
      await settleUntil(
        tester,
        () =>
            tester
                .widget<OutlinedButton>(
                  find.byKey(const ValueKey('custom_font_select')),
                )
                .onPressed !=
            null,
      );
      await tester.pumpAndSettle();
      expect(find.text('Default font'), findsOneWidget);
      expect(find.byKey(const ValueKey('custom_font_clear')), findsNothing);
      expect(manager.hasCustomFont, isFalse);

      manager.pickerOverride = () async => null;
      await tester.tap(find.byKey(const ValueKey('custom_font_select')));
      await tester.pump();
      await settleUntil(
        tester,
        () =>
            tester
                .widget<OutlinedButton>(
                  find.byKey(const ValueKey('custom_font_select')),
                )
                .onPressed !=
            null,
      );
      await tester.pump();
      expect(find.text('Default font'), findsOneWidget);
      expect(manager.hasCustomFont, isFalse);
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
    });
  });
}
