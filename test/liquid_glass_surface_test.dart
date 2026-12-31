import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:venera/components/liquid_glass/liquid_glass_bootstrap.dart';
import 'package:venera/components/liquid_glass/liquid_glass_quality_policy.dart';
import 'package:venera/components/liquid_glass/miuix_liquid_glass_surface.dart';
import 'package:venera/components/liquid_glass/miuix_liquid_side_rail.dart';

Widget _wrap(Widget child, {bool highContrast = false}) {
  return MaterialApp(
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(highContrast: highContrast),
        child: Scaffold(body: Center(child: child)),
      ),
    ),
  );
}

void main() {
  group('MiuixLiquidGlassSurface', () {
    testWidgets('solid tier paints the fallback and never mounts glass', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const MiuixLiquidGlassSurface(
            role: LiquidGlassRole.searchBar,
            qualityOverride: LiquidGlassTier.solid,
            solidFallback: _fallback,
            child: Text('CHILD'),
          ),
        ),
      );

      expect(find.text('FALLBACK'), findsOneWidget);
      expect(find.text('CHILD'), findsNothing);
      expect(find.byType(AdaptiveGlass), findsNothing);
    });

    testWidgets('shader tiers mount AdaptiveGlass with the mapped quality', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const MiuixLiquidGlassSurface(
            role: LiquidGlassRole.searchBar,
            qualityOverride: LiquidGlassTier.standard,
            child: SizedBox(width: 42, height: 42),
          ),
        ),
      );

      final glass = tester.widget<AdaptiveGlass>(find.byType(AdaptiveGlass));
      expect(glass.quality, GlassQuality.standard);
      expect(
        tester.getSize(find.byType(MiuixLiquidGlassSurface)),
        const Size(42, 42),
      );
    });

    testWidgets(
      'reduce transparency (high contrast) degrades to the fallback',
      (tester) async {
        await tester.pumpWidget(
          _wrap(
            const MiuixLiquidGlassSurface(
              role: LiquidGlassRole.bottomBar,
              solidFallback: _fallback,
              child: Text('CHILD'),
            ),
            highContrast: true,
          ),
        );

        expect(find.text('FALLBACK'), findsOneWidget);
        expect(find.byType(AdaptiveGlass), findsNothing);
      },
    );

    testWidgets('solid fallback preserves its accessibility label', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const MiuixLiquidGlassSurface(
            role: LiquidGlassRole.searchBar,
            qualityOverride: LiquidGlassTier.solid,
            semanticsLabel: 'Search field',
            solidFallback: _fallback,
            child: SizedBox.square(dimension: 42),
          ),
        ),
      );

      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Semantics && widget.properties.label == 'Search field',
        ),
        findsOneWidget,
      );
    });

    testWidgets('solid tier without a fallback paints a flat surface', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const MiuixLiquidGlassSurface(
            role: LiquidGlassRole.listItem,
            qualityOverride: LiquidGlassTier.solid,
            child: Text('FLAT'),
          ),
        ),
      );

      expect(find.text('FLAT'), findsOneWidget);
      expect(find.byType(AdaptiveGlass), findsNothing);
    });
  });

  group('MiuixSideRailMetrics', () {
    test('width and label progress follow one rail progress', () {
      expect(MiuixSideRailMetrics.widthFor(0), 72);
      expect(MiuixSideRailMetrics.widthFor(0.5), 148);
      expect(MiuixSideRailMetrics.widthFor(1), 224);
      expect(MiuixSideRailMetrics.widthFor(-1), 72);
      expect(MiuixSideRailMetrics.widthFor(2), 224);

      expect(MiuixSideRailMetrics.labelOpacityFor(0), 0);
      expect(MiuixSideRailMetrics.labelOpacityFor(0.25), 0);
      expect(MiuixSideRailMetrics.labelOpacityFor(0.625), closeTo(0.5, 1e-6));
      expect(MiuixSideRailMetrics.labelOpacityFor(1), 1);

      expect(MiuixSideRailMetrics.labelOffsetFor(0), -8);
      expect(MiuixSideRailMetrics.labelOffsetFor(1), 0);
      expect(MiuixSideRailMetrics.iconOffsetFor(0), 2);
      expect(MiuixSideRailMetrics.iconOffsetFor(1), 0);
      expect(MiuixSideRailMetrics.cornerRadiusFor(0), 16);
      expect(
        MiuixSideRailMetrics.cornerRadiusFor(1),
        MiuixSideRailMetrics.maxCornerRadius,
      );
    });
  });

  group('MiuixLiquidSideRail', () {
    testWidgets('width follows progress and content is paint-isolated', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const SizedBox(
            height: 300,
            child: MiuixLiquidSideRail(progress: 0, child: Text('RAIL')),
          ),
        ),
      );
      expect(
        tester.getSize(find.byType(MiuixLiquidSideRail)).width,
        closeTo(72, 0.01),
      );
      expect(
        find.descendant(
          of: find.byType(MiuixLiquidSideRail),
          matching: find.byType(RepaintBoundary),
        ),
        findsWidgets,
      );
      expect(find.text('RAIL'), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          const SizedBox(
            height: 300,
            child: MiuixLiquidSideRail(progress: 1, child: Text('RAIL')),
          ),
        ),
      );
      expect(
        tester.getSize(find.byType(MiuixLiquidSideRail)).width,
        closeTo(224, 0.01),
      );
    });

    testWidgets('falls back to solid when the policy requires it', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const SizedBox(
            height: 300,
            child: MiuixLiquidSideRail(
              progress: 1,
              solidFallback: _fallback,
              child: Text('RAIL'),
            ),
          ),
          highContrast: true,
        ),
      );
      expect(find.text('FALLBACK'), findsOneWidget);
      expect(find.byType(AdaptiveGlass), findsNothing);
    });
  });

  group('LiquidGlassBootstrap', () {
    testWidgets('start is idempotent and never throws', (tester) async {
      LiquidGlassBootstrap.debugReset();
      addTearDown(LiquidGlassBootstrap.debugReset);

      final first = LiquidGlassBootstrap.start(
        enablePerformanceMonitor: false,
        warmUpMode: GlassWarmUpMode.never,
      );
      final second = LiquidGlassBootstrap.start(
        enablePerformanceMonitor: false,
        warmUpMode: GlassWarmUpMode.never,
      );
      expect(identical(first, second), isTrue);
      await first;
      expect(LiquidGlassBootstrap.started, isTrue);
      expect(LiquidGlassBootstrap.settled, isTrue);
    });

    testWidgets('wrap keeps the child mounted in adaptive quality scope', (
      tester,
    ) async {
      final previousStyle = appdata.settings['systemStyle'];
      appdata.settings['systemStyle'] = 'liquidGlass';
      addTearDown(() {
        appdata.settings['systemStyle'] = previousStyle ?? 'miuix';
      });
      await tester.pumpWidget(
        LiquidGlassBootstrap.wrap(
          const MaterialApp(home: Scaffold(body: Text('WRAPPED'))),
        ),
      );
      expect(find.text('WRAPPED'), findsOneWidget);
      expect(find.byType(GlassAdaptiveScope), findsOneWidget);
      expect(find.byType(GlassAccessibilityScope), findsOneWidget);
    });
  });
}

Widget _fallback(BuildContext context) => const Text('FALLBACK');
