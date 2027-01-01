import 'package:flutter/foundation.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:venera/theme/miuix/miuix_motion.dart';

/// Whether coordinated motion events are traced to the debug console.
///
/// Debug builds print transaction ids, handoff progress and release reasons;
/// release builds stay silent unless explicitly enabled.
bool miuixMotionDebugLog = kDebugMode;

/// Writes one structured motion trace line when [miuixMotionDebugLog] is on.
void miuixMotionLog(String event, Map<String, Object?> fields) {
  if (!miuixMotionDebugLog) return;
  final buffer = StringBuffer('[miuix-motion] $event');
  fields.forEach((key, value) {
    buffer.write(' $key=${value is double ? value.toStringAsFixed(3) : value}');
  });
  debugPrint(buffer.toString());
}

/// Logical animation channels coordinated by a [MiuixMotionCoordinator].
///
/// Channel names live here instead of being spelled out at call sites so the
/// debug state, tests and ownership rules always agree on one spelling.
enum MiuixMotionChannel {
  globalSearch,
  routeTransition,
  predictiveBack,
  sideSheet,
  sideRail,
  popup,
  bottomBar,
  readerToolbar,
  imageViewer,
  settingsSharedHero,
}

/// Endpoint a channel transaction is heading towards.
enum MiuixMotionTarget { closed, open }

/// What started a channel transaction.
enum MiuixMotionSource { tap, gesture, programmatic, predictiveBack, hero }

/// Lifecycle phase of one channel transaction.
enum MiuixMotionLeasePhase {
  idle,
  dragging,
  settling,
  handingOff,
  committed,
  cancelled,
}

/// Immutable snapshot of one coordinated channel.
@immutable
class MiuixMotionState {
  const MiuixMotionState({
    required this.channel,
    this.transactionId,
    this.phase = MiuixMotionLeasePhase.idle,
    this.visualProgress = 0.0,
    this.rawProgress = 0.0,
    this.velocityPxPerSecond = 0.0,
    this.velocityProgressPerSecond = 0.0,
    this.target = MiuixMotionTarget.closed,
    this.source = MiuixMotionSource.programmatic,
    this.directGesture = false,
    this.reduceMotion = false,
    this.owner,
  });

  final MiuixMotionChannel channel;

  /// Identity shared by every stage of one continuous transition.
  final Object? transactionId;

  final MiuixMotionLeasePhase phase;

  /// Progress that was actually painted on the previous frame.
  final double visualProgress;

  /// Raw (un-curved) progress of the current segment.
  final double rawProgress;

  final double velocityPxPerSecond;

  /// Finger / release velocity in progress units per second.
  final double velocityProgressPerSecond;

  final MiuixMotionTarget target;

  final MiuixMotionSource source;

  /// True while a pointer drives the channel directly (no curve applied).
  final bool directGesture;

  final bool reduceMotion;

  /// Identity holder of the active lease. Cleared when the lease releases so
  /// the coordinator never keeps a page state alive.
  final Object? owner;

  double get progress =>
      (target == MiuixMotionTarget.open ? visualProgress : 1.0 - visualProgress)
          .clamp(0.0, 1.0)
          .toDouble();

  bool get isHandingOff => phase == MiuixMotionLeasePhase.handingOff;

  MiuixMotionState copyWith({
    Object? transactionId,
    MiuixMotionLeasePhase? phase,
    double? visualProgress,
    double? rawProgress,
    double? velocityPxPerSecond,
    double? velocityProgressPerSecond,
    MiuixMotionTarget? target,
    MiuixMotionSource? source,
    bool? directGesture,
    bool? reduceMotion,
    Object? owner,
    bool clearOwner = false,
  }) {
    return MiuixMotionState(
      channel: channel,
      transactionId: transactionId ?? this.transactionId,
      phase: phase ?? this.phase,
      visualProgress: visualProgress ?? this.visualProgress,
      rawProgress: rawProgress ?? this.rawProgress,
      velocityPxPerSecond: velocityPxPerSecond ?? this.velocityPxPerSecond,
      velocityProgressPerSecond:
          velocityProgressPerSecond ?? this.velocityProgressPerSecond,
      target: target ?? this.target,
      source: source ?? this.source,
      directGesture: directGesture ?? this.directGesture,
      reduceMotion: reduceMotion ?? this.reduceMotion,
      owner: clearOwner ? null : owner ?? this.owner,
    );
  }
}

