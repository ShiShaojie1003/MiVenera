import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/liquid_glass/liquid_glass_motion_adapter.dart';
import 'package:venera/theme/miuix/miuix_motion_coordinator.dart';

void main() {
  group('MiuixLiquidGlassMotionAdapter', () {
    testWidgets('streams interactive values, clamps them and reports dragging', (
      tester,
    ) async {
      final coordinator = MiuixMotionCoordinator(vsync: const TestVSync());
      final adapter = MiuixLiquidGlassMotionAdapter(
        coordinator: coordinator,
        channel: MiuixMotionChannel.sideRail,
        owner: 'adapter-test',
      );
      addTearDown(() {
        adapter.dispose();
        coordinator.dispose();
      });

      expect(adapter.value, 0.0);
      expect(adapter.isInteractive, isFalse);

      adapter.setInteractiveValue(0.4);
      expect(adapter.value, closeTo(0.4, 1e-9));
      expect(adapter.isInteractive, isTrue);

      adapter.setInteractiveValue(1.7);
      expect(adapter.value, 1.0);

      adapter.setInteractiveValue(-0.5);
      expect(adapter.value, 0.0);

      await tester.pump();
    });

    testWidgets('retargeting continues from the painted value instead of resetting', (
      tester,
    ) async {
      final coordinator = MiuixMotionCoordinator(vsync: const TestVSync());
      final adapter = MiuixLiquidGlassMotionAdapter(
        coordinator: coordinator,
        channel: MiuixMotionChannel.sideRail,
        owner: 'adapter-test',
      );
      addTearDown(() {
        adapter.dispose();
        coordinator.dispose();
      });

      adapter.setInteractiveValue(0.4);
      adapter.settleTo(1.0, velocity: 1.0);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      final mid = adapter.value;
      expect(mid, greaterThan(0.4));
      expect(mid, lessThan(1.0));

      // Reverse while still settling: the painted value must continue, never
      // restart from 1.0 or 0.0.
      adapter.settleTo(0.0, velocity: -1.0);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      final afterReverse = adapter.value;
      expect(afterReverse, lessThanOrEqualTo(mid));
      expect(afterReverse, greaterThanOrEqualTo(0.0));

      await tester.pump(const Duration(seconds: 2));
      expect(adapter.value, closeTo(0.0, 0.01));
    });

    testWidgets('settle keeps release velocity on the coordinator spring', (
      tester,
    ) async {
      final coordinator = MiuixMotionCoordinator(vsync: const TestVSync());
      final adapter = MiuixLiquidGlassMotionAdapter(
        coordinator: coordinator,
        channel: MiuixMotionChannel.sideRail,
        owner: 'adapter-test',
      );
      addTearDown(() {
        adapter.dispose();
        coordinator.dispose();
      });

      adapter.setInteractiveValue(0.3);
      adapter.settleTo(1.0, velocity: 2.5);
      expect(
        coordinator.stateOf(MiuixMotionChannel.sideRail).velocityProgressPerSecond,
        closeTo(2.5, 1e-6),
      );
      expect(adapter.velocity, closeTo(2.5, 1e-6));

      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(adapter.value, closeTo(1.0, 0.01));
    });

    testWidgets('cancelAndHold keeps the painted value and stops the ticker', (
      tester,
    ) async {
      final coordinator = MiuixMotionCoordinator(vsync: const TestVSync());
      final adapter = MiuixLiquidGlassMotionAdapter(
        coordinator: coordinator,
        channel: MiuixMotionChannel.sideRail,
        owner: 'adapter-test',
      );
      addTearDown(() {
        adapter.dispose();
        coordinator.dispose();
      });

      adapter.setInteractiveValue(0.6);
      adapter.settleTo(1.0, velocity: 2.0);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 30));
      final painted = adapter.value;

      adapter.cancelAndHold();
      expect(
        coordinator.stateOf(MiuixMotionChannel.sideRail).phase,
        MiuixMotionLeasePhase.cancelled,
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(adapter.value, closeTo(painted, 1e-6));
    });

    testWidgets('snapTo places the value immediately', (tester) async {
      final coordinator = MiuixMotionCoordinator(vsync: const TestVSync());
      final adapter = MiuixLiquidGlassMotionAdapter(
        coordinator: coordinator,
        channel: MiuixMotionChannel.sideRail,
        owner: 'adapter-test',
      );
      addTearDown(() {
        adapter.dispose();
        coordinator.dispose();
      });

      adapter.snapTo(0.75);
      expect(adapter.value, closeTo(0.75, 1e-6));
      adapter.snapTo(2.0);
      expect(adapter.value, 1.0);
    });

    testWidgets('reduce motion jumps to the target while running the lease', (
      tester,
    ) async {
      final coordinator = MiuixMotionCoordinator(
        vsync: const TestVSync(),
        reduceMotion: true,
      );
      final adapter = MiuixLiquidGlassMotionAdapter(
        coordinator: coordinator,
        channel: MiuixMotionChannel.sideRail,
        owner: 'adapter-test',
      );
      addTearDown(() {
        adapter.dispose();
        coordinator.dispose();
      });

      adapter.setInteractiveValue(0.2);
      adapter.settleTo(1.0, velocity: 3.0);
      expect(adapter.value, 1.0);
      expect(adapter.value, inInclusiveRange(0.0, 1.0));
    });

    testWidgets('mirrors the painted value into the passive morph controller', (
      tester,
    ) async {
      final coordinator = MiuixMotionCoordinator(vsync: const TestVSync());
      final adapter = MiuixLiquidGlassMotionAdapter(
        coordinator: coordinator,
        channel: MiuixMotionChannel.sideRail,
        owner: 'adapter-test',
        vsync: const TestVSync(),
      );
      addTearDown(() {
        adapter.dispose();
        coordinator.dispose();
      });

      final morph = adapter.morphController;
      expect(morph, isNotNull);
      adapter.setInteractiveValue(0.35);
      expect(morph!.value, closeTo(0.35, 1e-6));

      // The mirror can still compute morph geometry from the same frame.
      final state = morph.computeState(finalDx: 12, finalDy: 8);
      expect(state, isNotNull);
    });

    testWidgets('predictive back begin streams and holds continuously', (
      tester,
    ) async {
      final coordinator = MiuixMotionCoordinator(vsync: const TestVSync());
      final adapter = MiuixLiquidGlassMotionAdapter(
        coordinator: coordinator,
        channel: MiuixMotionChannel.sideRail,
        owner: 'adapter-test',
      );
      addTearDown(() {
        adapter.dispose();
        coordinator.dispose();
      });

      adapter.beginPredictiveBack(initialValue: 0.25);
      expect(adapter.value, closeTo(0.25, 1e-6));
      adapter.setInteractiveValue(0.6);
      expect(adapter.value, closeTo(0.6, 1e-6));
      adapter.cancelAndHold();
      expect(adapter.value, closeTo(0.6, 1e-6));
      expect(adapter.isInteractive, isFalse);
    });
  });
}
