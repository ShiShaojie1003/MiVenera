import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/pages/settings/settings_page.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/translations.dart';

Widget _aboutApp() {
  return MaterialApp(
    theme: MiuixTheme.apply(
      ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue)),
    ),
    home: const AboutSettings(),
  );
}

const _tokenTileKey = ValueKey('github-access-token-setting');
const _tokenFieldKey = ValueKey('github-access-token-field');
const _tokenSaveKey = ValueKey('github-access-token-save');
const _tokenClearKey = ValueKey('github-access-token-clear');

Future<void> _scrollToTokenTile(WidgetTester tester) async {
  final tile = find.byKey(_tokenTileKey);
  await tester.scrollUntilVisible(
    tile,
    150,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

Future<void> _openTokenDialog(WidgetTester tester) async {
  await _scrollToTokenTile(tester);
  await tester.tap(find.byKey(_tokenTileKey));
  await tester.pumpAndSettle();
  expect(find.byKey(_tokenFieldKey), findsOneWidget);
}

Future<void> _finishSave(WidgetTester tester) async {
  // Saving writes two files through several sequential real file IO steps.
  // Each continuation runs back in the test's fake async zone, so alternate
  // real-time waits with pumps until the whole chain has drained.
  for (var i = 0; i < 40; i++) {
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    });
    await tester.pump(const Duration(milliseconds: 10));
  }
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory temporary;
  late String originalDataPath;

  setUpAll(() async {
    originalDataPath = App.dataPath;
    temporary = Directory.systemTemp.createTempSync('about-github-token-test-');
    App.dataPath = temporary.path;
    await AppTranslation.init();
    await appdata.init();
  });

  tearDownAll(() async {
    appdata.settings['githubAccessToken'] = '';
    await appdata.saveData(false);
    App.dataPath = originalDataPath;
    await temporary.delete(recursive: true);
  });

  setUp(() {
    appdata.settings['language'] = 'en-US';
    appdata.settings['githubAccessToken'] = '';
  });

  testWidgets('Help keeps Guide and Disclaimer but no Repository row', (
    tester,
  ) async {
    await tester.pumpWidget(_aboutApp());
    await tester.pumpAndSettle();

    expect(find.text('Guide'), findsOneWidget);
    expect(find.text('User Agreement & Disclaimer'), findsOneWidget);
    expect(find.text('Repository'), findsNothing);
    expect(
      find.textContaining('github.com/ShiShaojie1003/MiVenera'),
      findsNothing,
    );
    expect(find.byKey(_tokenTileKey), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('token dialog starts blank, obscured and explains requirement', (
    tester,
  ) async {
    await tester.pumpWidget(_aboutApp());
    await tester.pumpAndSettle();

    await _openTokenDialog(tester);

    final field = tester.widget<TextField>(find.byKey(_tokenFieldKey));
    expect(field.obscureText, isTrue);
    expect(field.controller!.text, isEmpty);
    expect(field.enableSuggestions, isFalse);
    expect(field.autocorrect, isFalse);
    expect(
      find.text(
        'Required to check for updates in the private repository. The token is stored only on this device and is never synced.',
      ),
      findsOneWidget,
    );
    final save = tester.widget<FilledButton>(find.byKey(_tokenSaveKey));
    expect(save.onPressed, isNull);
    expect(find.byKey(_tokenClearKey), findsNothing);

    // The visibility toggle is the only way to show what was typed.
    await tester.tap(find.byTooltip('Show'));
    await tester.pump();
    expect(
      tester.widget<TextField>(find.byKey(_tokenFieldKey)).obscureText,
      isFalse,
    );
  });

  testWidgets('saving stores a trimmed token and updates status', (
    tester,
  ) async {
    await tester.pumpWidget(_aboutApp());
    await tester.pumpAndSettle();

    await _openTokenDialog(tester);
    expect(
      find.text(
        'Not configured. Required to check for updates in the private repository.',
      ),
      findsOneWidget,
    );

    await tester.enterText(
      find.byKey(_tokenFieldKey),
      '  ghp_widget_test_token  ',
    );
    await tester.pump();
    await tester.tap(find.byKey(_tokenSaveKey));
    await tester.pump();
    await _finishSave(tester);

    expect(appdata.settings['githubAccessToken'], 'ghp_widget_test_token');
    expect(find.byKey(_tokenFieldKey), findsNothing);
    expect(find.text('Configured. Tap to replace or clear.'), findsOneWidget);

    // The token is persisted locally but excluded from the sync payload.
    final local =
        jsonDecode(File('${temporary.path}/appdata.json').readAsStringSync())
            as Map<String, dynamic>;
    expect(
      (local['settings'] as Map<String, dynamic>)['githubAccessToken'],
      'ghp_widget_test_token',
    );
    final forSync =
        jsonDecode(File('${temporary.path}/syncdata.json').readAsStringSync())
            as Map<String, dynamic>;
    expect(
      (forSync['settings'] as Map<String, dynamic>).containsKey(
        'githubAccessToken',
      ),
      isFalse,
    );
  });

  testWidgets('existing token is never prefilled and can be cleared', (
    tester,
  ) async {
    appdata.settings['githubAccessToken'] = 'ghp_existing_token';
    await tester.pumpWidget(_aboutApp());
    await tester.pumpAndSettle();

    await _openTokenDialog(tester);
    final field = tester.widget<TextField>(find.byKey(_tokenFieldKey));
    expect(field.controller!.text, isEmpty);
    expect(field.obscureText, isTrue);
    expect(find.byKey(_tokenClearKey), findsOneWidget);

    await tester.tap(find.byKey(_tokenClearKey));
    await tester.pump();
    await _finishSave(tester);

    expect(appdata.settings['githubAccessToken'], '');
    expect(find.byKey(_tokenFieldKey), findsNothing);
    expect(
      find.text(
        'Not configured. Required to check for updates in the private repository.',
      ),
      findsOneWidget,
    );

    await _openTokenDialog(tester);
    expect(find.byKey(_tokenClearKey), findsNothing);
  });

  testWidgets('cancel leaves the existing token untouched', (tester) async {
    appdata.settings['githubAccessToken'] = 'ghp_keep_me';
    await tester.pumpWidget(_aboutApp());
    await tester.pumpAndSettle();

    await _openTokenDialog(tester);
    await tester.enterText(find.byKey(_tokenFieldKey), 'ghp_discard_me');
    await tester.pump();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(appdata.settings['githubAccessToken'], 'ghp_keep_me');
    expect(find.byKey(_tokenFieldKey), findsNothing);
    expect(find.text('Configured. Tap to replace or clear.'), findsOneWidget);
  });
}