/// Serialisable description of a handoff between two owners of one channel.
///
/// The outgoing owner builds the token (rects, surface configuration and the
/// exact painted progress) and the incoming owner continues the same
/// transaction from that state. It is deliberately short-lived: the
/// coordinator drops it on release.
@immutable
class MotionHandoffToken {
  const MotionHandoffToken({
    required this.coordinator,
    required this.transactionId,
    required this.progress,
    required this.velocityProgressPerSecond,
    required this.sourceRect,
    required this.destinationRect,
    required this.surface,
    required this.nextOwner,
    this.configuration,
  });

  final MiuixMotionCoordinator coordinator;
  final Object transactionId;
  final double progress;
  final double velocityProgressPerSecond;
  final Rect sourceRect;
  final Rect destinationRect;

  /// Visual surface every stage of the transition should reuse.
  final Widget surface;

  /// Optional surface parameters (radius, blur, colour) shared by the stages.
  final Object? configuration;

  /// Identity the token was created for.
  final Object nextOwner;
}

/// Write handle for one channel transaction.
///
/// A lease becomes inert as soon as it is released, cancelled, handed off or
/// superseded by a newer lease: stale owners cannot overwrite a newer
/// transaction.
class MiuixMotionLease {
  MiuixMotionLease._(
    this._coordinator,
    this.channel,
    this.transactionId,
    this.owner,
    this.source,
  );

  final MiuixMotionCoordinator _coordinator;
  final MiuixMotionChannel channel;
  final Object transactionId;
  final Object owner;
  final MiuixMotionSource source;

  bool _released = false;
  bool _handedOff = false;

  bool get isHandedOff => _handedOff;

  bool get isActive =>
      !_released &&
      !_handedOff &&
      identical(_coordinator.activeLeaseOf(channel), this);

  double get progress => _coordinator.stateOf(channel).visualProgress;

  MiuixMotionState get state => _coordinator.stateOf(channel);

  void cancel() => _coordinator.cancel(this);

  void commit() => _coordinator.commit(this);

  void release() => _coordinator.release(this);
}

class _MotionChannel {
  _MotionChannel(this.channel, this._coordinator)
    : _state = MiuixMotionState(channel: channel),
      _notifier = ValueNotifier<MiuixMotionState>(
        MiuixMotionState(channel: channel),
      );

  final MiuixMotionChannel channel;
  final MiuixMotionCoordinator _coordinator;
  final ValueNotifier<MiuixMotionState> _notifier;

  MiuixMotionState _state;
  bool _notifyScheduled = false;

  AnimationController? _controller;
  MiuixMotionLease? lease;
  MotionHandoffToken? handoff;
  bool handoffConsumed = false;
  int _animationToken = 0;

  MiuixMotionState get state => _state;

  ValueListenable<MiuixMotionState> get listenable => _notifier;

