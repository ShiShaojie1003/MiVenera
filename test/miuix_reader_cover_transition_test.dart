import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/foundation/app_page_route.dart';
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
      await tester.pump(const Duration(milliseconds: 90));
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
      await tester.pump(const Duration(milliseconds: 60));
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
                  pageTransitionsBuilder:
                      MiuixReaderCoverPageTransitionsBuilder(
                        sourceRect: buttonRect,
                        sourceRadius: 12,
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
    await tester.pump(const Duration(milliseconds: 90));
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
    expect(tester.getCenter(find.text('TEXT-ONLY READER')).dx, 200);
    await tester.pumpAndSettle();
    expect(find.text('TEXT-ONLY READER'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
