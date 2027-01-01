import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:venera/theme/miuix/miuix_motion_coordinator.dart';

/// Contract between a MiVenera motion channel and liquid glass visuals.
///
/// The adapter owns no visual state of its own: it observes a channel of the
/// shared [MiuixMotionCoordinator] and exposes the painted progress/velocity in
/// the shape liquid glass surfaces and morph controllers expect.
///
/// Rules enforced by the implementation in [MiuixLiquidGlassMotionAdapter]:
///
/// * a single driver per visual — the coordinator drives, the optional
///   [GlassMorphController] is a passive mirror updated from the painted value;
/// * retargeting never resets the progress to 0 or 1;
/// * a gesture interruption keeps the painted value and can be reversed;
/// * release velocity survives into the settle spring;
/// * Reduce Motion jumps to the target while still running the full lease
///   lifecycle.
abstract interface class LiquidGlassMotionAdapter implements Listenable {
  /// Current painted progress in `[0, 1]`.
  double get value;

  /// Current velocity in progress units per second.
  double get velocity;

  /// True while a pointer/interactive gesture drives the value.
  bool get isInteractive;

  /// Streams an interactive (finger-following) value. No curve is applied.
  void setInteractiveValue(double value, {double velocity = 0});

  /// Settles towards [target], continuing from the painted [value] with the
  /// release [velocity].
  void settleTo(double target, {double velocity = 0});

  /// Stops the running settle at the painted value (for example a cancelled
  /// predictive-back gesture) so the next motion continues from that frame.
  void cancelAndHold();

  /// Places the value at [value] immediately (reduce motion / explicit snap).
  void snapTo(double value);
}