  void _set(MiuixMotionState next) {
    if (_coordinator.isDisposed) return;
    _state = next;
    // A destination route may take a handed-off transaction over from its
    // didChangeDependencies, i.e. while the framework is building. Notifying
    // listeners immediately would mark an already-built sibling dirty during
    // build; deferring the paint-side notification to the end of the frame
    // keeps `stateOf` synchronous while never rebuilding mid-build.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      if (_notifyScheduled) return;
      _notifyScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _notifyScheduled = false;
        if (_coordinator.isDisposed) return;
        _notifier.value = _state;
      });
      return;
    }
    _notifier.value = next;
  }

  AnimationController? _ensureController() {
    if (_controller != null) return _controller;
    final vsync = _coordinator.vsync;
    if (vsync == null) return null;
    final controller = AnimationController(
      vsync: vsync,
      value: state.visualProgress.clamp(0.0, 1.0).toDouble(),
    );
    controller.addListener(_onTick);
    _controller = controller;
    return controller;
  }

  void _onTick() {
    final controller = _controller;
    if (controller == null || _coordinator.isDisposed) return;
    final current = state;
    if (current.phase != MiuixMotionLeasePhase.settling) return;
    final value = controller.value.clamp(0.0, 1.0).toDouble();
    _set(
      current.copyWith(
        visualProgress: value,
        rawProgress: value,
        velocityPxPerSecond: controller.velocity,
        velocityProgressPerSecond: controller.velocity,
      ),
    );
  }

  void _stopTicker() {
    _animationToken++;
    _controller?.stop();
  }

  void _applyImmediate(double value, MiuixMotionLeasePhase phase) {
    _stopTicker();
    final target = value >= 0.5;
    final controller = _ensureController();
    controller?.value = value;
    _set(
      state.copyWith(
        visualProgress: value,
        rawProgress: value,
        phase: phase,
        target: target ? MiuixMotionTarget.open : MiuixMotionTarget.closed,
        velocityPxPerSecond: 0.0,
        velocityProgressPerSecond: 0.0,
        directGesture: false,
      ),
    );
  }

  /// Runs a spring towards [target] from the painted value.
  ///
  /// Returns null when the motion completed synchronously (reduce motion,
  /// already at target or no ticker provider).
  TickerFuture? _spring(
    double target, {
    required double velocityProgressPerSecond,
    required MiuixMotionLeasePhase phase,
    SpringDescription? spring,
    bool setTarget = true,
  }) {
    final normalized = target.clamp(0.0, 1.0).toDouble();
    final start = state.visualProgress.clamp(0.0, 1.0).toDouble();
    final velocity = velocityProgressPerSecond.clamp(-3.0, 3.0).toDouble();
    final controller = _ensureController();
    if (_coordinator.reduceMotion ||
        controller == null ||
        ((normalized - start).abs() <= 0.0005 && velocity.abs() <= 0.01)) {
      _applyImmediate(normalized, phase);
      return null;
    }
    _stopTicker();
    controller.value = start;
    final token = ++_animationToken;
    final targetState = setTarget
        ? (normalized >= 0.5
              ? MiuixMotionTarget.open
              : MiuixMotionTarget.closed)
        : state.target;
    _set(
      state.copyWith(
        phase: phase,
        target: targetState,
        velocityProgressPerSecond: velocity,
        directGesture: false,
        reduceMotion: _coordinator.reduceMotion,
      ),
    );
    final simulation = SpringSimulation(
      spring ?? MiuixMotion.settleSpring,
      start,
      normalized,
      velocity,
      tolerance: MiuixMotion.springTolerance,
    );
    final future = controller.animateWith(simulation);
    future.whenCompleteOrCancel(() {
      if (_coordinator.isDisposed || token != _animationToken) return;
      // Pin the endpoint. SpringSimulation completes inside its tolerance and
      // leaving that tiny error in the channel makes the next handoff begin
      // from 0.999x, which is visible on a glass edge at high refresh rates.
      _controller?.value = normalized;
      _set(
        state.copyWith(
          visualProgress: normalized,
          rawProgress: normalized,
          phase: MiuixMotionLeasePhase.idle,
          velocityPxPerSecond: 0.0,
          velocityProgressPerSecond: 0.0,
          directGesture: false,
        ),
      );
    });
    return future;
  }

  void dispose() {
    _stopTicker();
    _controller?.removeListener(_onTick);
    _controller?.dispose();
    _controller = null;
    lease = null;
    handoff = null;
    _notifier.dispose();
  }
}

/// Side-effect free animation coordinator shared by the Miuix shell.
///
/// One coordinator owns one [AnimationController] per [MiuixMotionChannel].
/// Pages and routes do not create their own controller for a coordinated
/// visual: they take a [MiuixMotionLease] and write progress through it.
/// Interrupting an animation stops the old ticker at the painted value, so a
/// new gesture, a reverse tap or a predictive-back drag continues from the
/// exact frame the user touched.
///
/// The coordinator holds no business data and no [BuildContext]. The only
/// object reference it keeps is the identity of the active lease owner, and
/// that reference is cleared on release.
class MiuixMotionCoordinator {
  MiuixMotionCoordinator({this.vsync, this.reduceMotion = false});

  /// Ticker provider driving the per-channel controllers. Null disables
  /// controller-based animation (direct updates still work).
  final TickerProvider? vsync;

  /// Skips animations while still running the full lease lifecycle.
  bool reduceMotion;

  bool _disposed = false;
  final Map<MiuixMotionChannel, _MotionChannel> _channels = {};

  bool get isDisposed => _disposed;

  _MotionChannel _channel(MiuixMotionChannel channel) =>
      _channels.putIfAbsent(channel, () => _MotionChannel(channel, this));

  /// Current snapshot of [channel].
  MiuixMotionState stateOf(MiuixMotionChannel channel) =>
      _channel(channel).state;

