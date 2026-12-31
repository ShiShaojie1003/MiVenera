import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/components.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/translations.dart';

ThemeData _theme() {
  return MiuixTheme.apply(
    ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: Colors.indigo,
        brightness: Brightness.light,
      ),
    ),
  );
}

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
    'Liquid Glass Select sheet shows readable options and reports selection',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      int? selected;
      await tester.pumpWidget(
        MaterialApp(
          theme: _theme(),
          home: Scaffold(
            body: Center(
              child: _SelectHarness(onSelected: (index) => selected = index),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(GlassButton), findsOneWidget);
      await tester.tap(find.byType(GlassButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));

      final option = find.text('Option B');
      expect(option, findsOneWidget);

      final fillFinder = find.byKey(const Key('glass_modal_sheet_fill'));
      expect(fillFinder, findsOneWidget);
      final fill = tester.widget<DecoratedBox>(fillFinder);
      final decoration = fill.decoration as BoxDecoration;
      final fillColor = decoration.color;
      expect(fillColor, isNotNull);
      expect(fillColor!.a, 1.0, reason: 'the sheet fill must be opaque');

      final optionContext = tester.element(option);
      final theme = Theme.of(optionContext);
      expect(fillColor.toARGB32(), theme.colorScheme.surface.toARGB32());

      final textColor = DefaultTextStyle.of(optionContext).style.color;
      expect(textColor, isNotNull);
      expect(textColor!.a, 1.0, reason: 'option text must not be transparent');
      expect(textColor.toARGB32(), theme.colorScheme.onSurface.toARGB32());

      final tile = tester.widget<GlassListTile>(
        find.ancestor(of: option, matching: find.byType(GlassListTile)),
      );
      expect(
        tile.titleStyle?.color?.toARGB32(),
        theme.colorScheme.onSurface.toARGB32(),
      );

      await tester.tap(option);
      await tester.pumpAndSettle();

      expect(selected, 1);
      expect(find.byType(GlassListTile), findsNothing);
      expect(find.byKey(const Key('glass_modal_sheet_fill')), findsNothing);
      expect(find.text('Option B'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

class _SelectHarness extends StatefulWidget {
  const _SelectHarness({required this.onSelected});

  final ValueChanged<int> onSelected;

  @override
  State<_SelectHarness> createState() => _SelectHarnessState();
}

class _SelectHarnessState extends State<_SelectHarness> {
  static const _options = ['Option A', 'Option B', 'Option C'];

  var current = _options.first;

  @override
  Widget build(BuildContext context) {
    return Select(
      current: current,
      values: _options,
      onTap: (index) {
        widget.onSelected(index);
        setState(() => current = _options[index]);
      },
    );
  }
}
