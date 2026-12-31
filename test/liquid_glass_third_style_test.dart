import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:venera/components/liquid_glass/liquid_glass_bootstrap.dart';
import 'package:venera/components/liquid_glass/liquid_glass_helpers.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Object? previousStyle;
  setUp(() {
    previousStyle = appdata.settings[kSystemStyleKey];
  });
  tearDown(() {
    appdata.settings[kSystemStyleKey] = previousStyle;
  });

  test('liquidGlass style id parses and keeps modern shell active', () {
    expect(AppSystemStyle.fromValue('liquidGlass'), AppSystemStyle.liquidGlass);
    expect(AppSystemStyle.liquidGlass.value, 'liquidGlass');

    appdata.settings[kSystemStyleKey] = 'liquidGlass';
    expect(currentSystemStyle, AppSystemStyle.liquidGlass);
    expect(isLiquidGlassStyle, isTrue);
    expect(isMiuixStyle, isTrue);

    appdata.settings[kSystemStyleKey] = 'miuix';
    expect(isLiquidGlassStyle, isFalse);
    expect(isMiuixStyle, isTrue);

    appdata.settings[kSystemStyleKey] = 'material';
    expect(isLiquidGlassStyle, isFalse);
    expect(isMiuixStyle, isFalse);
  });

  testWidgets('iOS 27 theme baseline is configured in wrap', (tester) async {
    final theme = buildLiquidGlassThemeData();
    expect(theme.style, GlassStyle.ios27);

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => LiquidGlassBootstrap.wrap(child!),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () {},
              child: Text(
                liquidGlassControlQuality(context).name,
                textDirection: TextDirection.ltr,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byType(TextButton), findsOneWidget);
  });
}