  /// Listenable snapshot for widgets that paint a coordinated value.
  ValueListenable<MiuixMotionState> listenableOf(MiuixMotionChannel channel) =>
      _channel(channel).listenable;

  MiuixMotionLease? activeLeaseOf(MiuixMotionChannel channel) =>
      _channel(channel).lease;

  /// Pending handoff token of [channel], if an outgoing owner left one and the
  /// incoming owner has not taken over yet.
  MotionHandoffToken? pendingHandoff(MiuixMotionChannel channel) {
    final ch = _channel(channel);
    return ch.handoffConsumed ? null : ch.handoff;
  }

  /// Starts a new transaction on [channel].
  ///
  /// Any previous lease is invalidated without resetting the painted value.
  /// A gesture or hero takeover (or a handoff continuation) inherits the
  /// painted [MiuixMotionState.visualProgress]; a fresh programmatic entry
  /// starts at [initialProgress].
  MiuixMotionLease begin({
    required MiuixMotionChannel channel,
    required Object owner,
    required double initialProgress,
    required double targetProgress,
    required MiuixMotionSource source,
    Object? transactionId,
  }) {
    final ch = _channel(channel);
    final current = ch.state;
    final pending = ch.handoff;
    final continuing = pending != null && !ch.handoffConsumed;
    final midMotion =
        current.phase == MiuixMotionLeasePhase.settling ||
        current.phase == MiuixMotionLeasePhase.dragging ||
        current.phase == MiuixMotionLeasePhase.handingOff;
    // A gesture / hero / predictive-back takeover interrupts a running motion
    // at the painted frame. Starting a fresh transaction from rest uses the
    // caller's initialProgress, so an old settled value never leaks in.
    final takingOver =
        continuing ||
        ((source == MiuixMotionSource.gesture ||
                source == MiuixMotionSource.predictiveBack ||
                source == MiuixMotionSource.hero) &&
            midMotion);
    final tx = transactionId ?? (continuing ? pending.transactionId : Object());
    final previous = ch.lease;
    previous?._released = true;
    ch._stopTicker();
    if (continuing && tx == pending.transactionId) {
      ch.handoffConsumed = true;
    }
    final start =
        (continuing
                ? pending.progress
                : (takingOver ? current.visualProgress : initialProgress))
            .clamp(0.0, 1.0)
            .toDouble();
    ch._ensureController()?.value = start;
    final lease = MiuixMotionLease._(this, channel, tx, owner, source);
    ch.lease = lease;
    final open = targetProgress >= 0.5;
    if (channel == MiuixMotionChannel.globalSearch) {
      miuixMotionLog('begin', {
        'channel': channel.name,
        'tx': tx.hashCode.toRadixString(16),
        'source': source.name,
        'from': start,
        'target': targetProgress,
      });
    }
    ch._set(
      MiuixMotionState(
        channel: channel,
        transactionId: tx,
        phase: MiuixMotionLeasePhase.idle,
        visualProgress: start,
        rawProgress: start,
        target: open ? MiuixMotionTarget.open : MiuixMotionTarget.closed,
        source: source,
        directGesture: source == MiuixMotionSource.gesture,
        reduceMotion: reduceMotion,
        owner: owner,
      ),
    );
    return lease;
  }

  bool _valid(MiuixMotionLease lease) =>
      !_disposed &&
      !lease._released &&
      !lease._handedOff &&
      identical(_channel(lease.channel).lease, lease);

  /// Streams a raw drag position. No curve is applied: visual progress equals
  /// the finger progress for this frame.
  void updateDirect(
    MiuixMotionLease lease,
    double progress, {
    double? velocityPxPerSecond,
    double? velocityProgressPerSecond,
  }) {
    if (!_valid(lease)) return;
    final ch = _channel(lease.channel);
    final value = progress.clamp(0.0, 1.0).toDouble();
    ch._stopTicker();
    final controller = ch._ensureController();
    controller?.value = value;
    ch._set(
      ch.state.copyWith(
        phase: MiuixMotionLeasePhase.dragging,
        visualProgress: value,
        rawProgress: value,
        velocityPxPerSecond: velocityPxPerSecond ?? 0.0,
        velocityProgressPerSecond: velocityProgressPerSecond ?? 0.0,
        directGesture: true,
        source: MiuixMotionSource.gesture,
        reduceMotion: reduceMotion,
      ),
    );
  }

