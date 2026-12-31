import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart' as miuix;
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/components.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/pages/settings/settings_page.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/translations.dart';

Future<void> settle(WidgetTester tester) => tester.pumpAndSettle(
  const Duration(milliseconds: 100),
  EnginePhase.sendSemanticsUpdate,
  const Duration(seconds: 8),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory temporary;
  setUpAll(() async {
    temporary = Directory.systemTemp.createTempSync('reader-settings-miuix-');
    App.dataPath = temporary.path;
    await AppTranslation.init();
  });
  tearDownAll(() async {
    await appdata.saveData(false);
    temporary.deleteSync(recursive: true);
  });
  setUp(() {
    appdata.settings['language'] = 'en-US';
    appdata.settings['deviceId'] = 'miuix-glass-test';
    appdata.settings['systemStyle'] = AppSystemStyle.miuix.value;
    appdata.settings['deviceSpecificSettings'] = <String, dynamic>{};
    appdata.settings['comicSpecificSettings'] = <String, dynamic>{};
    appdata.settings['readerMode'] = 'galleryLeftToRight';
    appdata.settings['adaptiveReading'] = false;
    appdata.settings['readerNightMode'] = false;
    appdata.settings['readerNightModeFollowSystem'] = false;
    appdata.settings['showPageNumberInReader'] = true;
    appdata.settings['longPressAction'] = 'menu';
    appdata.settings['imageMenuHaptics'] = true;
  });
  tearDown(() {
    appdata.settings['systemStyle'] = AppSystemStyle.material.value;
  });

  Widget app({required Widget home, bool dark = true}) {
    final brightness = dark ? Brightness.dark : Brightness.light;
    final base = ThemeData(
      brightness: brightness,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF2F7BF6),
        brightness: brightness,
      ),
      useMaterial3: true,
    );
    final themed = MiuixTheme.apply(base);
    return MaterialApp(
      theme: themed,
      home: miuix.MiuixTheme(
        data: miuix.MiuixThemeData(
          colors: hyperOsMiuixColors(
            seed: themed.colorScheme.primary,
            dark: dark,
          ),
          textStyles: miuix.defaultTextStyles(),
          brightness: brightness,
        ),
        child: home,
      ),
    );
  }

  testWidgets('glass settings render on phone and sidebar widths', (
    tester,
  ) async {
    for (final size in const [Size(400, 800), Size(360, 640)]) {
      for (final dark in const [true, false]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          app(
            dark: dark,
            home: const Scaffold(
              body: ReaderSettings(
                showSearch: true,
                comicId: 'comic',
                comicSource: 'source',
              ),
            ),
          ),
        );
        await settle(tester);
        expect(find.text('Reading settings'), findsOneWidget);
        expect(find.text('Adaptive reading mode'), findsOneWidget);
        expect(find.byType(TextField), findsOneWidget);
        expect(tester.takeException(), isNull);
        final vertical = find.byWidgetPredicate(
          (widget) =>
              widget is Scrollable &&
              widget.axisDirection == AxisDirection.down,
        );
        await tester.drag(vertical.first, const Offset(0, -1400));
        await settle(tester);
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets('section detail keeps every display row in glass cards', (
    tester,
  ) async {
    for (final dark in const [true, false]) {
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        app(
          dark: dark,
          home: const Scaffold(
            body: ReaderSettings(
              section: 'Display settings',
              comicId: 'comic',
              comicSource: 'source',
            ),
          ),
        ),
      );
      await settle(tester);
      expect(find.text('Display settings'), findsOneWidget);
      expect(find.text('Night mode'), findsOneWidget);
      expect(find.text('Show Page Number'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('search, highlight and controls still work under Miuix', (
    tester,
  ) async {
    final changes = <String>[];
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      app(
        home: Scaffold(
          body: ReaderSettings(
            showSearch: true,
            comicId: 'comic',
            comicSource: 'source',
            onChanged: changes.add,
          ),
        ),
      ),
    );
    await settle(tester);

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
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.decoration!.filled, isFalse);
    expect(field.decoration!.fillColor, Colors.transparent);
    expect(field.decoration!.prefixIcon, isNull);
    expect(field.decoration!.suffixIcon, isNull);

    await tester.enterText(find.byType(TextField), 'Night mode');
    await settle(tester);
    final result = find.byKey(const ValueKey('settings-result-Night mode'));
    expect(result, findsOneWidget);
    await tester.tap(result);
    await settle(tester);
    expect(
      find.byKey(const ValueKey('settings-search-highlight')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    final row = find.ancestor(
      of: find.text('Night mode'),
      matching: find.byType(ListTile),
    );
    final toggle = find.descendant(of: row, matching: find.byType(Switch));
    expect(toggle, findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(toggle);
      await appdata.saveData(false);
    });
    await settle(tester);
    expect(appdata.settings['readerNightMode'], isTrue);
    expect(changes, contains('readerNightMode'));
    expect(find.text('Night mode color'), findsOneWidget);

    final intensity = find.byType(Slider).first;
    final before = appdata.settings['readerNightModeIntensity'];
    await tester.runAsync(() async {
      await tester.drag(intensity, const Offset(30, 0));
      await appdata.saveData(false);
    });
    await settle(tester);
    expect(appdata.settings['readerNightModeIntensity'], isNot(before));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
