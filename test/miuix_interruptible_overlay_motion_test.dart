import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/components.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/translations.dart';

const _popupContentKey = ValueKey('popupContent');
const _menuTriggerKey = ValueKey('menuTrigger');
const _glassTriggerKey = ValueKey('glassTrigger');
const _glassMorphKey = ValueKey('appGlassMenuMorph');

Widget _app({required Widget home}) {
  final base = ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: Colors.blue,
      brightness: Brightness.light,
    ),
  );
  return MaterialApp(
    theme: MiuixTheme.apply(base),
    themeAnimationDuration: Duration.zero,
    home: home,
  );
}

double _opacityAround(WidgetTester tester, Finder descendant) {
  final finder = find.ancestor(
    of: descendant,
    matching: find.byType(Opacity),
  );
  expect(finder, findsWidgets, reason: 'expected a route Opacity wrapper');
  return tester.widget<Opacity>(finder.first).opacity;
}

double _scaleAround(WidgetTester tester, Finder descendant) {
  final opacity = find
      .ancestor(of: descendant, matching: find.byType(Opacity))
      .first;
  final transform = find
      .descendant(of: opacity, matching: find.byType(Transform))
      .first;
  return tester.widget<Transform>(transform).transform.entry(0, 0);
}

Rect _glassMenuRect(WidgetTester tester) {
  final rect = appGlassMenuVisualRectForTesting(
    tester.element(find.byKey(_glassMorphKey)),
  );
  expect(rect, isNotNull, reason: 'the glass menu morph should be mounted');
  return rect!;
}

double _glassMenuProgress(WidgetTester tester, Rect anchor) {
  final rect = _glassMenuRect(tester);
  final span = AppGlassMenuMetrics.maxWidth - anchor.width;
  return ((rect.width - anchor.width) / span).clamp(0.0, 1.0).toDouble();
}

class _GlassMenuHarness extends StatelessWidget {
  const _GlassMenuHarness();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          Positioned(
            top: 40,
            right: 16,
            child: Builder(
              builder: (triggerContext) {
                return GestureDetector(
                  key: _glassTriggerKey,
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    final box =
                        triggerContext.findRenderObject()! as RenderBox;
                    final anchor = box.localToGlobal(Offset.zero) & box.size;
                    showAppGlassMenu<String>(
                      context: triggerContext,
                      anchorRect: anchor,
                      items: [
                        for (var i = 0; i < 5; i++)
                          AppGlassMenuItem<String>(
                            value: 'v$i',
                            label: 'Option $i',
                            icon: Icons.circle_outlined,
                          ),
                      ],
                    );
                  },
                  child: const SizedBox(width: 42, height: 42),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await AppTranslation.init();
  });

  testWidgets('popup interrupted by barrier dismissal keeps its progress', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showPopUpWidget(
                context,
                const SizedBox(
                  key: _popupContentKey,
                  width: 120,
                  height: 120,
                ),
              ),
              child: const Text('Open popup'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open popup'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 64));

    final content = find.byKey(_popupContentKey);
    expect(content, findsOneWidget);
    final opacityBefore = _opacityAround(tester, content);
    final scaleBefore = _scaleAround(tester, content);
    expect(opacityBefore, inExclusiveRange(0.05, 0.99));
    expect(scaleBefore, inExclusiveRange(0.985, 1.0));

    await tester.tapAt(const Offset(10, 10));
    await tester.pump();

    expect(content, findsOneWidget);
    expect(
      _opacityAround(tester, content),
      closeTo(opacityBefore, 0.005),
      reason: 'the handoff frame must not jump between enter and exit curves',
    );
    expect(_scaleAround(tester, content), closeTo(scaleBefore, 0.0005));

    await tester.pump(const Duration(milliseconds: 16));
    expect(_opacityAround(tester, content), lessThan(opacityBefore));

    await tester.pumpAndSettle();
    expect(content, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'desktop menu interrupted by barrier dismissal keeps its progress',
    (tester) async {
      await tester.pumpWidget(
        _app(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                key: _menuTriggerKey,
                onPressed: () => showMenuX(context, const Offset(160, 140), [
                  MenuEntry(text: 'First action', onClick: () {}),
                  MenuEntry(text: 'Second action', onClick: () {}),
                ]),
                child: const Text('Open menu'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(_menuTriggerKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 64));

      final menu = find.byType(MenuAnchor);
      expect(menu, findsOneWidget);
      final opacityBefore = _opacityAround(tester, menu);
      final scaleBefore = _scaleAround(tester, menu);
      expect(opacityBefore, inExclusiveRange(0.05, 0.99));
      expect(scaleBefore, inExclusiveRange(0.96, 1.0));

      await tester.tapAt(const Offset(5, 5));
      await tester.pump();

      expect(menu, findsOneWidget);
      expect(
        _opacityAround(tester, menu),
        closeTo(opacityBefore, 0.005),
        reason: 'the handoff frame must not jump between enter and exit curves',
      );
      expect(_scaleAround(tester, menu), closeTo(scaleBefore, 0.0005));

      await tester.pump(const Duration(milliseconds: 16));
      expect(_opacityAround(tester, menu), lessThan(opacityBefore));

      await tester.pumpAndSettle();
      expect(menu, findsNothing);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets('glass menu dismissal interrupting opening keeps its progress', (
    tester,
  ) async {
    await tester.pumpWidget(_app(home: const _GlassMenuHarness()));
    final anchor = tester.getRect(find.byKey(_glassTriggerKey));

    await tester.tap(find.byKey(_glassTriggerKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.byKey(_glassMorphKey), findsOneWidget);

    final progressBefore = _glassMenuProgress(tester, anchor);
    expect(progressBefore, inExclusiveRange(0.1, 0.95));

    await tester.tapAt(const Offset(20, 300));
    await tester.pump();

    expect(find.byKey(_glassMorphKey), findsOneWidget);
    final progressHandoff = _glassMenuProgress(tester, anchor);
    expect(
      (progressHandoff - progressBefore).abs(),
      lessThan(0.03),
      reason:
          'the handoff frame must continue from $progressBefore, '
          'not jump to $progressHandoff',
    );

    await tester.pump(const Duration(milliseconds: 16));
    final progressNext = _glassMenuProgress(tester, anchor);
    expect(progressNext, lessThan(progressHandoff));

    await tester.pumpAndSettle();
    expect(find.byKey(_glassMorphKey), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
