import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/components.dart';
import 'package:venera/foundation/app_page_route.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/theme/miuix/miuix_page_transitions.dart';

ThemeData _miuixTransitionTheme() => ThemeData(
  pageTransitionsTheme: PageTransitionsTheme(
    builders: {
      for (final platform in TargetPlatform.values)
        platform: const MiuixPageTransitionsBuilder(),
    },
  ),
);

Future<GlobalKey<NavigatorState>> _pumpHome(WidgetTester tester) async {
  final navigatorKey = GlobalKey<NavigatorState>();
  await tester.pumpWidget(
    MaterialApp(
      navigatorKey: navigatorKey,
      theme: _miuixTransitionTheme(),
      // An AppPageRoute home participates in the covered-page secondary
      // transition; MaterialPageRoute suppresses it for non-material routes.
      onGenerateRoute: (settings) => AppPageRoute<void>(
        settings: settings,
        pageTransitionsBuilder: const MiuixPageTransitionsBuilder(),
        builder: (_) => const Scaffold(body: Text('home')),
      ),
    ),
  );
  await tester.pump();
  return navigatorKey;
}

double _dxOf(WidgetTester tester, String text) {
  final finder = find.ancestor(
    of: find.text(text, skipOffstage: false),
    matching: find.byType(FractionalTranslation, skipOffstage: false),
  );
  return tester.widgetList<FractionalTranslation>(finder).first.translation.dx;
}

/// Progress of the entering page: 0 is off-screen, 1 is settled on-screen.
double _pageProgress(WidgetTester tester, String text) =>
    1.0 - _dxOf(tester, text);

const double _coveredShift = 0.06;

/// The covered page shifts by at most 6% of the screen width, so its
/// translation divided by that constant recovers its secondary progress.
double _coveredProgress(WidgetTester tester) =>
    -_dxOf(tester, 'home') / _coveredShift;

double _sideSheetPanelProgress(WidgetTester tester) {
  final panel = find.byKey(const ValueKey('miuix-side-sheet-panel'));
  final left = tester.getTopLeft(panel).dx;
  // 400px wide viewport, 300px wide panel flush at left = 100 when fully open.
  return (400.0 - left) / 300.0;
}

double _sideSheetBarrierProgress(WidgetTester tester) {
  final barrier = tester
      .widgetList<ModalBarrier>(find.byType(ModalBarrier))
      .last;
  final color = barrier.color;
  expect(color, isNotNull);
  return color!.a / Colors.black54.a;
}

PredictiveBackEvent _backEvent(double progress) =>
    PredictiveBackEvent.fromMap(<String, dynamic>{
      'touchOffset': <double>[5.0, 300.0],
      'progress': progress,
      'swipeEdge': 0,
    });