/// Bridges one [MiuixMotionChannel] to liquid glass morph visuals.
///
/// The [coordinator] stays the single source of truth. Every call updates the
/// channel's lease and [value]/[velocity]/[isInteractive] follow the channel
/// state. When a [TickerProvider] is supplied, a [GlassMorphController] is
/// mirrored from the painted value so `computeState` can derive morph geometry
/// from the exact same frame; the morph controller is never started with its
/// own open/close spring (that would create a second driver for the same
/// property).
class MiuixLiquidGlassMotionAdapter extends ChangeNotifier
    implements LiquidGlassMotionAdapter {
  MiuixLiquidGlassMotionAdapter({
    required this.coordinator,
    required this.channel,
    required this.owner,
    TickerProvider? vsync,
    MorphSpeed speed = MorphSpeed.normal,
    MorphStyle style = MorphStyle.teardrop,
  }) : _morph = vsync == null
           ? null
           : GlassMorphController(vsync: vsync, speed: speed, style: style) {
    _listenable = coordinator.listenableOf(channel);
    final initial = _listenable.value;
    _value = initial.visualProgress.clamp(0.0, 1.0).toDouble();
    _velocity = initial.velocityProgressPerSecond;
    _interactive = initial.phase == MiuixMotionLeasePhase.dragging;
    _listenable.addListener(_onStateChanged);
    _mirrorToMorph();
  }

  final MiuixMotionCoordinator coordinator;
  final MiuixMotionChannel channel;

  /// Identity of the owning widget/state. Used when the lease is created.
  final Object owner;

  final GlassMorphController? _morph;
  late final ValueListenable<MiuixMotionState> _listenable;

  MiuixMotionLease? _lease;
  double _value = 0.0;
  double _velocity = 0.0;
  bool _interactive = false;
  bool _disposed = false;

  /// Passive morph controller mirroring [value], if the adapter was given a
  /// [TickerProvider].
  GlassMorphController? get morphController => _morph;

  @override
  double get value => _value;

  @override
  double get velocity => _velocity;

  @override
  bool get isInteractive => _interactive;

  /// The active coordinator lease, if any.
  MiuixMotionLease? get lease => _lease;

  /// Latest snapshot of the bridged channel.
  MiuixMotionState get state => coordinator.stateOf(channel);

  @override
  void setInteractiveValue(double value, {double velocity = 0}) {
    if (_disposed) return;
    final lease = _ensureLease(
      target: value >= 0.5 ? 1.0 : 0.0,
      source: MiuixMotionSource.gesture,
    );
    _velocity = velocity;
    coordinator.updateDirect(
      lease,
      value.clamp(0.0, 1.0).toDouble(),
      velocityPxPerSecond: velocity,
      velocityProgressPerSecond: velocity,
    );
  }

  @override
  void settleTo(double target, {double velocity = 0}) {
    settleToWithFuture(target, velocity: velocity);
  }

  /// Same as [settleTo] but returns the coordinator's ticker future.
  ///
  /// `null` means the motion completed synchronously (Reduce Motion, already
  /// at the target, or no ticker provider) so the caller can release the
  /// lease immediately.
  TickerFuture? settleToWithFuture(double target, {double velocity = 0}) {
    if (_disposed) return null;
    final normalized = target.clamp(0.0, 1.0).toDouble();
    _velocity = velocity;
    final lease = _ensureLease(
      target: normalized,
      source: MiuixMotionSource.programmatic,
    );
    return coordinator.springTo(
      lease,
      normalized,
      velocityProgressPerSecond: velocity,
    );
  }

  @override
  void cancelAndHold() {
    if (_disposed) return;
    final lease = _lease;
    if (lease == null) return;
    if (lease.isActive) {
      coordinator.cancel(lease);
    }
  }

  @override
  void snapTo(double value) {
    if (_disposed) return;
    final normalized = value.clamp(0.0, 1.0).toDouble();
    final lease = _ensureLease(
      target: normalized,
      source: MiuixMotionSource.programmatic,
    );
    coordinator.snap(lease, normalized);
  }

  /// Starts settling as a predictive-back driven motion.
  ///
  /// Predictive back is a separate [MiuixMotionSource] so the coordinator
  /// knows a finger-or-system gesture owns the channel and a handoff or a new
  /// gesture may take over from the painted frame.
  void beginPredictiveBack({double initialValue = 0.0}) {
    if (_disposed) return;
    final lease = coordinator.begin(
      channel: channel,
      owner: owner,
      initialProgress: initialValue.clamp(0.0, 1.0).toDouble(),
      targetProgress: 1.0,
      source: MiuixMotionSource.predictiveBack,
    );
    _lease = lease;
  }

  /// Releases the coordinator lease without changing the painted value.
  void detach() {
    final lease = _lease;
    _lease = null;
    if (lease != null && lease.isActive) {
      lease.release();
    }
  }

  MiuixMotionLease _ensureLease({
    required double target,
    required MiuixMotionSource source,
  }) {
    final existing = _lease;
    if (existing != null && existing.isActive) return existing;
    final lease = coordinator.begin(
      channel: channel,
      owner: owner,
      initialProgress: _value,
      targetProgress: target,
      source: source,
    );
    _lease = lease;
    return lease;
  }

  void _onStateChanged() {
    if (_disposed) return;
    final next = _listenable.value;
    final nextValue = next.visualProgress.clamp(0.0, 1.0).toDouble();
    final nextVelocity = next.velocityProgressPerSecond;
    final nextInteractive = next.phase == MiuixMotionLeasePhase.dragging;
    if (nextValue == _value &&
        nextVelocity == _velocity &&
        nextInteractive == _interactive) {
      return;
    }
    _value = nextValue;
    _velocity = nextVelocity;
    _interactive = nextInteractive;
    _mirrorToMorph();
    notifyListeners();
  }

  void _mirrorToMorph() {
    final morph = _morph;
    if (morph == null) return;
    final animation = morph.animation;
    if (animation.value != _value) {
      // Writing the unbounded controller keeps `computeState` and the cached
      // elapse in sync without starting the morph controller's own spring.
      animation.value = _value;
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _listenable.removeListener(_onStateChanged);
    final lease = _lease;
    _lease = null;
    if (lease != null && lease.isActive) {
      lease.release();
    }
    _morph?.dispose();
    super.dispose();
  }
}