  /// Places the channel at [progress] immediately, cancelling any running
  /// animation. Only the liquid glass motion adapter uses this for its
  /// explicit `snapTo` contract; normal motion always retargets through
  /// [springTo] / [animateTo].
  void snap(MiuixMotionLease lease, double progress) {
    if (!_valid(lease)) return;
    final ch = _channel(lease.channel);
    ch._applyImmediate(
      progress.clamp(0.0, 1.0).toDouble(),
      MiuixMotionLeasePhase.idle,
    );
  }

  /// Programmatic ease towards [target] from the painted value using the
  /// project's non-linear [curve].
  TickerFuture? animateTo(
    MiuixMotionLease lease,
    double target, {
    required Duration duration,
    required Curve curve,
  }) {
    if (!_valid(lease)) return null;
    final ch = _channel(lease.channel);
    final normalized = target.clamp(0.0, 1.0).toDouble();
    final start = ch.state.visualProgress.clamp(0.0, 1.0).toDouble();
    final controller = ch._ensureController();
    if (reduceMotion ||
        controller == null ||
        duration <= Duration.zero ||
        (normalized - start).abs() <= 0.0005) {
      ch._applyImmediate(normalized, MiuixMotionLeasePhase.idle);
      return null;
    }
    ch._stopTicker();
    controller.value = start;
    final token = ++ch._animationToken;
    ch._set(
      ch.state.copyWith(
        phase: MiuixMotionLeasePhase.settling,
        target: normalized >= 0.5
            ? MiuixMotionTarget.open
            : MiuixMotionTarget.closed,
        directGesture: false,
        velocityPxPerSecond: 0.0,
        velocityProgressPerSecond: 0.0,
        reduceMotion: reduceMotion,
      ),
    );
    final future = controller.animateTo(
      normalized,
      duration: duration,
      curve: curve,
    );
    future.whenCompleteOrCancel(() {
      if (_disposed || token != ch._animationToken) return;
      final settled = ch._controller?.value ?? normalized;
      ch._set(
        ch.state.copyWith(
          visualProgress: settled,
          rawProgress: settled,
          phase: MiuixMotionLeasePhase.idle,
          directGesture: false,
        ),
      );
    });
    return future;
  }

  /// Settles towards [target] with a spring seeded by [velocityProgressPerSecond].
  TickerFuture? springTo(
    MiuixMotionLease lease,
    double target, {
    required double velocityProgressPerSecond,
    SpringDescription? spring,
  }) {
    if (!_valid(lease)) return null;
    final ch = _channel(lease.channel);
    return ch._spring(
      target,
      velocityProgressPerSecond: velocityProgressPerSecond,
      phase: MiuixMotionLeasePhase.settling,
      spring: spring,
    );
  }

  /// Hands the painted state to [nextOwner].
  ///
  /// The old lease becomes inert immediately; the channel stays in the
  /// [MiuixMotionLeasePhase.handingOff] phase at the painted value until the
  /// incoming owner calls [begin] with the same [MotionHandoffToken.transactionId].
  MotionHandoffToken handoff(
    MiuixMotionLease lease, {
    required Object nextOwner,
    required Rect sourceRect,
    required Rect destinationRect,
    required Widget surface,
    Object? configuration,
  }) {
    if (!_valid(lease)) {
      throw StateError(
        'handoff() requires the active lease of ${lease.channel}',
      );
    }
    final ch = _channel(lease.channel);
    ch._stopTicker();
    final token = MotionHandoffToken(
      coordinator: this,
      transactionId: lease.transactionId,
      progress: ch.state.visualProgress,
      velocityProgressPerSecond: ch.state.velocityProgressPerSecond,
      sourceRect: sourceRect,
      destinationRect: destinationRect,
      surface: surface,
      configuration: configuration,
      nextOwner: nextOwner,
    );
    ch.handoff = token;
    ch.handoffConsumed = false;
    if (lease.channel == MiuixMotionChannel.globalSearch) {
      miuixMotionLog('handoff', {
        'tx': token.transactionId.hashCode.toRadixString(16),
        'progress': token.progress,
        'velocity': token.velocityProgressPerSecond,
      });
    }
    lease._handedOff = true;
    lease._released = true;
    ch.lease = null;
    ch._set(
      ch.state.copyWith(
        phase: MiuixMotionLeasePhase.handingOff,
        directGesture: false,
      ),
    );
    return token;
  }