void main() {
  tearDown(() {
    appdata.settings['enablePredictiveBack'] = true;
  });

  testWidgets(
    'an interrupted push keeps both the page and covered page continuous',
    (tester) async {
      final navigatorKey = await _pumpHome(tester);
      final route = AppPageRoute<void>(
        pageTransitionsBuilder: const MiuixPageTransitionsBuilder(),
        customTransitionDuration: const Duration(milliseconds: 1000),
        customReverseTransitionDuration: const Duration(milliseconds: 1000),
        builder: (_) => const Scaffold(body: Text('pushed')),
      );
      navigatorKey.currentState!.push(route);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(route.animation!.value, closeTo(0.4, 0.03));

      final pageBefore = _pageProgress(tester, 'pushed');
      final coveredBefore = _coveredProgress(tester);
      expect(pageBefore, greaterThan(0.5));
      expect(coveredBefore, greaterThan(0.5));

      navigatorKey.currentState!.pop();
      await tester.pump();
      expect(route.animation!.status, AnimationStatus.reverse);

      final pageAfter = _pageProgress(tester, 'pushed');
      final coveredAfter = _coveredProgress(tester);
      expect((pageAfter - pageBefore).abs(), lessThanOrEqualTo(0.03));
      expect((coveredAfter - coveredBefore).abs(), lessThanOrEqualTo(0.03));

      await tester.pumpAndSettle();
      expect(find.text('pushed'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a normal push and pop completes to both endpoints', (
    tester,
  ) async {
    final navigatorKey = await _pumpHome(tester);
    final route = AppPageRoute<void>(
      pageTransitionsBuilder: const MiuixPageTransitionsBuilder(),
      builder: (_) => const Scaffold(body: Text('pushed')),
    );
    navigatorKey.currentState!.push(route);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(_pageProgress(tester, 'pushed'), greaterThan(0.0));
    expect(_pageProgress(tester, 'pushed'), lessThan(1.0));
    expect(_coveredProgress(tester), greaterThan(0.0));

    await tester.pumpAndSettle();
    expect(find.text('pushed'), findsOneWidget);
    expect(route.animation!.status, AnimationStatus.completed);
    expect(_pageProgress(tester, 'pushed'), closeTo(1.0, 0.001));
    expect(_coveredProgress(tester), closeTo(1.0, 0.001));

    navigatorKey.currentState!.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(_pageProgress(tester, 'pushed'), lessThan(1.0));
    await tester.pumpAndSettle();
    expect(find.text('pushed'), findsNothing);
    expect(_pageProgress(tester, 'home'), closeTo(1.0, 0.001));
    expect(_coveredProgress(tester), closeTo(0.0, 0.001));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'predictive cancel and commit continue from the dragged progress',
    (tester) async {
      appdata.settings['enablePredictiveBack'] = true;
      final navigatorKey = await _pumpHome(tester);
      final route = AppPageRoute<void>(
        pageTransitionsBuilder: const MiuixPageTransitionsBuilder(),
        builder: (_) => const Scaffold(body: Text('pushed')),
      );
      navigatorKey.currentState!.push(route);
      await tester.pumpAndSettle();

      final controller = route.miuixBackController;
      expect(controller.handleStartBackGesture(_backEvent(0.0)), isTrue);
      controller.handleUpdateBackGestureProgress(_backEvent(0.5));
      await tester.pump();
      final dragged = _pageProgress(tester, 'pushed');
      expect(dragged, closeTo(0.5, 0.02));

      // Cancel springs back to the presented page from the dragged offset.
      controller.handleCancelBackGesture();
      await tester.pump();
      expect(_pageProgress(tester, 'pushed'), closeTo(dragged, 0.02));
      await tester.pump(const Duration(milliseconds: 16));
      final settlingBack = _pageProgress(tester, 'pushed');
      expect(settlingBack, greaterThan(dragged));
      expect(settlingBack, lessThan(1.0));
      await tester.pumpAndSettle();
      expect(find.text('pushed'), findsOneWidget);
      expect(_pageProgress(tester, 'pushed'), closeTo(1.0, 0.001));

      // Commit springs off-screen from the dragged offset without snapping.
      expect(controller.handleStartBackGesture(_backEvent(0.0)), isTrue);
      controller.handleUpdateBackGestureProgress(_backEvent(0.6));
      await tester.pump();
      final commitDrag = _dxOf(tester, 'pushed');
      expect(commitDrag, closeTo(0.6, 0.02));
      controller.handleCommitBackGesture();
      await tester.pump();
      expect(_dxOf(tester, 'pushed'), closeTo(commitDrag, 0.02));
      await tester.pump(const Duration(milliseconds: 16));
      expect(_dxOf(tester, 'pushed'), greaterThan(commitDrag));
      await tester.pumpAndSettle();
      expect(find.text('pushed'), findsNothing);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'side sheet barrier and panel share one visual progress',
    (tester) async {
      appdata.settings['enablePredictiveBack'] = true;
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final navigatorKey = await _pumpHome(tester);
      final route = MiuixSideSheetRoute<void>(
        const SizedBox(key: ValueKey('sheet-body')),
        width: 300,
      );
      navigatorKey.currentState!.push(route);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));

      var panel = _sideSheetPanelProgress(tester);
      expect(panel, greaterThan(0.05));
      expect(panel, lessThan(0.99));
      expect(_sideSheetBarrierProgress(tester), closeTo(panel, 0.02));

      await tester.pump(const Duration(milliseconds: 80));
      panel = _sideSheetPanelProgress(tester);
      expect(_sideSheetBarrierProgress(tester), closeTo(panel, 0.02));

      await tester.pumpAndSettle();
      expect(_sideSheetPanelProgress(tester), closeTo(1.0, 0.01));
      expect(_sideSheetBarrierProgress(tester), closeTo(1.0, 0.01));

      // During a predictive gesture both the barrier and panel follow the
      // exact same raw route progress.
      final controller = route.miuixBackController;
      expect(controller.handleStartBackGesture(_backEvent(0.0)), isTrue);
      controller.handleUpdateBackGestureProgress(_backEvent(0.5));
      await tester.pump();
      panel = _sideSheetPanelProgress(tester);
      expect(panel, closeTo(0.5, 0.02));
      expect(_sideSheetBarrierProgress(tester), closeTo(panel, 0.02));
      controller.handleCancelBackGesture();
      await tester.pumpAndSettle();
      expect(_sideSheetPanelProgress(tester), closeTo(1.0, 0.01));
      expect(_sideSheetBarrierProgress(tester), closeTo(1.0, 0.01));

      navigatorKey.currentState!.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      panel = _sideSheetPanelProgress(tester);
      expect(panel, lessThan(0.99));
      expect(_sideSheetBarrierProgress(tester), closeTo(panel, 0.02));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('sheet-body')), findsNothing);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets('reduced motion snaps route progress to endpoints', (
    tester,
  ) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        theme: _miuixTransitionTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: const Scaffold(body: Text('home')),
      ),
    );
    await tester.pump();

    final route = AppPageRoute<void>(
      pageTransitionsBuilder: const MiuixPageTransitionsBuilder(),
      customTransitionDuration: const Duration(milliseconds: 1000),
      customReverseTransitionDuration: const Duration(milliseconds: 1000),
      builder: (_) => const Scaffold(body: Text('pushed')),
    );
    navigatorKey.currentState!.push(route);
    await tester.pump();
    await tester.pump();
    expect(_pageProgress(tester, 'pushed'), closeTo(1.0, 0.001));

    await tester.pumpAndSettle();
    navigatorKey.currentState!.pop();
    await tester.pump();
    expect(_pageProgress(tester, 'pushed'), closeTo(0.0, 0.001));

    await tester.pumpAndSettle();
    expect(find.text('pushed'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
