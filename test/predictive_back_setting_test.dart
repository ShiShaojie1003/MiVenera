import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/components.dart';
import 'package:venera/foundation/app_page_route.dart';
import 'package:venera/foundation/appdata.dart';

/// Regression test for #194.
///
/// Android pages normally animate along with the system back gesture. Some
/// systems force that gesture on while shipping no animation of their own, so
/// the setting turns the effect off. With it off no route may claim the
/// gesture — that is what makes the framework fall back to a plain pop on
/// release instead of leaving the page frozen mid-drag.
void main() {
  tearDown(() {
    appdata.settings['enablePredictiveBack'] = true;
  });

  Future<bool> startBackGesture(WidgetTester tester) async {
    ByteData? reply;
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'flutter/backgesture',
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('startBackGesture', <String, dynamic>{
          'touchOffset': <double>[5.0, 300.0],
          'progress': 0.0,
          'swipeEdge': 0, // left
        }),
      ),
      (ByteData? data) => reply = data,
    );
    return const StandardMethodCodec().decodeEnvelope(reply!) as bool;
  }

  Future<void> sendBackGesture(
    WidgetTester tester,
    String method, {
    double progress = 0.0,
  }) async {
    final args = method == 'commitBackGesture' || method == 'cancelBackGesture'
        ? null
        : <String, dynamic>{
            'touchOffset': <double>[5.0, 300.0],
            'progress': progress,
            'swipeEdge': 0,
          };
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'flutter/backgesture',
      const StandardMethodCodec().encodeMethodCall(
        MethodCall(method, args),
      ),
      (_) {},
    );
  }

  Future<void> pumpPushedRoute(WidgetTester tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        home: const Scaffold(body: Text('home')),
      ),
    );
    navigatorKey.currentState!.push(
      AppPageRoute<void>(builder: (_) => const Scaffold(body: Text('pushed'))),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'the pushed page takes over the back gesture by default',
    (tester) async {
      appdata.settings['enablePredictiveBack'] = true;
      await pumpPushedRoute(tester);

      expect(await startBackGesture(tester), isTrue);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'Miuix route follows predictive back progress and settles continuously on cancel',
    (tester) async {
      appdata.settings['enablePredictiveBack'] = true;
      await pumpPushedRoute(tester);
      expect(await startBackGesture(tester), isTrue);
      await sendBackGesture(
        tester,
        'updateBackGestureProgress',
        progress: 0.5,
      );
      await tester.pump();
      double pushedDx() => tester
          .widgetList<FractionalTranslation>(find.byType(FractionalTranslation))
          .map((widget) => widget.translation.dx)
          .firstWhere((dx) => dx > 0.01, orElse: () => 0);
      final dragged = pushedDx();
      expect(dragged, greaterThan(0.02));

      await sendBackGesture(tester, 'cancelBackGesture');
      await tester.pump();
      // Hand-off must not jump when the finger lifts.
      expect(pushedDx(), closeTo(dragged, 0.02));
      await tester.pump(const Duration(milliseconds: 16));
      expect(pushedDx(), lessThan(dragged));
      expect(pushedDx(), greaterThan(0.0));
      await tester.pumpAndSettle();
      expect(find.text('pushed'), findsOneWidget);
      final settled = tester
          .widgetList<FractionalTranslation>(find.byType(FractionalTranslation))
          .map((widget) => widget.translation.dx);
      expect(settled.every((dx) => dx.abs() < 0.01), isTrue);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'Miuix route commits smoothly from the dragged offset instead of jumping',
    (tester) async {
      appdata.settings['enablePredictiveBack'] = true;
      await pumpPushedRoute(tester);
      expect(await startBackGesture(tester), isTrue);
      await sendBackGesture(
        tester,
        'updateBackGestureProgress',
        progress: 0.6,
      );
      await tester.pump();
      double pushedDx() => tester
          .widgetList<FractionalTranslation>(find.byType(FractionalTranslation))
          .map((widget) => widget.translation.dx)
          .firstWhere((dx) => dx > 0.01, orElse: () => 1.0);
      final dragged = pushedDx();
      expect(dragged, closeTo(0.6, 0.02));

      await sendBackGesture(tester, 'commitBackGesture');
      await tester.pump();
      // Commit starts from the exact dragged translation, never snaps back
      // to the centre before sliding off.
      expect(pushedDx(), closeTo(dragged, 0.02));
      await tester.pump(const Duration(milliseconds: 100));
      expect(pushedDx(), greaterThan(dragged));
      await tester.pumpAndSettle();
      expect(find.text('pushed'), findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'side sheet is a PageRoute that tracks predictive back and cancels continuously',
    (tester) async {
      appdata.settings['enablePredictiveBack'] = true;
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final navigatorKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          home: const Scaffold(body: Text('home')),
        ),
      );
      final route = MiuixSideSheetRoute<void>(
        const SizedBox(key: ValueKey('sheet-body')),
        width: 300,
      );
      expect(route, isA<PageRoute<void>>());
      navigatorKey.currentState!.push(route);
      await tester.pumpAndSettle();

      final panel = find.byKey(const ValueKey('miuix-side-sheet-panel'));
      expect(panel, findsOneWidget);
      expect(tester.getTopLeft(panel).dx, closeTo(100, 0.01));

      expect(await startBackGesture(tester), isTrue);
      await sendBackGesture(
        tester,
        'updateBackGestureProgress',
        progress: 0.5,
      );
      await tester.pump();
      final dragged = tester.getTopLeft(panel).dx;
      expect(dragged, closeTo(250, 0.5));

      await sendBackGesture(tester, 'cancelBackGesture');
      await tester.pump();
      expect(tester.getTopLeft(panel).dx, closeTo(dragged, 0.5));
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.getTopLeft(panel).dx, lessThan(dragged));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(panel).dx, closeTo(100, 0.01));
      expect(find.byKey(const ValueKey('sheet-body')), findsOneWidget);

      // Commit from a dragged position must not jump back first.
      expect(await startBackGesture(tester), isTrue);
      await sendBackGesture(
        tester,
        'updateBackGestureProgress',
        progress: 0.5,
      );
      await tester.pump();
      final draggedAgain = tester.getTopLeft(panel).dx;
      await sendBackGesture(tester, 'commitBackGesture');
      await tester.pump();
      expect(tester.getTopLeft(panel).dx, closeTo(draggedAgain, 0.5));
      await tester.pumpAndSettle();
      expect(panel, findsNothing);
      expect(find.byKey(const ValueKey('sheet-body')), findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'the back gesture is left to a plain pop when turned off (#194)',
    (tester) async {
      appdata.settings['enablePredictiveBack'] = false;
      await pumpPushedRoute(tester);

      expect(await startBackGesture(tester), isFalse);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
}