  /// Aborts a pending handoff (for example a rejected push) and springs the
  /// channel back to closed from the painted value.
  void abortHandoff(
    MiuixMotionChannel channel, {
    double velocityProgressPerSecond = 0.0,
  }) {
    if (_disposed) return;
    final ch = _channel(channel);
    if (ch.handoff == null) return;
    ch.handoff = null;
    ch.handoffConsumed = false;
    if (channel == MiuixMotionChannel.globalSearch) {
      miuixMotionLog('abortHandoff', {
        'progress': ch.state.visualProgress,
        'velocity': velocityProgressPerSecond,
      });
    }
    ch._spring(
      0.0,
      velocityProgressPerSecond: velocityProgressPerSecond,
      phase: MiuixMotionLeasePhase.settling,
    );
    ch._set(ch.state.copyWith(clearOwner: true));
  }

  /// Marks [lease] committed; the painted value is kept so the incoming stage
  /// can continue from it.
  void commit(MiuixMotionLease lease) {
    if (!_valid(lease)) return;
    final ch = _channel(lease.channel);
    ch._stopTicker();
    if (lease.channel == MiuixMotionChannel.globalSearch) {
      miuixMotionLog('commit', {'progress': ch.state.visualProgress});
    }
    ch._set(ch.state.copyWith(phase: MiuixMotionLeasePhase.committed));
  }

  /// Marks [lease] cancelled (gesture reverted, route dismissed).
  void cancel(MiuixMotionLease lease) {
    if (!_valid(lease)) return;
    final ch = _channel(lease.channel);
    ch._stopTicker();
    if (lease.channel == MiuixMotionChannel.globalSearch) {
      miuixMotionLog('cancel', {'progress': ch.state.visualProgress});
    }
    ch._set(ch.state.copyWith(phase: MiuixMotionLeasePhase.cancelled));
  }

  /// Releases [lease] without touching the painted value.
  void release(MiuixMotionLease lease) {
    if (lease._released) return;
    lease._released = true;
    if (_disposed) return;
    final ch = _channel(lease.channel);
    if (!identical(ch.lease, lease)) return;
    ch._stopTicker();
    ch.lease = null;
    if (lease.channel == MiuixMotionChannel.globalSearch) {
      miuixMotionLog('release', {'progress': ch.state.visualProgress});
    }
    ch._set(
      ch.state.copyWith(
        phase: MiuixMotionLeasePhase.idle,
        directGesture: false,
        velocityPxPerSecond: 0.0,
        velocityProgressPerSecond: 0.0,
        clearOwner: true,
      ),
    );
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    for (final ch in _channels.values) {
      ch.dispose();
    }
    _channels.clear();
  }
}

/// Provides a [MiuixMotionCoordinator] to the widget tree.
///
/// Installed once by the app shell. It owns the ticker provider for the
/// coordinator so every channel shares one ticker lifetime with the shell.
class MiuixMotionScope extends StatefulWidget {
  const MiuixMotionScope({super.key, required this.child, this.coordinator});

  final Widget child;

  /// Optional external coordinator (tests or hosts that already own one).
  /// When omitted the scope creates and disposes its own.
  final MiuixMotionCoordinator? coordinator;

  static MiuixMotionCoordinator? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_MiuixMotionScope>()
      ?.coordinator;

  static MiuixMotionCoordinator of(BuildContext context) {
    final coordinator = maybeOf(context);
    assert(coordinator != null, 'No MiuixMotionScope found in context');
    return coordinator!;
  }

  @override
  State<MiuixMotionScope> createState() => _MiuixMotionScopeState();
}

class _MiuixMotionScopeState extends State<MiuixMotionScope>
    with TickerProviderStateMixin {
  MiuixMotionCoordinator? _owned;

  MiuixMotionCoordinator get _coordinator =>
      widget.coordinator ?? (_owned ??= MiuixMotionCoordinator(vsync: this));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _coordinator.reduceMotion = MiuixMotion.reduceMotionOf(context);
  }

  @override
  void dispose() {
    _owned?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _coordinator.reduceMotion = MiuixMotion.reduceMotionOf(context);
    return _MiuixMotionScope(coordinator: _coordinator, child: widget.child);
  }
}

class _MiuixMotionScope extends InheritedWidget {
  const _MiuixMotionScope({required this.coordinator, required super.child});

  final MiuixMotionCoordinator coordinator;

  @override
  bool updateShouldNotify(_MiuixMotionScope oldWidget) =>
      coordinator != oldWidget.coordinator;
}
