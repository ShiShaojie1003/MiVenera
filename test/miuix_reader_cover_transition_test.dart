import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/foundation/app_page_route.dart';
import 'package:venera/theme/miuix/miuix_motion.dart';
import 'package:venera/theme/miuix/miuix_reader_cover_transition.dart';

void main() {
  testWidgets(
    'reader cover expands from details bounds without a second slide animation',
    (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final navigatorKey = GlobalKey<NavigatorState>();
      const sourceRect = Rect.fromLTWH(24, 90, 72, 100);
      final cover = MemoryImage(Uint8List(0));
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          home: Scaffold(
            body: TextButton(
              onPressed: () {
                navigatorKey.currentState!.push<void>(
                  AppPageRoute<void>(
                    customTransitionDuration: MiuixMotion.readerOpen,
                    customReverseTransitionDuration: MiuixMotion.readerClose,
                    pageTransitionsBuilder:
                        MiuixReaderCoverPageTransitionsBuilder(
                          sourceRect: sourceRect,
                          coverImage: cover,
                        ),
                    builder: (_) => const Scaffold(
                      body: Center(child: Text('READER DESTINATION')),
                    ),
                  ),
                );
              },
              child: const Text('OPEN READER'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('OPEN READER'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      final flight = find.byKey(const ValueKey('miuix-reader-cover-flight'));
      expect(flight, findsOneWidget);
      final pushedRect = tester.getRect(flight);
      expect(pushedRect.width, greaterThan(sourceRect.width));
      expect(pushedRect.width, lessThan(400));
      // The route is a pure expansion: the reader page itself must not slide
      // horizontally while the cover grows (the old duplicate animation).
      expect(tester.getCenter(find.text('READER DESTINATION')).dx, 200);

      navigatorKey.currentState!.pop();
      await tester.pump();
      final popStartRect = tester.getRect(flight);
      expect((popStartRect.width - pushedRect.width).abs(), lessThan(18));
      // The pop starts from a partial push, so the route has less than the full
      // reverse duration left; sample early before it finishes.
      await tester.pump(const Duration(milliseconds: 40));
      expect(tester.getRect(flight).width, lessThan(popStartRect.width));

      await tester.pumpAndSettle();
      expect(find.text('OPEN READER'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('miuix-reader-cover-flight')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('reader without cover expands from the tapped button rect', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final navigatorKey = GlobalKey<NavigatorState>();
    const buttonRect = Rect.fromLTWH(40, 620, 320, 52);
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        home: Scaffold(
          body: TextButton(
            onPressed: () {
              navigatorKey.currentState!.push<void>(
                AppPageRoute<void>(
                  customTransitionDuration: MiuixMotion.readerOpen,
                  customReverseTransitionDuration: MiuixMotion.readerClose,
                  pageTransitionsBuilder:
                      MiuixReaderCoverPageTransitionsBuilder(
                        sourceRect: buttonRect,
                        sourceRadius: 12,
                        sourceColor: Colors.blue,
                      ),
                  builder: (_) => const Scaffold(
                    body: Center(child: Text('TEXT-ONLY READER')),
                  ),
                ),
              );
            },
            child: const Text('START ON BUTTON'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('START ON BUTTON'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(
      find.byKey(const ValueKey('miuix-reader-cover-flight')),
      findsNothing,
    );
    final expandBounds = tester.getRect(
      find.byKey(const ValueKey('miuix-reader-expand-bounds')),
    );
    // The button itself is 320x52; at this frame the surface has expanded
    // beyond it but has not yet reached the full 400x800 screen.
    expect(expandBounds.width, greaterThan(buttonRect.width));
    expect(expandBounds.width, lessThan(400));
    expect(expandBounds.height, greaterThan(buttonRect.height));
    expect(expandBounds.height, lessThan(800));
    expect(
      find.byKey(const ValueKey('miuix-reader-launch-scrim')),
      findsOneWidget,
    );
    expect(tester.getCenter(find.text('TEXT-ONLY READER')).dx, 200);
    await tester.pumpAndSettle();
    expect(find.text('TEXT-ONLY READER'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'reader expansion has a press-in dip followed by an elastic overshoot',
    (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final navigatorKey = GlobalKey<NavigatorState>();
      const sourceRect = Rect.fromLTWH(24, 90, 80, 120);
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          home: Scaffold(
            body: TextButton(
              onPressed: () {
                navigatorKey.currentState!.push<void>(
                  AppPageRoute<void>(
                    customTransitionDuration: MiuixMotion.readerOpen,
                    customReverseTransitionDuration: MiuixMotion.readerClose,
                    pageTransitionsBuilder:
                        MiuixReaderCoverPageTransitionsBuilder(
                          sourceRect: sourceRect,
                        ),
                    builder: (_) => const Scaffold(
                      body: Center(child: Text('SPRING READER')),
                    ),
                  ),
                );
              },
              child: const Text('OPEN SPRING READER'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('OPEN SPRING READER'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 25));

      final boundsFinder = find.byKey(
        const ValueKey('miuix-reader-expand-bounds'),
      );
      final pressRect = tester.getRect(boundsFinder);
      expect(
        pressRect.width,
        lessThan(sourceRect.width),
        reason: 'the source surface should dip while pressed',
      );
      final scaleFinder = find.byKey(
        const ValueKey('miuix-reader-content-scale'),
      );
      expect(
        tester.widget<Transform>(scaleFinder).transform.storage[0],
        lessThan(1.0),
      );

      // ~245 ms into the 400 ms transition: release is at the 58% bounce
      // peak, so the non-linear elastic curve overshoots the content preview
      // before settling without a spring tail.
      await tester.pump(const Duration(milliseconds: 220));
      expect(tester.getRect(boundsFinder).width, greaterThan(sourceRect.width));
      expect(
        tester.widget<Transform>(scaleFinder).transform.storage[0],
        greaterThan(1.03),
        reason: 'the release should visibly overshoot for the Q弹 pop',
      );

      await tester.pumpAndSettle();
      expect(
        tester.widget<Transform>(scaleFinder).transform.storage[0],
        closeTo(1.0, 0.001),
      );
      expect(tester.getRect(boundsFinder), const Rect.fromLTWH(0, 0, 400, 800));
      expect(find.text('SPRING READER'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('app launch press wrapper dips and rebounds the tapped tile', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: MiuixAppLaunchPress(
              child: FilledButton(
                onPressed: () {},
                child: const Text('LAUNCH'),
              ),
            ),
          ),
        ),
      ),
    );

    final scaleFinder = find.byKey(const ValueKey('miuix-app-launch-press'));
    expect(tester.widget<AnimatedScale>(scaleFinder).scale, 1.0);

    final gesture = await tester.startGesture(
      tester.getCenter(find.text('LAUNCH')),
    );
    await tester.pump(const Duration(milliseconds: 80));
    expect(tester.widget<AnimatedScale>(scaleFinder).scale, lessThan(1.0));

    await gesture.up();
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.widget<AnimatedScale>(scaleFinder).scale, 1.0);
    expect(tester.takeException(), isNull);
  });
}
