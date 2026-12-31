import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/custom_slider.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/pages/reader/reader_glass.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/translations.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory temporary;

  setUpAll(() async {
    temporary = Directory.systemTemp.createTempSync('liquid-glass-reader-');
    App.dataPath = temporary.path;
    await AppTranslation.init();
  });

  tearDownAll(() async {
    await appdata.saveData(false);
    temporary.deleteSync(recursive: true);
  });

  setUp(() {
    appdata.settings['language'] = 'en-US';
    appdata.settings['systemStyle'] = AppSystemStyle.liquidGlass.value;
  });

  tearDown(() {
    appdata.settings['systemStyle'] = AppSystemStyle.material.value;
  });

  Widget wrap(Widget home) {
    return MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(width: 320, child: home),
        ),
      ),
    );
  }

  testWidgets('liquidGlass mode is active and not material/miuix exclusive', (
    tester,
  ) async {
    expect(isLiquidGlassStyle, isTrue);
    expect(isMiuixStyle, isTrue);
  });

  testWidgets('CustomSlider renders GlassSlider and reports changes', (
    tester,
  ) async {
    final values = <double>[];
    await tester.pumpWidget(
      wrap(
        CustomSlider(
          min: 1,
          max: 10,
          value: 5,
          divisions: 9,
          focusNode: FocusNode(),
          onChanged: values.add,
        ),
      ),
    );
    await tester.pump();

    final finder = find.byType(GlassSlider);
    expect(finder, findsOneWidget);
    expect(tester.takeException(), isNull);

    final glassSlider = tester.widget<GlassSlider>(finder);
    glassSlider.onChanged?.call(7);
    expect(values, [7]);

    // Drag from the thumb towards the right end of the track.
    await tester.drag(finder, const Offset(60, 0));
    await tester.pump();
    expect(values.length, greaterThan(1));
    expect(values.last, greaterThan(7));
    expect(tester.takeException(), isNull);
  });

  testWidgets('CustomSlider maps reversed values for GlassSlider', (
    tester,
  ) async {
    final values = <double>[];
    await tester.pumpWidget(
      wrap(
        CustomSlider(
          min: 1,
          max: 10,
          value: 3,
          divisions: 9,
          reversed: true,
          focusNode: FocusNode(),
          onChanged: values.add,
        ),
      ),
    );
    await tester.pump();

    final glassSlider = tester.widget<GlassSlider>(find.byType(GlassSlider));
    expect(glassSlider.value, 8);
    glassSlider.onChanged?.call(2);
    expect(values, [9]);
  });

  testWidgets('ReaderGlassCircleButton renders GlassIconButton and taps', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      wrap(
        ReaderGlassCircleButton(
          icon: Icons.chevron_left,
          tooltip: 'Previous page',
          onPressed: () => taps++,
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(GlassIconButton), findsOneWidget);
    expect(find.byType(BackdropFilter), findsNothing);

    await tester.tap(find.byType(GlassIconButton));
    await tester.pump();
    expect(taps, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ReaderGlassSurface is matte without BackdropFilter blur', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        ReaderGlassSurface(
          blur: 24,
          child: CustomSlider(
            min: 0,
            max: 10,
            value: 2,
            divisions: 10,
            focusNode: FocusNode(),
            onChanged: (_) {},
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.byType(GlassSlider), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
