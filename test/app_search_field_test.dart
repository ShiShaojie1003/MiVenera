import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/components.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/translations.dart';

Widget _miuixWrap(Widget child, {double width = 340}) {
  return MaterialApp(
    theme: MiuixTheme.apply(
      ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue)),
    ),
    home: Scaffold(
      body: Center(
        child: SizedBox(width: width, child: child),
      ),
    ),
  );
}

/// Guards the shared search input introduced for issue #196: every search box
/// in the app now renders through [AppSearchField], so its clear affordance and
/// its ability to sit inside a 52px app bar are load-bearing.
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await AppTranslation.init();
  });

  Widget wrap(Widget child) {
    return MaterialApp(
      home: Scaffold(body: Center(child: child)),
    );
  }

  testWidgets('clear button shows only with text and reports the empty value', (
    tester,
  ) async {
    var controller = TextEditingController();
    addTearDown(controller.dispose);
    var changes = <String>[];

    await tester.pumpWidget(
      wrap(AppSearchField(controller: controller, onChanged: changes.add)),
    );

    expect(find.byIcon(Icons.clear), findsNothing);

    await tester.enterText(find.byType(TextField), 'abc');
    await tester.pump();
    expect(find.byIcon(Icons.clear), findsOneWidget);
    expect(changes, ['abc']);

    await tester.tap(find.byIcon(Icons.clear));
    await tester.pump();
    expect(controller.text, isEmpty);
    expect(changes, ['abc', '']);
    expect(find.byIcon(Icons.clear), findsNothing);
  });

  testWidgets('onTap renders a button instead of a text input', (tester) async {
    var taps = 0;
    await tester.pumpWidget(wrap(AppSearchField(onTap: () => taps++)));

    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.byIcon(Icons.search));
    expect(taps, 1);
  });

  testWidgets(
    'Miuix field uses the shared glass pill with a transparent centred input',
    (tester) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _miuixWrap(AppSearchField(controller: controller)),
      );
      await tester.pump();

      // The Miuix input theme fills every TextField by default; the search
      // pill must explicitly opt out so no dark block covers the glass.
      expect(find.byType(AppGlassSurface), findsOneWidget);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.decoration!.filled, isFalse);
      expect(field.decoration!.fillColor, Colors.transparent);

      final surfaceRect = tester.getRect(find.byType(AppSearchField));
      final iconRect = tester.getRect(find.byIcon(Icons.search));
      final inputRect = tester.getRect(find.byType(TextField));
      expect(iconRect.center.dy, closeTo(surfaceRect.center.dy, 0.75));
      expect(inputRect.center.dy, closeTo(surfaceRect.center.dy, 1.0));
      expect(inputRect.left, greaterThan(iconRect.right));

      // The clear button lives inside the same pill as the input.
      await tester.enterText(find.byType(TextField), 'abc');
      await tester.pump();
      expect(
        find.descendant(
          of: find.byType(AppSearchField),
          matching: find.byIcon(Icons.clear),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'SliverSearchBar keeps the icon, transparent field and centred text',
    (tester) async {
      final controller = SearchBarController();
      await tester.pumpWidget(
        _miuixWrap(
          CustomScrollView(slivers: [SliverSearchBar(controller: controller)]),
          width: 390,
        ),
      );
      await tester.pump();

      final surface = find.byType(MiuixSearchHeroSurface);
      expect(surface, findsOneWidget);
      expect(
        find.descendant(of: surface, matching: find.byType(AppGlassSurface)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: surface, matching: find.byIcon(Icons.search)),
        findsOneWidget,
      );
      final field = tester.widget<TextField>(
        find.descendant(of: surface, matching: find.byType(TextField)),
      );
      expect(field.decoration!.filled, isFalse);
      expect(field.decoration!.fillColor, Colors.transparent);

      final surfaceRect = tester.getRect(surface);
      final iconRect = tester.getRect(
        find.descendant(of: surface, matching: find.byIcon(Icons.search)),
      );
      final inputRect = tester.getRect(
        find.descendant(of: surface, matching: find.byType(TextField)),
      );
      expect(iconRect.center.dy, closeTo(surfaceRect.center.dy, 0.75));
      expect(inputRect.center.dy, closeTo(surfaceRect.center.dy, 1.0));

      await tester.enterText(
        find.descendant(of: surface, matching: find.byType(TextField)),
        'query',
      );
      await tester.pump();
      expect(
        find.descendant(of: surface, matching: find.byIcon(Icons.clear)),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('toolbar height fits inside an app bar row', (tester) async {
    var controller = TextEditingController(text: 'x');
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      wrap(
        SizedBox(
          height: 52,
          width: 320,
          child: Row(
            children: [
              Expanded(
                child: AppSearchField(
                  controller: controller,
                  height: AppSearchField.toolbarHeight,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.byType(AppSearchField)).height,
      AppSearchField.toolbarHeight,
    );
  });

  testWidgets('fits as a SliverAppbar title without overflowing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    var controller = TextEditingController(text: 'x');
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SmoothCustomScrollView(
            slivers: [
              SliverAppbar(
                title: AppSearchField(
                  controller: controller,
                  height: AppSearchField.toolbarHeight,
                ),
              ),
              SliverList.builder(
                itemCount: 40,
                itemBuilder: (context, index) => SizedBox(height: 60),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.byType(AppSearchField)).height,
      AppSearchField.toolbarHeight,
    );
  });

  testWidgets('SmoothCustomScrollView carries the shared thumb by default', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SmoothCustomScrollView(
            slivers: [
              SliverList.builder(
                itemCount: 40,
                itemBuilder: (context, index) => SizedBox(height: 60),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(AppScrollBar), findsOneWidget);
  });
}
