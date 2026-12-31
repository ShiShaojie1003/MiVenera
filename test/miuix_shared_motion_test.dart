import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/components.dart';
import 'package:venera/foundation/comic_source/comic_source.dart';
import 'package:venera/theme/miuix/miuix_motion.dart';
import 'package:venera/theme/miuix/miuix_shared_motion.dart';

void main() {
  test('shared tags stay namespaced and deterministic', () {
    expect(
      MiuixSharedTags.comicCover('home:history:local:comic-1'),
      'miuix.comic.cover:home:history:local:comic-1',
    );
    expect(MiuixSharedTags.comicTitle(42), 'miuix.comic.title:42');
    expect(
      MiuixSharedTags.imageFavorite('source', 'comic-1', 2, 7),
      'miuix.image:source:comic-1:2:7',
    );
    expect(MiuixSharedTags.settingsCategory(4), 'miuix.settings.category:4');
    expect(MiuixSharedTags.search, 'miuix.global.search');
  });

  testWidgets('shared Hero enables gesture transitions', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: MiuixSharedHero(
            tag: MiuixSharedTags.search,
            child: SizedBox(width: 42, height: 42),
          ),
        ),
      ),
    );

    final hero = tester.widget<Hero>(find.byType(Hero));
    expect(hero.transitionOnUserGestures, isTrue);
    expect(hero.curve, MiuixMotion.emphasised);
    expect(hero.reverseCurve, MiuixMotion.exit);
  });

  testWidgets(
    'shared Hero push interrupted by pop keeps radius continuous and switches surface',
    (tester) async {
      final navigatorKey = GlobalKey<NavigatorState>();
      const sourceColor = Color(0xFF102030);
      const destinationColor = Color(0xFF405060);
      const sourceRadius = 4.0;
      const destinationRadius = 40.0;
      const sourceKey = ValueKey('hero-source-child');
      const destinationKey = ValueKey('hero-destination-child');

      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          home: Scaffold(
            body: Center(
              child: MiuixSharedHero(
                tag: 'interruptible',
                borderRadius: sourceRadius,
                backgroundColor: sourceColor,
                child: GestureDetector(
                  key: sourceKey,
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    navigatorKey.currentState!.push(
                      PageRouteBuilder<void>(
                        transitionDuration: const Duration(milliseconds: 400),
                        reverseTransitionDuration: const Duration(
                          milliseconds: 400,
                        ),
                        pageBuilder: (context, animation, secondaryAnimation) =>
                            Scaffold(
                              body: Center(
                                child: MiuixSharedHero(
                                  tag: 'interruptible',
                                  borderRadius: destinationRadius,
                                  backgroundColor: destinationColor,
                                  child: const SizedBox(
                                    key: destinationKey,
                                    width: 120,
                                    height: 120,
                                  ),
                                ),
                              ),
                            ),
                        transitionsBuilder:
                            (context, animation, secondaryAnimation, child) =>
                                child,
                      ),
                    );
                  },
                  child: const SizedBox(width: 48, height: 48),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(sourceKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      Material shuttleMaterial() {
        return tester.widget<Material>(
          find.byWidgetPredicate(
            (widget) =>
                widget is Material &&
                (widget.color == sourceColor ||
                    widget.color == destinationColor),
          ),
        );
      }

      double shuttleRadius() {
        final radius = shuttleMaterial().borderRadius;
        expect(radius, isA<BorderRadius>());
        return (radius! as BorderRadius).topLeft.x;
      }

      expect(find.byKey(destinationKey), findsOneWidget);
      expect(shuttleMaterial().color, destinationColor);
      final midRadius = shuttleRadius();
      expect(midRadius, greaterThan(sourceRadius + 4));
      expect(midRadius, lessThan(destinationRadius - 4));

      navigatorKey.currentState!.pop();
      await tester.pump();

      final handoffRadius = shuttleRadius();
      expect(find.byKey(destinationKey), findsNothing);
      expect(find.byKey(sourceKey), findsOneWidget);
      expect(shuttleMaterial().color, sourceColor);
      expect((handoffRadius - midRadius).abs(), lessThan(0.25));

      await tester.pump(const Duration(milliseconds: 16));
      final laterRadius = shuttleRadius();
      expect(laterRadius, lessThan(handoffRadius));
      expect((handoffRadius - laterRadius).abs(), lessThan(8));

      await tester.pumpAndSettle();
      expect(find.byKey(destinationKey), findsNothing);
      expect(find.byKey(sourceKey), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'cover hero keeps the outgoing loaded image visible throughout push and pop',
    (tester) async {
      final navigatorKey = GlobalKey<NavigatorState>();
      const sourceKey = ValueKey('hero-loaded-cover');
      const destinationKey = ValueKey('hero-destination-cover');

      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          home: Scaffold(
            body: Center(
              child: MiuixSharedHero(
                tag: 'cover-flight',
                keepSourceSurface: true,
                child: GestureDetector(
                  key: sourceKey,
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    navigatorKey.currentState!.push(
                      MaterialPageRoute<void>(
                        builder: (_) => Scaffold(
                          body: Center(
                            child: MiuixSharedHero(
                              tag: 'cover-flight',
                              keepSourceSurface: true,
                              borderRadius: 14,
                              child: const SizedBox(
                                key: destinationKey,
                                width: 140,
                                height: 190,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                  child: const SizedBox(width: 70, height: 96),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(sourceKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      // Mid-flight must paint the already-loaded outgoing visual, not the
      // destination's fresh state (which may still be decoding).
      expect(find.byKey(sourceKey), findsOneWidget);
      expect(find.byKey(destinationKey), findsNothing);

      await tester.pumpAndSettle();
      expect(find.byKey(destinationKey), findsOneWidget);

      navigatorKey.currentState!.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      // On pop the detail cover was on screen: keep it visible while closing.
      expect(find.byKey(destinationKey), findsOneWidget);
      expect(find.byKey(sourceKey), findsNothing);

      await tester.pumpAndSettle();
      expect(find.byKey(sourceKey), findsOneWidget);
      expect(find.byKey(destinationKey), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'default Hero keeps Flutter offstage placeholder instead of duplicating source',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: MiuixSharedHero(
              tag: 'placeholder',
              child: SizedBox(
                key: ValueKey('hero-source-content'),
                width: 42,
                height: 42,
              ),
            ),
          ),
        ),
      );
      final hero = tester.widget<Hero>(find.byType(Hero));
      expect(hero.placeholderBuilder, isNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('disabled shared Hero does not create a Hero', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: MiuixSharedHero(
            tag: 'disabled',
            enabled: false,
            child: SizedBox(width: 42, height: 42),
          ),
        ),
      ),
    );
    expect(find.byType(Hero), findsNothing);
  });

  testWidgets('reduced motion bypasses the shared Hero', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: Scaffold(
            body: MiuixSharedHero(
              tag: 'reduced',
              child: SizedBox(width: 42, height: 42),
            ),
          ),
        ),
      ),
    );
    expect(find.byType(Hero), findsNothing);
  });

  testWidgets('comic tile only creates a Hero when heroID is present', (
    tester,
  ) async {
    const comic = Comic(
      'title',
      '',
      'id',
      null,
      null,
      '',
      'source',
      null,
      null,
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: SimpleComicTile(comic: comic)),
      ),
    );
    expect(find.byType(Hero), findsNothing);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: SimpleComicTile(comic: comic, heroID: 7)),
      ),
    );
    final hero = tester.widget<Hero>(find.byType(Hero));
    expect(hero.tag, MiuixSharedTags.comicCover(7));
    expect(hero.transitionOnUserGestures, isTrue);
  });
}
