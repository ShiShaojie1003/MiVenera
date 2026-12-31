import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/theme/miuix/miuix_motion_coordinator.dart';

void main() {
  testWidgets('a gesture lease inherits the painted progress', (tester) async {
    final coordinator = MiuixMotionCoordinator(vsync: const TestVSync());
    addTearDown(coordinator.dispose);

    final first = coordinator.begin(
      channel: MiuixMotionChannel.sideSheet,
      owner: 'sheet-1',
      initialProgress: 0.0,
      targetProgress: 1.0,
      source: MiuixMotionSource.programmatic,
    );
    coordinator.updateDirect(first, 0.55);
    expect(coordinator.stateOf(MiuixMotionChannel.sideSheet).visualProgress, 0.55);
    expect(
      coordinator.stateOf(MiuixMotionChannel.sideSheet).phase,
      MiuixMotionLeasePhase.dragging,
    );

    final second = coordinator.begin(
      channel: MiuixMotionChannel.sideSheet,
      owner: 'sheet-2',
      initialProgress: 0.0,
      targetProgress: 1.0,
      source: MiuixMotionSource.gesture,
    );
    expect(
      coordinator.stateOf(MiuixMotionChannel.sideSheet).visualProgress,
      closeTo(0.55, 0.0001),
      reason: 'a new gesture continues from the frame painted on screen',
    );
    expect(second.isActive, isTrue);
    expect(first.isActive, isFalse);
  });

  testWidgets('an old lease cannot write into a newer transaction', (tester) async {
    final coordinator = MiuixMotionCoordinator(vsync: const TestVSync());
    addTearDown(coordinator.dispose);

    final first = coordinator.begin(
      channel: MiuixMotionChannel.popup,
      owner: 'popup-1',
      initialProgress: 0.0,
      targetProgress: 1.0,
      source: MiuixMotionSource.programmatic,
    );
    coordinator.updateDirect(first, 0.3);
    final second = coordinator.begin(
      channel: MiuixMotionChannel.popup,
      owner: 'popup-2',
      initialProgress: 0.0,
      targetProgress: 1.0,
      source: MiuixMotionSource.tap,
    );
    expect(coordinator.stateOf(MiuixMotionChannel.popup).visualProgress, 0.0);
    coordinator.updateDirect(first, 0.9);
    expect(
      coordinator.stateOf(MiuixMotionChannel.popup).visualProgress,
      0.0,
      reason: 'a superseded lease is inert',
    );
    expect(second.isActive, isTrue);
  });

  testWidgets('direct updates stay linear (no curve applied)', (tester) async {
    final coordinator = MiuixMotionCoordinator(vsync: const TestVSync());
    addTearDown(coordinator.dispose);

    final lease = coordinator.begin(
      channel: MiuixMotionChannel.globalSearch,
      owner: 'preview',
      initialProgress: 0.0,
      targetProgress: 1.0,
      source: MiuixMotionSource.gesture,
    );
    for (final value in [0.1, 0.37, 0.62, 0.95]) {
      coordinator.updateDirect(lease, value, velocityPxPerSecond: 400.0);
      final state = coordinator.stateOf(MiuixMotionChannel.globalSearch);
      expect(state.visualProgress, closeTo(value, 0.0001));
      expect(state.rawProgress, closeTo(value, 0.0001));
      expect(state.directGesture, isTrue);
      expect(state.velocityPxPerSecond, 400.0);
    }
  });

  testWidgets('animateTo continues from the current visual value', (tester) async {
    final coordinator = MiuixMotionCoordinator(vsync: const TestVSync());
    addTearDown(coordinator.dispose);

    final lease = coordinator.begin(
      channel: MiuixMotionChannel.sideSheet,
      owner: 'sheet',
      initialProgress: 0.4,
      targetProgress: 0.0,
      source: MiuixMotionSource.programmatic,
    );
    expect(coordinator.stateOf(MiuixMotionChannel.sideSheet).visualProgress, 0.4);

    final future = coordinator.animateTo(
      lease,
      1.0,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOutCubic,
    );
    expect(future, isNotNull);
    expect(
      coordinator.stateOf(MiuixMotionChannel.sideSheet).visualProgress,
      closeTo(0.4, 0.0001),
    );
    expect(
      coordinator.stateOf(MiuixMotionChannel.sideSheet).phase,
      MiuixMotionLeasePhase.settling,
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    final mid = coordinator.stateOf(MiuixMotionChannel.sideSheet).visualProgress;
    expect(mid, greaterThan(0.4));
    expect(mid, lessThan(1.0));

    await tester.pump(const Duration(milliseconds: 200));
    expect(
      coordinator.stateOf(MiuixMotionChannel.sideSheet).visualProgress,
      closeTo(1.0, 0.001),
    );
    expect(
      coordinator.stateOf(MiuixMotionChannel.sideSheet).phase,
      MiuixMotionLeasePhase.idle,
    );
  });

  testWidgets('springTo forwards the release velocity', (tester) async {
    final coordinator = MiuixMotionCoordinator(vsync: const TestVSync());
    addTearDown(coordinator.dispose);

    final withVelocity = coordinator.begin(
      channel: MiuixMotionChannel.bottomBar,
      owner: 'bar-a',
      initialProgress: 0.0,
      targetProgress: 1.0,
      source: MiuixMotionSource.gesture,
    );
    final withoutVelocity = coordinator.begin(
      channel: MiuixMotionChannel.readerToolbar,
      owner: 'bar-b',
      initialProgress: 0.0,
      targetProgress: 1.0,
      source: MiuixMotionSource.gesture,
    );
    final a = coordinator.springTo(
      withVelocity,
      1.0,
      velocityProgressPerSecond: 1.5,
    );
    final b = coordinator.springTo(
      withoutVelocity,
      1.0,
      velocityProgressPerSecond: 0.0,
    );
    expect(a, isNotNull);
    expect(b, isNotNull);
    expect(
      coordinator
          .stateOf(MiuixMotionChannel.bottomBar)
          .velocityProgressPerSecond,
      1.5,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    final fast = coordinator.stateOf(MiuixMotionChannel.bottomBar).visualProgress;
    final slow = coordinator
        .stateOf(MiuixMotionChannel.readerToolbar)
        .visualProgress;
    expect(fast, greaterThan(slow));
    await tester.pumpAndSettle();
    expect(
      coordinator.stateOf(MiuixMotionChannel.bottomBar).visualProgress,
      closeTo(1.0, 0.002),
    );
  });

  testWidgets('handoff keeps the transaction and freezes the painted value', (
    tester,
  ) async {
    final coordinator = MiuixMotionCoordinator(vsync: const TestVSync());
    addTearDown(coordinator.dispose);

    final lease = coordinator.begin(
      channel: MiuixMotionChannel.globalSearch,
      owner: 'preview',
      initialProgress: 0.0,
      targetProgress: 1.0,
      source: MiuixMotionSource.gesture,
    );
    coordinator.updateDirect(lease, 0.7, velocityPxPerSecond: 900.0);

    final token = coordinator.handoff(
      lease,
      nextOwner: 'destination',
      sourceRect: const Rect.fromLTWH(0, 0, 42, 42),
      destinationRect: const Rect.fromLTWH(8, 40, 374, 42),
      surface: const SizedBox.shrink(),
    );
    expect(token.progress, closeTo(0.7, 0.0001));
    expect(token.transactionId, lease.transactionId);
    expect(coordinator.pendingHandoff(MiuixMotionChannel.globalSearch), token);
    expect(
      coordinator.stateOf(MiuixMotionChannel.globalSearch).phase,
      MiuixMotionLeasePhase.handingOff,
    );
    expect(lease.isActive, isFalse, reason: 'the outgoing lease is inert');

    // Stale writes after handoff are ignored.
    coordinator.updateDirect(lease, 0.1);
    expect(
      coordinator.stateOf(MiuixMotionChannel.globalSearch).visualProgress,
      closeTo(0.7, 0.0001),
    );

    final incoming = coordinator.begin(
      channel: MiuixMotionChannel.globalSearch,
      owner: 'destination',
      initialProgress: 0.0,
      targetProgress: 1.0,
      source: MiuixMotionSource.hero,
      transactionId: token.transactionId,
    );
    expect(incoming.transactionId, lease.transactionId);
    expect(
      coordinator.stateOf(MiuixMotionChannel.globalSearch).visualProgress,
      closeTo(0.7, 0.0001),
      reason: 'the incoming owner continues the same continuous progress',
    );
    expect(coordinator.pendingHandoff(MiuixMotionChannel.globalSearch), isNull);

    incoming.commit();
    expect(
      coordinator.stateOf(MiuixMotionChannel.globalSearch).phase,
      MiuixMotionLeasePhase.committed,
    );
    incoming.release();
    final released = coordinator.stateOf(MiuixMotionChannel.globalSearch);
    expect(released.phase, MiuixMotionLeasePhase.idle);
    expect(released.owner, isNull);
    expect(released.visualProgress, closeTo(0.7, 0.0001));
    expect(coordinator.activeLeaseOf(MiuixMotionChannel.globalSearch), isNull);
  });

  testWidgets('abortHandoff springs back to closed', (tester) async {
    final coordinator = MiuixMotionCoordinator(vsync: const TestVSync());
    addTearDown(coordinator.dispose);

    final lease = coordinator.begin(
      channel: MiuixMotionChannel.globalSearch,
      owner: 'preview',
      initialProgress: 0.0,
      targetProgress: 1.0,
      source: MiuixMotionSource.gesture,
    );
    coordinator.updateDirect(lease, 0.8);
    coordinator.handoff(
      lease,
      nextOwner: 'destination',
      sourceRect: const Rect.fromLTWH(0, 0, 42, 42),
      destinationRect: const Rect.fromLTWH(8, 40, 374, 42),
      surface: const SizedBox.shrink(),
    );
    coordinator.abortHandoff(MiuixMotionChannel.globalSearch);
    expect(coordinator.pendingHandoff(MiuixMotionChannel.globalSearch), isNull);
    await tester.pumpAndSettle();
    expect(
      coordinator.stateOf(MiuixMotionChannel.globalSearch).visualProgress,
      closeTo(0.0, 0.002),
    );
  });

  testWidgets('cancel and commit are recorded in order', (tester) async {
    final coordinator = MiuixMotionCoordinator(vsync: const TestVSync());
    addTearDown(coordinator.dispose);

    final phases = <MiuixMotionLeasePhase>[];
    coordinator
        .listenableOf(MiuixMotionChannel.popup)
        .addListener(() {
          phases.add(coordinator.stateOf(MiuixMotionChannel.popup).phase);
        });

    final lease = coordinator.begin(
      channel: MiuixMotionChannel.popup,
      owner: 'popup',
      initialProgress: 0.0,
      targetProgress: 1.0,
      source: MiuixMotionSource.programmatic,
    );
    coordinator.updateDirect(lease, 0.5);
    lease.cancel();
    lease.release();
    expect(phases, contains(MiuixMotionLeasePhase.cancelled));
    expect(phases.last, MiuixMotionLeasePhase.idle);

    final second = coordinator.begin(
      channel: MiuixMotionChannel.popup,
      owner: 'popup',
      initialProgress: 0.0,
      targetProgress: 1.0,
      source: MiuixMotionSource.programmatic,
    );
    second.commit();
    expect(
      coordinator.stateOf(MiuixMotionChannel.popup).phase,
      MiuixMotionLeasePhase.committed,
    );
    second.release();
  });

  testWidgets('reduce motion completes immediately and keeps lifecycle', (
    tester,
  ) async {
    final coordinator = MiuixMotionCoordinator(
      vsync: const TestVSync(),
      reduceMotion: true,
    );
    addTearDown(coordinator.dispose);

    final lease = coordinator.begin(
      channel: MiuixMotionChannel.routeTransition,
      owner: 'route',
      initialProgress: 0.0,
      targetProgress: 1.0,
      source: MiuixMotionSource.programmatic,
    );
    final animated = coordinator.animateTo(
      lease,
      1.0,
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOut,
    );
    expect(animated, isNull);
    expect(
      coordinator.stateOf(MiuixMotionChannel.routeTransition).visualProgress,
      1.0,
    );

    final sprang = coordinator.springTo(
      lease,
      0.0,
      velocityProgressPerSecond: 2.0,
    );
    expect(sprang, isNull);
    expect(
      coordinator.stateOf(MiuixMotionChannel.routeTransition).visualProgress,
      0.0,
    );

    final token = coordinator.handoff(
      lease,
      nextOwner: 'next',
      sourceRect: Rect.zero,
      destinationRect: Rect.zero,
      surface: const SizedBox.shrink(),
    );
    expect(token.progress, 0.0);
    expect(
      coordinator.stateOf(MiuixMotionChannel.routeTransition).phase,
      MiuixMotionLeasePhase.handingOff,
    );
    final incoming = coordinator.begin(
      channel: MiuixMotionChannel.routeTransition,
      owner: 'next',
      initialProgress: 0.0,
      targetProgress: 1.0,
      source: MiuixMotionSource.hero,
      transactionId: token.transactionId,
    );
    incoming.commit();
    incoming.release();
    expect(coordinator.activeLeaseOf(MiuixMotionChannel.routeTransition), isNull);
  });

  testWidgets('dispose stops tickers and ignores late callbacks', (
    tester,
  ) async {
    final coordinator = MiuixMotionCoordinator(vsync: const TestVSync());
    final lease = coordinator.begin(
      channel: MiuixMotionChannel.readerToolbar,
      owner: 'reader',
      initialProgress: 0.0,
      targetProgress: 1.0,
      source: MiuixMotionSource.gesture,
    );
    coordinator.springTo(lease, 1.0, velocityProgressPerSecond: 1.0);
    coordinator.dispose();
    expect(coordinator.isDisposed, isTrue);
    coordinator.updateDirect(lease, 0.9);
    expect(coordinator.isDisposed, isTrue);
    lease.release();
    await tester.pump();
  });

  testWidgets('scope provides and disposes its coordinator', (tester) async {
    MiuixMotionCoordinator? seen;
    await tester.pumpWidget(
      MaterialApp(
        home: MiuixMotionScope(
          child: Builder(
            builder: (context) {
              seen = MiuixMotionScope.maybeOf(context);
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    expect(seen, isNotNull);
    await tester.pumpWidget(const SizedBox());
    expect(seen!.isDisposed, isTrue);
  });
}
