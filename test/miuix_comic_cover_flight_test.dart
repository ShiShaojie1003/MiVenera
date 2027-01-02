import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/theme/miuix/miuix_comic_cover_flight.dart';
import 'package:venera/theme/miuix/miuix_motion.dart';

void main() {
  testWidgets('cover flight uses the same provider and a linear rect tween', (
    tester,
  ) async {
    final provider = MemoryImage(Uint8List.fromList([1, 2, 3]));
    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        home: Scaffold(
          body: Center(
            child: MiuixComicCoverFlight(
              tag: 'cover-test',
              image: provider,
              borderRadius: 8,
              aspectRatio: 0.72,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  navigatorKey.currentState!.push(
                    MaterialPageRoute<void>(
                      builder: (_) => Scaffold(
                        body: Center(
                          child: MiuixComicCoverFlight(
                            tag: 'cover-test',
                            image: provider,
                            borderRadius: 14,
                            aspectRatio: 0.72,
                            child: const SizedBox(width: 120, height: 160),
                          ),
                        ),
                      ),
                    ),
                  );
                },
                child: const SizedBox(width: 60, height: 80),
              ),
            ),
          ),
        ),
      ),
    );

    final sourceHero = tester.widget<Hero>(find.byType(Hero));
    expect(
      sourceHero.createRectTween!(
        const Rect.fromLTWH(0, 0, 60, 80),
        const Rect.fromLTWH(0, 0, 120, 160),
      ),
      isA<RectTween>(),
    );
    expect(
      sourceHero.createRectTween!(Rect.zero, Rect.zero),
      isNot(isA<MaterialRectArcTween>()),
    );

    await tester.tap(find.byType(MiuixComicCoverFlight).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));

    final shuttle = find.byKey(
      const ValueKey('miuix-comic-cover-flight-shuttle'),
    );
    expect(shuttle, findsOneWidget);
    final image = tester.widget<Image>(
      find.descendant(of: shuttle, matching: find.byType(Image)),
    );
    expect(image.image, provider);
    expect(image.gaplessPlayback, isTrue);
    expect(
      image.fit,
      BoxFit.cover,
      reason:
          'the flight paints the cached cover directly with uniform cover fit',
    );
    expect(image.filterQuality, FilterQuality.low);
    expect(
      find.descendant(of: shuttle, matching: find.byType(FittedBox)),
      findsNothing,
      reason: 'the animated path must not lay out a large FittedBox each frame',
    );
    final clip = tester.widget<ClipRRect>(shuttle);
    final radius = clip.borderRadius as BorderRadius;
    expect(radius.topLeft.x, greaterThan(8));
    expect(radius.topLeft.x, lessThan(14));

    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('cover tile dips on press and springs back on release', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(
          child: MiuixComicCoverFlight(
            tag: 'press-cover',
            image: null,
            borderRadius: 8,
            child: SizedBox(width: 80, height: 120),
          ),
        ),
      ),
    );

    final scaleFinder = find.descendant(
      of: find.byType(MiuixComicCoverFlight),
      matching: find.byType(AnimatedScale),
    );
    expect(tester.widget<AnimatedScale>(scaleFinder).scale, 1.0);

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(MiuixComicCoverFlight)),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.widget<AnimatedScale>(scaleFinder).scale, lessThan(1.0));

    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.widget<AnimatedScale>(scaleFinder).scale, 1.0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cover flight respects reduced motion', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: MiuixComicCoverFlight(
            tag: 'reduced-cover',
            image: null,
            child: SizedBox(width: 42, height: 42),
          ),
        ),
      ),
    );
    expect(find.byType(Hero), findsNothing);
    expect(
      MiuixMotion.reduceMotionOf(tester.element(find.byType(SizedBox))),
      isTrue,
    );
  });
}
