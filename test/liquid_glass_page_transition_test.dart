import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/liquid_glass/liquid_glass_page_transition.dart';
import 'package:venera/foundation/app_page_route.dart';

void main() {
  testWidgets('rim painter is mounted while a route is moving', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () {
                  Navigator.of(context).push(
                    AppPageRoute<void>(
                      pageTransitionsBuilder:
                          const MiuixLiquidGlassPageTransitionsBuilder(),
                      builder: (_) =>
                          const Scaffold(body: Center(child: Text('DETAIL'))),
                    ),
                  );
                },
                child: const Text('OPEN'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('OPEN'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final rim = find.byWidgetPredicate(
      (widget) =>
          widget is CustomPaint &&
          widget.painter is MiuixGlassPageRimPainter,
    );
    expect(rim, findsOneWidget);
  });

  testWidgets('reduce motion skips the rim decoration', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () {
                  Navigator.of(context).push(
                    AppPageRoute<void>(
                      pageTransitionsBuilder:
                          const MiuixLiquidGlassPageTransitionsBuilder(),
                      builder: (_) =>
                          const Scaffold(body: Center(child: Text('DETAIL'))),
                    ),
                  );
                },
                child: const Text('OPEN'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('OPEN'));
    await tester.pump();

    final rim = find.byWidgetPredicate(
      (widget) =>
          widget is CustomPaint &&
          widget.painter is MiuixGlassPageRimPainter,
    );
    expect(rim, findsNothing);
  });

  testWidgets('high contrast (reduce transparency) skips the rim decoration', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(highContrast: true),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () {
                  Navigator.of(context).push(
                    AppPageRoute<void>(
                      pageTransitionsBuilder:
                          const MiuixLiquidGlassPageTransitionsBuilder(),
                      builder: (_) =>
                          const Scaffold(body: Center(child: Text('DETAIL'))),
                    ),
                  );
                },
                child: const Text('OPEN'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('OPEN'));
    await tester.pump();

    final rim = find.byWidgetPredicate(
      (widget) =>
          widget is CustomPaint &&
          widget.painter is MiuixGlassPageRimPainter,
    );
    expect(rim, findsNothing);
  });
}
