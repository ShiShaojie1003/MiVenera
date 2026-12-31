import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/components.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/pages/settings/settings_page.dart';
import 'package:venera/utils/translations.dart';

/// The provider editor is a ContentDialog, whose content sits inside an
/// IntrinsicWidth. Anything in there that refuses intrinsic measurement throws
/// during layout (see the QR-dialog regression), so pumping the add-provider
/// dialog and switching service type exercises that path headlessly.
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await AppTranslation.init();
  });

  testWidgets('add-provider dialog lays out and switches service type', (
    tester,
  ) async {
    // The page opens its dialog on App.rootContext, so the root navigator key
    // has to be the one driving this tree.
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: App.rootNavigatorKey,
        home: const LlmProvidersPage(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Default kind shows the endpoint fields.
    expect(find.text("LLM API URL".tl), findsOneWidget);

    await tester.tap(find.text("Google Translate".tl).last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Google Translate uses the built-in endpoint.
    expect(find.text("LLM API URL".tl), findsNothing);
    expect(find.text("LLM API Key".tl), findsNothing);

    await tester.tap(find.text("Custom translation script".tl).last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text("Edit translation script".tl), findsOneWidget);
    await tester.ensureVisible(find.text("Edit translation script".tl));
    await tester.tap(find.text("Edit translation script".tl));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text("Test script".tl), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text("AI model".tl).last);
    await tester.tap(find.text("AI model".tl).last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text("LLM API URL".tl), findsOneWidget);
  });

  testWidgets('model picker uses the shared search field to filter models', (
    tester,
  ) async {
    final selected = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 460,
            height: 360,
            child: LlmModelPicker(
              models: const ['gpt-4o', 'gpt-4o-mini', 'claude-3'],
              selected: 'gpt-4o',
              onSelected: selected.add,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final appSearch = find.byType(AppSearchField);
    expect(appSearch, findsOneWidget);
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
    expect(find.byType(ListTile), findsNWidgets(3));

    await tester.enterText(searchField, 'mini');
    await tester.pump();
    expect(find.byType(ListTile), findsOneWidget);
    expect(find.text('gpt-4o-mini'), findsOneWidget);
    expect(
      find.descendant(of: appSearch, matching: find.byIcon(Icons.clear)),
      findsOneWidget,
    );

    await tester.tap(find.byIcon(Icons.clear));
    await tester.pump();
    expect(find.byType(ListTile), findsNWidgets(3));
    expect(tester.widget<TextField>(searchField).controller!.text, isEmpty);

    await tester.tap(find.text('claude-3'));
    expect(selected, ['claude-3']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('script editor fits a narrow screen', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: App.rootNavigatorKey,
        home: const LlmProvidersPage(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    await tester.tap(find.text("Custom translation script".tl).last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text("Edit translation script".tl));
    await tester.tap(find.text("Edit translation script".tl));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text("Test script".tl), findsOneWidget);
  });
}
