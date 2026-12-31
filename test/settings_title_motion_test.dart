import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/foundation/cache_manager.dart';
import 'package:venera/foundation/local.dart';
import 'package:venera/foundation/sqlite_connection.dart';
import 'package:venera/pages/settings/settings_page.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/translations.dart';

Widget _miuixApp() {
  return MaterialApp(
    theme: MiuixTheme.apply(
      ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue)),
    ),
    home: const SettingsPage(),
  );
}

Future<void> _pumpMiuixSettings(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_miuixApp());
  await tester.pumpAndSettle();
}

void _expectFullTitle(WidgetTester tester, String title) {
  final paragraphs = tester.renderObjectList<RenderParagraph>(find.text(title));
  expect(paragraphs, isNotEmpty, reason: '$title should be visible');
  for (final paragraph in paragraphs) {
    expect(
      paragraph.didExceedMaxLines,
      isFalse,
      reason: '$title must stay fully laid out without ellipsis',
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory temporary;

  setUpAll(() async {
    temporary = Directory.systemTemp.createTempSync('settings-title-motion-');
    App.dataPath = temporary.path;
    App.cachePath = '${temporary.path}/cache';
    LocalManager().path = '${temporary.path}/comics';
    await AppTranslation.init();
    await appdata.init();
    appdata.settings[CacheManager.directorySetting] = '';
    CacheManager.instance = null;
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
    appdata.settings[kSystemStyleKey] = 'miuix';
    appdata.settings['deviceSpecificSettings'] = <String, dynamic>{};
    appdata.settings['comicSpecificSettings'] = <String, dynamic>{};
  });

  tearDown(() {
    appdata.settings[kSystemStyleKey] = 'material';
  });

  testWidgets(
    'long settings title stays complete through the shared transition',
    (tester) async {
      await _pumpMiuixSettings(tester);
      const title = 'Downloads & storage';
      await tester.tap(find.byKey(const ValueKey('settings-category-9')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));

      // Mid-flight only the Hero shuttle paints the title; it must scale the
      // whole string into the moving rect instead of laying out an ellipsis.
      expect(find.text(title), findsOneWidget);
      _expectFullTitle(tester, title);

      await tester.pumpAndSettle();
      expect(find.text(title), findsOneWidget);
      _expectFullTitle(tester, title);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'More > Network shares the same title transition when its row title differs',
    (tester) async {
      await _pumpMiuixSettings(tester);
      await tester.tap(find.byKey(const ValueKey('settings-category-5')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));

      // The outgoing menu label is offstage during a real shared flight.
      expect(find.text('Network'), findsNothing);
      expect(find.text('Network connection'), findsOneWidget);
      _expectFullTitle(tester, 'Network connection');

      await tester.pumpAndSettle();
      expect(find.text('Network connection'), findsOneWidget);
      _expectFullTitle(tester, 'Network connection');
      expect(tester.takeException(), isNull);
    },
  );
}
