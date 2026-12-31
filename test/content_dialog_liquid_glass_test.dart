import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/components.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/translations.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await AppTranslation.init();
    appdata.settings['language'] = 'en-US';
  });

  setUp(() {
    appdata.settings[kSystemStyleKey] = AppSystemStyle.liquidGlass.value;
  });

  tearDown(() {
    appdata.settings[kSystemStyleKey] = AppSystemStyle.material.value;
  });

  testWidgets(
    'ContentDialog glass mode uses a solid parent surface with solid actions',
    (tester) async {
      var saved = 0;
      var cancelled = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ContentDialog(
              title: 'Custom content',
              content: const Text('Arbitrary body content'),
              actions: [
                OutlinedButton(
                  onPressed: () => cancelled++,
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => saved++,
                  child: const Text('Save'),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Custom content'), findsOneWidget);
      expect(find.text('Arbitrary body content'), findsOneWidget);

      // Parent surface is solid: no glass container shader layer is built and
      // descendants inherit the solid surface style.
      final container = find.byType(GlassContainer);
      expect(container, findsOneWidget);
      expect(
        find.descendant(of: container, matching: find.byType(AdaptiveGlass)),
        findsNothing,
      );
      expect(
        InheritedGlassSurfaceStyle.maybeOf(
          tester.element(find.text('Arbitrary body content')),
        ),
        GlassSurfaceStyle.solid,
      );

      // Nested action buttons are explicitly zero-shader solid surfaces.
      final closeButton = tester.widget<GlassIconButton>(
        find.byType(GlassIconButton),
      );
      expect(closeButton.surfaceStyle, GlassSurfaceStyle.solid);
      expect(closeButton.quality, isNull);
      expect(closeButton.semanticLabel, 'Close');

      // Includes the action buttons and the GlassButton rendered inside the
      // close GlassIconButton; every nested button must be solid.
      final glassButtons = tester
          .widgetList<GlassButton>(find.byType(GlassButton))
          .toList();
      expect(glassButtons, isNotEmpty);
      for (final button in glassButtons) {
        expect(button.surfaceStyle, GlassSurfaceStyle.solid);
        expect(button.quality, isNull);
      }
      expect(find.widgetWithText(GlassButton, 'Save'), findsOneWidget);
      expect(find.widgetWithText(GlassButton, 'Cancel'), findsOneWidget);

      await tester.tap(find.widgetWithText(GlassButton, 'Save'));
      await tester.pump();
      expect(saved, 1);

      await tester.tap(find.widgetWithText(GlassButton, 'Cancel'));
      await tester.pump();
      expect(cancelled, 1);

      final dialog = tester.widget<Dialog>(find.byType(Dialog));
      expect(dialog.backgroundColor, Colors.transparent);
      expect(tester.takeException(), isNull);
    },
  );
}
