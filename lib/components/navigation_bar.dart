part of 'components.dart';

class PaneItemEntry {
  String label;

  IconData icon;

  IconData activeIcon;

  PaneItemEntry({
    required this.label,
    required this.icon,
    required this.activeIcon,
  });
}

class PaneActionEntry {
  String label;

  IconData icon;

  VoidCallback onTap;

  /// When true this action is not shown as its own toolbar button in the
  /// Miuix layout; it is collected into the glass overflow menu instead.
  ///
  /// The MaterialDesign layout keeps rendering every action as before.
  bool miuixOverflow;

  /// Whether this action is currently available. Disabled actions still show
  /// in the overflow menu, but are rendered dimmed and cannot be selected.
  bool enabled;

  /// Whether selecting this action from the Miuix overflow menu removes the
  /// panel immediately instead of morphing it back into the trigger button.
  ///
  /// Used by actions that immediately push another page: the page transition
  /// then covers the current page directly, without a visible retract first.
  bool miuixInstantDismiss;

  PaneActionEntry({
    required this.label,
    required this.icon,
    required this.onTap,
    this.miuixOverflow = false,
    this.enabled = true,
    this.miuixInstantDismiss = false,
  });
}

/// Marks pages rendered beneath the floating Miuix top bar. Their own
/// persistent headers keep their action row below the tab bar, but leave the
/// status-bar band transparent for the shared gradient blur.
class _MiuixOverlayScope extends InheritedWidget {
  const _MiuixOverlayScope({required this.active, required super.child});

  final bool active;

  static bool of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<_MiuixOverlayScope>()
          ?.active ??
      false;

  @override
  bool updateShouldNotify(_MiuixOverlayScope oldWidget) =>
      active != oldWidget.active;
}

/// Whether the page is displayed underneath the shared Miuix gradient top bar.
bool isUnderMiuixOverlayHeader(BuildContext context) =>
    _MiuixOverlayScope.of(context);

/// Defaults and release policy for the top-edge pull gesture that opens
/// global search.
abstract final class MiuixTopPullSearchDefaults {
  /// Downward finger travel at the top edge that maps to the full search
  /// expansion (drag-following progress 0..1).
  ///
  /// This is intentionally larger than a small overscroll bounce, so pulling
  /// merely to restore an expanded title or reveal the bottom capsule never
  /// launches search by accident.
  static const double triggerDistance = MiuixSearchPullGeometry.triggerDistance;

  /// Hard minimum finger travel required before any release may open search.
  ///
  /// A fast flick shorter than this distance always springs back, even when
  /// its release velocity is very high.
  static const double minCommitDistance =
      MiuixSearchPullGeometry.triggerDistance;

  /// Upward release speed (px/s) that marks a pull as a reversal.
  ///
  /// Once the finger is clearly moving back toward the top, releasing springs
  /// the preview back even if the accumulated distance still exceeds
  /// [minCommitDistance].
  static const double reversalCancelVelocity = 480.0;

  /// Single release decision for the top-pull search gesture.
  ///
  /// A pull commits only after reaching the shared [minCommitDistance] floor
  /// and only when the finger is not clearly reversing at release. Keep all
  /// distance/velocity tuning here instead of scattering it across the
  /// scroll listener and the pane host.
  static bool shouldCommit({
    required double distance,
    required double velocity,
  }) {
    if (distance < minCommitDistance) return false;
    if (velocity <= -reversalCancelVelocity) return false;
    return true;
  }
}

/// Exposes the host pane's top-pull search action to the four main tabs.
///
/// Only installed by [NaviPane] when the host supplies [onTopPullSearch].
/// Pushed pages and standalone lists therefore keep their existing scrolling
/// behaviour without an extra notification listener.
class MiuixTopPullSearchScope extends InheritedWidget {
  const MiuixTopPullSearchScope({
    super.key,
    required this.host,
    required super.child,
  });

  final MiuixTopPullSearchHost host;

  static MiuixTopPullSearchScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MiuixTopPullSearchScope>();

  @override
  bool updateShouldNotify(MiuixTopPullSearchScope oldWidget) =>
      host != oldWidget.host;
}

/// Bridge between the pane's top-edge pull gesture and the shell that owns
/// the search route.
///
/// [onPullUpdate] streams the live downward finger distance while the drag is
/// active so the search entry can follow the finger, and [onPullEnd] reports
/// the final distance together with the downward release velocity (px/s) so
/// the shell can commit or spring the expansion back.
abstract interface class MiuixTopPullSearchHost {
  /// Downward distance of the live top-edge pull (px, >= 0) and the current
  /// downward finger velocity (px/s).
  void onPullUpdate(double distance, double velocity);

  /// The pull ended with the given distance and downward velocity.
  ///
  /// A negative velocity means the finger was moving back up when released.
  /// Fired from the pointer release and, as a fallback, from the scroll end
  /// notification.
  void onPullEnd(double distance, double velocity);
}

/// Defaults for the rolling (collapsing) Miuix page title.
///
/// The shared header is an action row of [MiuixGradientBarDefaults.barHeight]
/// followed by a title band of [titleExtent]. At rest the title is large and
/// left-aligned inside that band; as the content scrolls up by
/// [collapseDistance] it shrinks and travels to the centre of the action row,
/// between the action buttons.
abstract final class MiuixRollingHeaderDefaults {
  /// Height of the title band below the action row.
  static const double titleExtent = 56;

  /// Scroll distance over which the title fully collapses.
  static const double collapseDistance = titleExtent;

  /// Font size of the expanded, left-aligned title.
  static const double titleFontSize = 32;

  /// Font size of the collapsed title in the action row.
  static const double collapsedTitleFontSize = 22;
}

/// Canonical continuous state for one page's rolling Miuix header.
///
/// Every visual property of the shared header is derived from [value] so the
/// title, blur/tint band and content top inset cannot drift apart while a
/// scroll gesture, overscroll bounce or filter switch is in flight. It extends
/// [ValueNotifier] to stay source-compatible with the existing page scopes
/// that listen to `collapse` directly.
class MiuixHeaderController extends ValueNotifier<double> {
  MiuixHeaderController([double value = 0.0])
    : super(value.clamp(0.0, 1.0).toDouble());

  static const double _epsilon = 0.0005;

  /// Downward pull distance at the top edge (positive while overscrolling).
  ///
  /// The title and floating filter bar translate down by this amount so a
  /// bouncing/ballistic pull moves the whole header together with the list
  /// instead of stopping at the expanded state and opening a gap. Kept as a
  /// separate notifier so the canonical collapse progress stays 0..1.
  final ValueNotifier<double> overscroll = ValueNotifier<double>(0.0);

  /// Combined listenable for widgets that paint both collapse and overscroll.
  late final Listenable visuals = Listenable.merge([this, overscroll]);

  double get overscrollOffset => overscroll.value;

  void updateOverscroll(double next) {
    final clamped = next.clamp(0.0, 200.0).toDouble();
    if ((clamped - overscroll.value).abs() <= _epsilon) return;
    overscroll.value = clamped;
  }

  @override
  void dispose() {
    overscroll.dispose();
    super.dispose();
  }

  double get collapseProgress => value.clamp(0.0, 1.0).toDouble();

  /// Blur strength progress (same canonical progress, eased for sampling).
  double get blurProgress => collapseProgress;

  /// Surface tint progress (same canonical progress).
  double get tintProgress => collapseProgress;

  /// Title travel / scale progress (same canonical progress).
  double get titleProgress => collapseProgress;

  /// Remaining height of the rolling title band above the content.
  double get contentTopInset =>
      MiuixRollingHeaderDefaults.titleExtent * (1 - collapseProgress);

  bool get isExpanded => collapseProgress <= _epsilon;

  bool get isCollapsed => collapseProgress >= 1 - _epsilon;

  /// Updates the canonical progress while guaranteeing the 0..1 bounds and
  /// reporting whether a visible change happened.
  bool update(double next, {bool exact = false}) {
    final clamped = next.clamp(0.0, 1.0).toDouble();
    if (!exact && (clamped - collapseProgress).abs() <= _epsilon) {
      return false;
    }
    if (exact && clamped == collapseProgress) return false;
    value = clamped;
    return true;
  }
}

/// Exposes one page's rolling-header progress to the scrollables inside it.
///
/// Installed by the Miuix pane around every page layer, so each tab keeps its
/// own collapse progress (and scroll offset) across tab switches and while it
/// is offstage. Material layouts do not install a scope, which turns the
/// scroll listener below into a no-op.
class MiuixRollingHeaderScope extends InheritedWidget {
  const MiuixRollingHeaderScope({
    super.key,
    required this.collapse,
    required this.pageIndex,
    required super.child,
  });

  /// Progress from 0 (expanded, at rest) to 1 (collapsed in the action row).
  final MiuixHeaderController collapse;

  /// Index of the page in the hosting [NaviPane].
  final int pageIndex;

  static MiuixRollingHeaderScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MiuixRollingHeaderScope>();

  static MiuixHeaderController? collapseOf(BuildContext context) =>
      maybeOf(context)?.collapse;

  /// Publishes the page's overflow entries (for example favorite folder
  /// actions) to the shared More menu of the hosting pane. Call from `build`;
  /// pages outside a Miuix pane simply have their entries dropped.
  static void registerOverflowEntries(
    BuildContext context,
    List<MenuEntry> entries,
  ) {
    final scope = context
        .getInheritedWidgetOfExactType<MiuixRollingHeaderScope>();
    final pane = context.findAncestorStateOfType<NaviPaneState>();
    if (scope == null || pane == null) return;
    pane.setMiuixPageActionEntries(scope.pageIndex, entries);
  }

  @override
  bool updateShouldNotify(MiuixRollingHeaderScope oldWidget) =>
      collapse != oldWidget.collapse || pageIndex != oldWidget.pageIndex;
}

/// Drives the nearest [MiuixRollingHeaderScope] from the vertical scroll
/// offset of [child].
///
/// Only the outermost vertical scrollable counts: nested lists and horizontal
/// rows report a larger notification depth and are ignored. Metrics
/// notifications cover pages that are first laid out at a restored offset
/// (or whose content extent changes), and scroll notifications drive the
/// continuous follow-the-finger motion. Overscroll is clamped by the progress
/// value itself.
///
/// Filter tabs (for example the capsule chips of Explore, Categories and
/// Favorites) swap the scrollable below the same page header without touching
/// the shared collapse progress. A freshly laid-out tab starts at offset 0
/// while the header may already be collapsed, so passive layout offsets never
/// move the header back down: the missing distance is kept as pending virtual
/// scroll distance at the top that the user can pull back out. Only real user
/// scrolling changes the collapse progress; a new tab that starts at the top
/// therefore stays collapsed until the user drags down past the pending
/// distance, and scrolling such a tab up does not make the title expand.
class MiuixRollingHeaderScrollListener extends StatefulWidget {
  const MiuixRollingHeaderScrollListener({super.key, required this.child});

  final Widget child;

  @override
  State<MiuixRollingHeaderScrollListener> createState() =>
      _MiuixRollingHeaderScrollListenerState();
}

class _MiuixRollingHeaderScrollListenerState
    extends State<MiuixRollingHeaderScrollListener> {
  static const double _distance = MiuixRollingHeaderDefaults.collapseDistance;
  static const double _epsilon = 0.0005;

  MiuixHeaderController? _collapse;

  /// Virtual scroll coordinate (px) of this scrollable, where the header
  /// progress is `clamp(virtual / collapseDistance, 0, 1)`.
  ///
  /// It usually equals the physical scroll offset. When the shared header is
  /// already collapsed but this scrollable rests at the top (a freshly created
  /// filter tab), the virtual coordinate starts at the full collapse distance
  /// so the pending part is paid back only by dragging down. A sibling tab
  /// that stays alive keeps its own coordinate and re-anchors whenever another
  /// scrollable changed the shared progress in between.
  double? _virtual;

  /// Shared progress value this scrollable last wrote or reconciled against.
  double? _seenCollapse;

  /// Physical scroll offset observed on the previous notification.
  double? _pixels;

  /// Top-pull search action installed by [NaviPane]. Null outside the main tabs.
  MiuixTopPullSearchScope? _topPullSearch;

  /// Whether the active drag started at the top edge.
  bool _topPullEligible = false;

  /// Guards against firing the end callback twice during the same drag.
  bool _topPullTriggered = false;

  /// Signed distance accumulated during the current top-edge pull.
  double _topPullDistance = 0.0;

  /// Smoothed downward velocity (px/s) of the current top-edge pull.
  double _topPullVelocity = 0.0;

  /// Time of the last velocity sample of the current top-edge pull.
  Duration? _topPullLastAt;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _topPullSearch = MiuixTopPullSearchScope.maybeOf(context);
    final collapse = MiuixRollingHeaderScope.collapseOf(context);
    if (!identical(collapse, _collapse)) {
      _collapse = collapse;
      _virtual = null;
      _seenCollapse = null;
      _pixels = null;
    }
  }

  bool _isTracked(ScrollMetrics metrics, int depth) =>
      depth == 0 &&
      metrics.axis == Axis.vertical &&
      metrics.hasPixels &&
      metrics.hasContentDimensions;

  /// Virtual coordinate consistent with [collapse] (shared progress) and the
  /// physical offset [pixels]: physical distance wins when the list is already
  /// scrolled further than the header, otherwise the difference is the
  /// pending distance that dragging down has to pay back before the title
  /// starts expanding.
  double _anchor(double collapse, double pixels) {
    final base = pixels <= 0.0 ? 0.0 : pixels;
    final physical = pixels.clamp(0.0, _distance).toDouble();
    final debt = (collapse * _distance - physical)
        .clamp(0.0, _distance)
        .toDouble();
    return base + debt;
  }

  /// Re-anchors this scrollable when another scrollable (or a page) changed
  /// the shared progress since it last drove it.
  void _syncWithShared(double physicalPixels) {
    final collapse = _collapse;
    if (collapse == null) return;
    final shared = collapse.value.clamp(0.0, 1.0).toDouble();
    final seen = _seenCollapse;
    if (_virtual == null || seen == null || (shared - seen).abs() > _epsilon) {
      _virtual = _anchor(shared, physicalPixels);
    }
    _seenCollapse = shared;
    _pixels = physicalPixels;
  }

  void _applyDelta(double delta, double physicalPixels) {
    final collapse = _collapse;
    if (collapse == null) return;
    final next = ((_virtual ?? 0.0) + delta).clamp(0.0, double.infinity);
    _virtual = next.toDouble();
    _pixels = physicalPixels;
    final target = (next / _distance).clamp(0.0, 1.0).toDouble();
    _seenCollapse = collapse.collapseProgress;
    collapse.update(target, exact: target <= 0.0 || target >= 1.0);
    _seenCollapse = collapse.collapseProgress;
  }

  /// Publishes the physical overscroll distance to the header visuals.
  void _syncOverscroll(double pixels) {
    _collapse?.updateOverscroll(pixels < 0.0 ? -pixels : 0.0);
  }

  /// Layout-driven metrics (first layout, restored offset, content extent
  /// change). A scrollable seen for the first time reflects its offset when
  /// that already implies more progress than the shared header. Otherwise the
  /// shared progress is kept and only the pending distance is reconciled, so
  /// a freshly created filter tab at offset 0 never pulls a collapsed title
  /// back down.
  bool _handleMetrics(ScrollMetricsNotification notification) {
    if (!_isTracked(notification.metrics, notification.depth)) return false;
    final collapse = _collapse;
    if (collapse == null) return false;
    final pixels = notification.metrics.pixels;
    _syncOverscroll(pixels);
    if (_virtual == null) {
      final shared = collapse.value.clamp(0.0, 1.0).toDouble();
      final target = (pixels / _distance).clamp(0.0, 1.0).toDouble();
      if (target > shared + _epsilon) {
        _virtual = pixels;
        _pixels = pixels;
        _seenCollapse = shared;
        collapse.update(target, exact: target <= 0.0 || target >= 1.0);
        _seenCollapse = collapse.collapseProgress;
        return false;
      }
      _virtual = _anchor(shared, pixels);
      _seenCollapse = shared;
      _pixels = pixels;
    } else {
      _syncWithShared(pixels);
    }
    return false;
  }

  void _resetTopPullSearch() {
    _topPullEligible = false;
    _topPullTriggered = false;
    _topPullDistance = 0.0;
    _topPullVelocity = 0.0;
    _topPullLastAt = null;
  }

  /// A user gesture that starts at the very top and pulls downward opens
  /// search while it follows the finger. The live distance streams to
  /// [MiuixTopPullSearchHost.onPullUpdate]; on release the final distance and
  /// downward velocity reach [MiuixTopPullSearchHost.onPullEnd] so the shell
  /// commits or springs the expansion back. It works for both clamping
  /// physics (negative overscroll notifications) and bouncing physics
  /// (negative pixels plus scroll updates). Starting away from the top never
  /// arms the gesture, so scrolling back to the top cannot accidentally open
  /// search.
  void _handleTopPullSearch(ScrollNotification notification) {
    final search = _topPullSearch;
    if (search == null) return;
    if (notification is ScrollStartNotification) {
      _resetTopPullSearch();
      _topPullEligible =
          notification.dragDetails != null &&
          notification.metrics.pixels <= 0.0;
      // If the previous release is still springing the preview closed, a new
      // pull continues from the painted frame instead of snapping the pill
      // back to the button at zero. This makes the rebound interruptible.
      if (_topPullEligible && search.host is _PanePullSearchHost) {
        final active = (search.host as _PanePullSearchHost).activeProgress;
        if (active > 0.0 && active < 1.0) {
          _topPullDistance = MiuixSearchPullGeometry.distanceForProgress(
            active,
            viewportHeight: MediaQuery.sizeOf(context).height,
          );
          _topPullVelocity = 0.0;
        }
      }
      return;
    }
    if (notification is ScrollEndNotification) {
      if (_topPullEligible && _topPullDistance > 0.0) {
        _topPullTriggered = true;
        search.host.onPullEnd(_topPullDistance, _topPullVelocity);
      }
      _resetTopPullSearch();
      return;
    }
    if (!_topPullEligible || _topPullTriggered) return;
    final DragUpdateDetails? drag = switch (notification) {
      ScrollUpdateNotification n => n.dragDetails,
      OverscrollNotification n => n.dragDetails,
      _ => null,
    };
    if (drag == null) return;
    if (notification.metrics.pixels > 0.0) {
      if (_topPullDistance > 0.0) {
        _topPullDistance = 0.0;
        _topPullVelocity = 0.0;
        _topPullLastAt = null;
        search.host.onPullUpdate(0.0, 0.0);
      }
      return;
    }
    final now = SchedulerBinding.instance.currentSystemFrameTimeStamp;
    final lastAt = _topPullLastAt;
    if (lastAt != null) {
      final dt = (now - lastAt).inMicroseconds / 1000000.0;
      if (dt > 0.0001 && dt < 0.25) {
        final instant = (drag.delta.dy / dt).clamp(-8000.0, 8000.0).toDouble();
        if (instant < 0.0 || _topPullVelocity < 0.0) {
          // Keep upward reversal velocity immediate so a stale smoothed
          // downward average can never turn a reversal back into a commit.
          _topPullVelocity = instant;
        } else {
          _topPullVelocity = (instant * 0.4 + _topPullVelocity * 0.6)
              .clamp(-8000.0, 8000.0)
              .toDouble();
        }
      }
    }
    _topPullLastAt = now;
    final next = _topPullDistance + drag.delta.dy;
    if (next < 0.0 && _topPullDistance <= 0.0) {
      // Never armed: keep the release silent so a stray upward start does not
      // commit the search when the finger returns to the top.
      return;
    }
    _topPullDistance = next.clamp(0.0, double.infinity);
    search.host.onPullUpdate(_topPullDistance, _topPullVelocity);
  }

  bool _handleScroll(ScrollNotification notification) {
    if (!_isTracked(notification.metrics, notification.depth)) return false;
    _handleTopPullSearch(notification);
    if (_collapse == null) return false;
    final pixels = notification.metrics.pixels;
    _syncOverscroll(pixels);
    if (notification is ScrollStartNotification) {
      _syncWithShared(pixels);
      return false;
    }
    if (notification is UserScrollNotification) {
      // A new user scroll owns the header; old ballistic notifications from a
      // previous gesture must not keep driving the progress.
      return false;
    }
    if (notification is ScrollEndNotification) {
      _pixels = pixels;
      _syncOverscroll(pixels);
      final collapse = _collapse!;
      final virtual = _virtual;
      if (virtual != null) {
        if (pixels <= 0.0 && virtual <= _epsilon) {
          _seenCollapse = collapse.collapseProgress;
          collapse.update(0.0, exact: true);
          _seenCollapse = collapse.collapseProgress;
        } else if (pixels >= _distance) {
          _seenCollapse = collapse.collapseProgress;
          collapse.update(1.0, exact: true);
          _seenCollapse = collapse.collapseProgress;
        } else if (pixels > 0.0 && (virtual - pixels).abs() <= _epsilon) {
          final target = (pixels / _distance).clamp(0.0, 1.0).toDouble();
          _seenCollapse = collapse.collapseProgress;
          collapse.update(target, exact: target <= 0.0 || target >= 1.0);
          _seenCollapse = collapse.collapseProgress;
        }
      }
      return false;
    }
    if (notification is ScrollUpdateNotification) {
      // Ignore stale ballistic frames that arrive after a different user drag
      // ended; the current drag will send its own update next.
      final scrollDelta =
          notification.scrollDelta ?? (pixels - (_pixels ?? pixels));
      if (scrollDelta == 0.0) {
        _pixels = pixels;
        return false;
      }
      // Rebounding from a top overscroll is not user scrolling and must not
      // collapse the title again while the list springs back to offset 0.
      // A programmatic jump from a positive offset to 0 is NOT an overscroll
      // bounce and must restore the expanded header.
      final previousPixels = _pixels;
      // A ballistic frame moving deeper into a top overscroll (pixels going
      // more negative) is still part of the list's inertia and must keep
      // driving the header. Only the spring-back towards offset 0 is ignored
      // for collapse progress; its distance is published through overscroll
      // so the title and pills follow the rebound back to rest.
      final overscrollInertia =
          notification.dragDetails == null &&
          scrollDelta < 0.0 &&
          pixels <= 0.0;
      final bouncedFromOverscroll =
          notification.dragDetails == null &&
          !overscrollInertia &&
          (pixels < 0.0 ||
              (previousPixels != null && previousPixels < 0.0) ||
              pixels - scrollDelta < 0.0);
      if (bouncedFromOverscroll) {
        _syncWithShared(pixels);
        return false;
      }
      // Bouncing physics applies friction to a top overscroll, so the same
      // finger pull moves the list much less than the drag. Drive the header
      // from the raw finger pull at the top edge: one pull then restores the
      // title instead of getting split across two gestures.
      final rawDown = notification.dragDetails?.delta.dy ?? 0.0;
      final delta = scrollDelta < 0.0 && rawDown > 0.0 && pixels <= 0.0
          ? -rawDown
          : scrollDelta;
      _syncWithShared(pixels - scrollDelta);
      _applyDelta(delta, pixels);
      return false;
    }
    if (notification is OverscrollNotification) {
      _syncOverscroll(pixels);
      if (notification.overscroll == 0.0) {
        _pixels = pixels;
        return false;
      }
      _syncWithShared(pixels);
      // Clamping physics keeps the pixels at the top edge and reports the
      // downward pull as negative overscroll. It consumes the pending top
      // distance exactly like the negative pixels of a bouncing overscroll.
      if (notification.overscroll < 0.0 && notification.dragDetails != null) {
        final rawDown = notification.dragDetails!.delta.dy;
        _applyDelta(rawDown > 0.0 ? -rawDown : notification.overscroll, pixels);
      }
      return false;
    }
    _pixels = pixels;
    return false;
  }

  @override
  void dispose() {
    _collapse = null;
    _virtual = null;
    _seenCollapse = null;
    _pixels = null;
    _topPullSearch = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_collapse == null && _topPullSearch == null) return widget.child;
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: _handleMetrics,
      child: NotificationListener<ScrollNotification>(
        onNotification: _handleScroll,
        child: widget.child,
      ),
    );
  }
}

/// Moves a page's filter / search / secondary bar up with the shared rolling
/// header collapse progress in the same frame as the drag.
///
/// Only pages rendered beneath the Miuix overlay header move their bar; plain
/// Miuix without the overlay and MaterialDesign keep the bar in its static
/// position. The collapse controller is listened to directly (no setState), so
/// every drag step moves the bar by paint transform only.
class MiuixCollapsingHeaderBar extends StatelessWidget {
  const MiuixCollapsingHeaderBar({
    super.key,
    required this.child,
    this.height = 48.0,
  });

  final Widget child;

  /// Height of the floating bar itself (excluding the status/action inset).
  final double height;

  @override
  Widget build(BuildContext context) {
    final collapse = MiuixRollingHeaderScope.collapseOf(context);
    if (collapse == null || !isUnderMiuixOverlayHeader(context)) {
      return child;
    }
    final colors = miuix.MiuixTheme.maybeOf(context)?.colors;
    final topInset = MediaQuery.paddingOf(context).top;
    final overhang = MiuixGradientBarDefaults.overhang;
    final titleExtent = MiuixRollingHeaderDefaults.titleExtent;
    return AnimatedBuilder(
      animation: collapse.visuals,
      child: child,
      builder: (context, child) {
        final t = collapse.collapseProgress;
        final bounce = collapse.overscrollOffset;
        final offset = -titleExtent * t + bounce;
        // The whole stack is translated so the collapsed pill row keeps its
        // hit-test region outside the resting layout box. The backdrop is
        // compensated back to screen coordinates inside the same stack: it
        // starts at the pane's physical top edge and fades out below the
        // capsules, while the capsule child paints above it.
        final visualTop = topInset + offset;
        final backdropTop = -visualTop;
        final bandHeight = visualTop + height + overhang;
        return Transform.translate(
          offset: Offset(0, offset),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              if (colors != null && bandHeight > 0)
                Positioned(
                  top: backdropTop,
                  left: 0,
                  right: 0,
                  height: math.max(0.0, bandHeight),
                  child: IgnorePointer(
                    child: MiuixGradientBarBackdrop(
                      color: colors.surface,
                      progress: collapse.blurProgress,
                    ),
                  ),
                ),
              child!,
            ],
          ),
        );
      },
    );
  }
}

/// Marks a horizontal filter pager (Favorites / Explore / Categories) so
/// swiping between filter pages reveals the floating bottom capsule and, once
/// the pager reaches its first or last page, continuing the same drag hands
/// off to the adjacent main page.
class MiuixFilterPager extends StatelessWidget {
  const MiuixFilterPager({super.key, required this.child});

  final Widget child;

  static bool isInside(BuildContext? context) =>
      context?.getInheritedWidgetOfExactType<_MiuixFilterPagerScope>() != null;

  @override
  Widget build(BuildContext context) {
    return _MiuixFilterPagerScope(child: FilterPagerRegionMarker(child: child));
  }
}

class _MiuixFilterPagerScope extends InheritedWidget {
  const _MiuixFilterPagerScope({required super.child});

  @override
  bool updateShouldNotify(_MiuixFilterPagerScope oldWidget) => false;
}

/// Rebuilds when the collapsed header is ahead of the nearest vertical
/// scrollable's own offset.
///
/// A freshly created filter tab (Explore, Categories or a new favorite folder)
/// starts at scroll offset zero while the shared rolling header may already be
/// collapsed by a sibling tab. The difference between the collapsed title
/// distance and this scrollable's offset is the pending distance that keeps
/// the first item glued to the bottom of the capsule row instead of leaving a
/// gap below it. Subtracting [pending] from the page's top inset aligns the
/// content top with the capsule bottom while preserving the normal scroll
/// mapping (where physical scrolling already accounts for the collapse).
class MiuixHeaderPendingInset extends StatefulWidget {
  const MiuixHeaderPendingInset({super.key, required this.builder});

  /// Receives the pending top distance (0..[collapseDistance]).
  final Widget Function(BuildContext context, double pending) builder;

  @override
  State<MiuixHeaderPendingInset> createState() =>
      _MiuixHeaderPendingInsetState();
}

class _MiuixHeaderPendingInsetState extends State<MiuixHeaderPendingInset> {
  static const double _distance = MiuixRollingHeaderDefaults.collapseDistance;
  static const double _epsilon = 0.001;

  MiuixHeaderController? _collapse;
  ScrollPosition? _position;
  double _pending = 0.0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final collapse = MiuixRollingHeaderScope.collapseOf(context);
    final position = Scrollable.maybeOf(context)?.position;
    if (identical(collapse, _collapse) && identical(position, _position)) {
      return;
    }
    _collapse?.removeListener(_handleChange);
    _position?.removeListener(_handleChange);
    _collapse = collapse;
    _position = position;
    _collapse?.addListener(_handleChange);
    _position?.addListener(_handleChange);
    _pending = _resolvePending();
  }

  double _resolvePending() {
    final collapse = _collapse;
    if (collapse == null) return 0.0;
    final collapsed = collapse.value.clamp(0.0, 1.0).toDouble() * _distance;
    // A fully expanded header has no pending collapse; letting the top
    // overscroll bounce freely keeps its normal rubber-band feel.
    if (collapsed <= 0.0) return 0.0;
    final position = _position;
    // Keep the raw offset: a bouncing pull-down moves pixels negative while
    // the shared collapse shrinks by the same distance, so `collapsed - pixels`
    // stays at the full pending distance and the content remains glued to the
    // capsule bottom throughout the pull and its spring-back.
    // The physical pull-down (negative pixels) is shared with the header's
    // overscroll translation, so the leading inset only pays back positive
    // scrolling. Both the pills and the content then bounce together instead
    // of opening a gap below the capsule row.
    final pixels = position != null && position.hasPixels
        ? math.max(0.0, position.pixels)
        : 0.0;
    return (collapsed - pixels).clamp(0.0, _distance).toDouble();
  }

  void _handleChange() {
    if (!mounted) return;
    final next = _resolvePending();
    if ((next - _pending).abs() < _epsilon) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final value = _resolvePending();
        if ((value - _pending).abs() < _epsilon) return;
        setState(() => _pending = value);
      });
    } else {
      setState(() => _pending = next);
    }
  }

  @override
  void dispose() {
    _collapse?.removeListener(_handleChange);
    _position?.removeListener(_handleChange);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Recompute during build so a freshly attached scroll position always
    // contributes on the first frame, before its first notification arrives.
    _pending = _resolvePending();
    return widget.builder(context, _pending);
  }
}

class NaviPane extends StatefulWidget {
  const NaviPane({
    required this.paneItems,
    required this.paneActions,
    required this.pageBuilder,
    this.initialPage = 0,
    this.onPageChanged,
    required this.observer,
    required this.navigatorKey,
    this.miuixHeaderExtent,
    this.onTopPullSearch,
    this.suppressSearchAction = false,
    this.motion,
    super.key,
  });

  final List<PaneItemEntry> paneItems;

  final List<PaneActionEntry> paneActions;

  final Widget Function(int page) pageBuilder;

  final void Function(int index)? onPageChanged;

  final int initialPage;

  final NaviObserver observer;

  final GlobalKey<NavigatorState> navigatorKey;

  /// Reserved foreground height below the 56-pixel title row for the given
  /// page (the floating filter-pill row). A non-zero value tells the shared
  /// gradient band to stop above that row instead of letting its overhang or
  /// tint cover the interactive capsules.
  final double Function(int page)? miuixHeaderExtent;

  /// Opens global search when the current main tab is pulled down at its top
  /// edge. Supplied by the shell that owns the search route so the pane does
  /// not depend on page classes.
  ///
  /// The pull gesture morphs the toolbar's search button into a search field
  /// in place while the finger moves; this callback fires only on release when
  /// the gesture commits, so the pushed page owns the IME timing.
  final VoidCallback? onTopPullSearch;

  /// Hides the toolbar search action while the pushed search page owns the
  /// shared search surface. Used for both pull and tap entries so the closing
  /// capsule can land on an empty slot and the circular button reappears only
  /// after the route is fully dismissed.
  final bool suppressSearchAction;

  /// Motion coordinator shared with the shell that pushes the search page.
  ///
  /// When omitted the pane resolves an ancestor [MiuixMotionScope] and
  /// otherwise owns a local coordinator for the duration of its state.
  final MiuixMotionCoordinator? motion;

  @override
  State<NaviPane> createState() => NaviPaneState();

  static NaviPaneState of(BuildContext context) {
    return context.findAncestorStateOfType<NaviPaneState>()!;
  }
}

/// Drives the pane's in-header search expansion from the top-edge pull.
///
/// During the drag the search button morphs into a search field in place
/// (progress = distance / triggerDistance) so the motion follows the finger
/// without pushing a route — a push mid-drag would cancel the active pointer.
/// Only the release decides the outcome: commit opens the search page (whose
/// focus pipeline shows the keyboard after the route settles), otherwise the
/// preview springs back into the button.
class _PanePullSearchHost implements MiuixTopPullSearchHost {
  const _PanePullSearchHost({required this.state});

  final NaviPaneState state;

  /// Painted progress of a preview still owned by this pane (including a
  /// cancelled drag's spring-back). Zero when no preview is active.
  double get activeProgress {
    final adapter = state._topPullAdapter;
    final lease = adapter?.lease;
    if (lease == null || !lease.isActive) return 0.0;
    final snapshot = state._motion.stateOf(MiuixMotionChannel.globalSearch);
    if (snapshot.phase != MiuixMotionLeasePhase.dragging &&
        snapshot.phase != MiuixMotionLeasePhase.settling) {
      return 0.0;
    }
    return snapshot.visualProgress.clamp(0.0, 1.0).toDouble();
  }

  @override
  void onPullUpdate(double distance, double velocity) {
    if (!state.mounted) return;
    if (ModalRoute.of(state.context)?.isCurrent == false) return;
    state._updateTopPullPreview(distance, velocity);
  }

  @override
  void onPullEnd(double distance, double velocity) {
    if (!state.mounted) return;
    if (ModalRoute.of(state.context)?.isCurrent == false) return;
    state._finishTopPullPreview();
  }
}

typedef NaviItemTapListener = void Function(int);

class NaviPaneState extends State<NaviPane> with TickerProviderStateMixin {
  bool _canPop = true;

  /// Root-scoped motion coordinator (fallback owned locally when the host is
  /// pumped without a [MiuixMotionScope], for example bare widget tests).
  MiuixMotionCoordinator? _scopeMotion;
  MiuixMotionCoordinator? _ownedMotion;

  MiuixMotionCoordinator get _motion =>
      widget.motion ??
      _scopeMotion ??
      (_ownedMotion ??= MiuixMotionCoordinator(vsync: this));

  /// In-header search expansion preview owned by the `globalSearch` channel.
  ///
  /// 0 = the 42dp search button, 1 = the full-width search field. The drag
  /// writes the raw finger progress through the liquid glass motion adapter
  /// (coordinator → adapter → passive GlassMorphController mirror); a cancelled
  /// release springs back to zero and a committed release hands the painted
  /// value to the pushed search page (no reset to zero, so the surface
  /// continues from the frame the finger left).
  MiuixLiquidGlassMotionAdapter? _topPullAdapter;

  /// Lazily created adapter for the global search pull. It owns the lease on
  /// the coordinator's `globalSearch` channel and mirrors the painted value
  /// into a passive [GlassMorphController] for geometry/refraction queries.
  MiuixLiquidGlassMotionAdapter _ensureTopPullAdapter() {
    _ensureGlobalSearchListener();
    final existing = _topPullAdapter;
    if (existing != null) return existing;
    final adapter = MiuixLiquidGlassMotionAdapter(
      coordinator: _motion,
      channel: MiuixMotionChannel.globalSearch,
      owner: this,
      vsync: this,
    );
    _topPullAdapter = adapter;
    return adapter;
  }

  ValueListenable<MiuixMotionState>? _globalSearchListenable;

  void _ensureGlobalSearchListener() {
    final next = _motion.listenableOf(MiuixMotionChannel.globalSearch);
    if (identical(next, _globalSearchListenable)) return;
    _globalSearchListenable?.removeListener(_handleGlobalSearchState);
    _globalSearchListenable = next..addListener(_handleGlobalSearchState);
  }

  /// The pushed search page takes the transaction over with its own lease as
  /// soon as its first frame builds. Hide the frozen preview on the next
  /// frame (keeping it for the takeover frame itself), so the page transition
  /// never shows the old and new search surfaces at once.
  void _handleGlobalSearchState() {
    if (!mounted || _handoffPreviewHidden) return;
    final state = _motion.stateOf(MiuixMotionChannel.globalSearch);
    if (state.transactionId == null ||
        state.transactionId != _topPullTransactionId ||
        state.owner == null ||
        state.owner == this) {
      return;
    }
    // `MiuixMotionCoordinator` already defers notifications produced during
    // route build to the end of that frame. Re-scheduling another post-frame
    // callback here kept the frozen preview for two frames after the new
    // SearchPage owned the transaction, briefly painting both surfaces.
    setState(() => _handoffPreviewHidden = true);
  }

  /// Transaction painted by the preview. Kept until the transaction settles so
  /// the surface stays visible (frozen at the handed-off progress) while the
  /// search page slides in over it instead of snapping back to the circle.
  Object? _topPullTransactionId;

  /// True once the pushed search page has taken over the handoff surface.
  /// The frozen preview keeps painting on the takeover frame (the route has
  /// not laid out yet) and stops on the next frame, so the transition never
  /// shows two search surfaces/icons at once.
  bool _handoffPreviewHidden = false;

  bool _previewVisibleFor(MiuixMotionState state) {
    if (state.transactionId == null ||
        state.transactionId != _topPullTransactionId) {
      return false;
    }
    return switch (state.phase) {
      MiuixMotionLeasePhase.dragging ||
      MiuixMotionLeasePhase.settling ||
      MiuixMotionLeasePhase.handingOff => true,
      _ => false,
    };
  }

  /// Whether the in-header preview should paint this frame.
  bool _previewPaintedFor(MiuixMotionState state) {
    if (!_previewVisibleFor(state) || state.visualProgress <= 0.001) {
      return false;
    }
    if (state.owner != null && state.owner != this && _handoffPreviewHidden) {
      return false;
    }
    return true;
  }

  /// The dim/blur backdrop stays mounted while the handed-off SearchPage route
  /// expands over the shell, even after the preview search surface itself is
  /// replaced by the destination field. It unmounts as the route settles.
  bool _backdropPaintedFor(MiuixMotionState state) {
    if (state.transactionId == null ||
        state.transactionId != _topPullTransactionId ||
        state.visualProgress <= 0.001) {
      return false;
    }
    return switch (state.phase) {
      MiuixMotionLeasePhase.dragging ||
      MiuixMotionLeasePhase.settling ||
      MiuixMotionLeasePhase.handingOff => true,
      _ => false,
    };
  }

  /// Whether the toolbar's own search action must stay hidden because the
  /// pull preview or the pushed search page owns the single visible surface.
  bool _sourceSuppressedFor(MiuixMotionState state) {
    if (state.transactionId == null ||
        state.transactionId != _topPullTransactionId ||
        state.visualProgress <= 0.001) {
      return false;
    }
    return switch (state.phase) {
      MiuixMotionLeasePhase.dragging ||
      MiuixMotionLeasePhase.settling ||
      MiuixMotionLeasePhase.handingOff => true,
      _ => false,
    };
  }

  double get topPullPreviewProgress =>
      _motion.stateOf(MiuixMotionChannel.globalSearch).visualProgress;

  /// Whether a live top-pull gesture currently drives the preview.
  bool _topPullActive = false;

  double _topPullLastDistance = 0.0;

  double _topPullLastVelocity = 0.0;

  /// Geometry captured on the last build so a handoff token carries the real
  /// on-screen search button and expanded field rectangles without any
  /// per-frame layout lookup.
  Rect _searchButtonRect = Rect.zero;
  Rect _searchExpandedRect = Rect.zero;
  double _searchExpandedLeft = 0.0;
  double _searchExpandedRight = 0.0;
  double _lastTopBarWidth = 0.0;
  bool _topPullRectMeasuredInFrame = false;

  /// Anchor attached to the real search action so the drag captures its
  /// on-screen button bounds instead of assuming toolbar arithmetic.
  final GlobalKey _miuixSearchActionMeasureKey = GlobalKey(
    debugLabel: 'miuix-search-action-measure',
  );

  /// Measures the search action in pane coordinates. The pull preview is
  /// painted by a full-pane overlay, so both the preview and the handoff token
  /// must use the exact same coordinate space.
  void _refreshTopPullRects() {
    final paneBox = context.findRenderObject();
    final buttonBox = _miuixSearchActionMeasureKey.currentContext
        ?.findRenderObject();
    if (paneBox is RenderBox &&
        buttonBox is RenderBox &&
        paneBox.hasSize &&
        buttonBox.hasSize) {
      final topLeft = paneBox.globalToLocal(
        buttonBox.localToGlobal(Offset.zero),
      );
      final bottomRight = paneBox.globalToLocal(
        buttonBox.localToGlobal(buttonBox.size.bottomRight(Offset.zero)),
      );
      final measured = Rect.fromPoints(topLeft, bottomRight);
      if (measured.width > 0 && measured.height > 0) {
        _searchButtonRect = measured;
      }
    }
    if (_searchButtonRect.width > 0 &&
        _searchExpandedRight > _searchExpandedLeft) {
      _searchExpandedRect = Rect.fromLTRB(
        _searchExpandedLeft,
        _searchButtonRect.top,
        _searchExpandedRight,
        _searchButtonRect.top + _searchButtonRect.height,
      );
    }
  }

  /// Updates the resting button/expanded-field rectangles in pane coordinates.
  ///
  /// Called from [buildMiuixTop] while laying out the toolbar. It only writes
  /// cached geometry; it never calls setState, so the rolling header can keep
  /// animating without rebuilding the pane.
  void _syncTopPullPreviewMetrics({
    required double width,
    required EdgeInsets safe,
    required double barHeight,
    required List<PaneActionEntry> visible,
    required bool showOverflow,
  }) {
    final searchIndex = visible.indexWhere((a) => a.icon == Icons.search);
    if (searchIndex < 0) return;
    final actionCount = visible.length + (showOverflow ? 1 : 0);
    final clusterWidth = actionCount * 42.0 + (actionCount - 1) * 8.0;
    final clusterLeft = width - (16 + safe.right) - clusterWidth;
    final buttonLeft = clusterLeft + searchIndex * 50.0;
    final top = safe.top + (barHeight - 42.0) / 2;
    final expandedLeft = 16 + safe.left;
    final expandedRight = width - 16 - safe.right;
    if (width != _lastTopBarWidth) {
      // Rotation/window resize invalidates the measured button anchor; the
      // next pointer update re-measures the new layout.
      _lastTopBarWidth = width;
      _searchButtonRect = Rect.zero;
      _searchExpandedRect = Rect.zero;
    }
    if (_searchButtonRect.width <= 0) {
      _searchButtonRect = Rect.fromLTWH(buttonLeft, top, 42.0, 42.0);
    }
    _searchExpandedLeft = expandedLeft;
    _searchExpandedRight = expandedRight;
    _searchExpandedRect = Rect.fromLTRB(
      expandedLeft,
      _searchButtonRect.top,
      expandedRight,
      _searchButtonRect.top + _searchButtonRect.height,
    );
  }

  MiuixSearchPullGeometry _resolveTopPullGeometry(
    BuildContext context,
    double progress,
  ) {
    return MiuixSearchPullGeometry.resolve(
      progress: progress,
      sourceRect: _searchButtonRect,
      destinationRect: _searchExpandedRect,
      viewportHeight: MediaQuery.sizeOf(context).height,
    );
  }

  Rect? _globalizePaneRect(Rect local) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    return Rect.fromPoints(
      box.localToGlobal(local.topLeft),
      box.localToGlobal(local.bottomRight),
    );
  }

  /// Global bounds of the toolbar search action.
  ///
  /// Used by the shell when pushing SearchPage so its reveal transition can
  /// expand from (and collapse back into) the real search button on every tab.
  Rect? get searchButtonGlobalRect {
    if (_searchButtonRect.width <= 0) {
      _refreshTopPullRects();
    }
    if (_searchButtonRect.width <= 0) return null;
    return _globalizePaneRect(_searchButtonRect);
  }

  /// Converts a rect in pane coordinates (for example the pull preview field
  /// geometry) into root-screen coordinates for the route transition.
  Rect? globalizePaneRect(Rect local) => _globalizePaneRect(local);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scoped = widget.motion ?? MiuixMotionScope.maybeOf(context);
    if (!identical(scoped, _scopeMotion)) {
      _scopeMotion = scoped;
    }
    _ensureGlobalSearchListener();
  }

  void _updateTopPullPreview(double distance, double velocity) {
    if (!mounted) return;
    _handoffPreviewHidden = false;
    // Scroll notifications may contain both a ScrollUpdateNotification and
    // an OverscrollNotification for one pointer sample. Measuring GlobalKeys
    // twice forces two layout-to-global conversions in the same frame and
    // contributes to the dropped-frame spikes seen during a pull. Refresh at
    // most once per raster frame while retaining the real anchor geometry.
    // `currentFrameTimeStamp` is only valid inside a frame callback (pointer
    // events can arrive between frames), so gate on the post-frame boundary
    // instead of reading the frame clock outside a frame.
    if (!_topPullRectMeasuredInFrame) {
      _topPullRectMeasuredInFrame = true;
      _refreshTopPullRects();
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _topPullRectMeasuredInFrame = false;
      });
    }
    final adapter = _ensureTopPullAdapter();
    final viewportHeight = MediaQuery.sizeOf(context).height;
    final target = MiuixSearchPullGeometry.progressForDistance(
      distance,
      viewportHeight: viewportHeight,
    );
    // Convert the finger velocity through the derivative of the same
    // exponential damping. Because progress slows as the pull lengthens, the
    // release spring inherits the exact visual velocity instead of an
    // exaggerated constant-scale value.
    final progressVelocity =
        MiuixSearchPullGeometry.progressVelocityForDistance(
          distance,
          velocity,
          viewportHeight: viewportHeight,
        ).clamp(-6.0, 6.0).toDouble();
    adapter.setInteractiveValue(target, velocity: progressVelocity);
    final lease = adapter.lease;
    if (lease != null) {
      _topPullTransactionId = lease.transactionId;
    }
    _topPullActive = true;
    _topPullLastDistance = distance;
    _topPullLastVelocity = velocity;
  }

  /// Ends the live pull on pointer release (or the scroll-end fallback).
  ///
  /// Deferring to the pointer release instead of the scroll end notification
  /// keeps the commit immediate: bouncing scroll physics keeps reporting
  /// ballistic updates until the overscroll springs back, which would delay
  /// the search open by the whole rebound.
  void _finishTopPullPreview() {
    if (!mounted || !_topPullActive) return;
    _topPullActive = false;
    final adapter = _topPullAdapter;
    final lease = adapter?.lease;
    if (adapter == null || lease == null || !lease.isActive) return;
    final coordinator = _motion;
    final viewportHeight = MediaQuery.sizeOf(context).height;
    final distance = _topPullLastDistance;
    final velocity = _topPullLastVelocity;
    final progress = MiuixSearchPullGeometry.progressForDistance(
      distance,
      viewportHeight: viewportHeight,
    );
    // A downward release carries positive progress velocity, so the spring
    // briefly continues in the drag direction before rebounding to zero.
    // An upward reversal carries negative velocity and retracts immediately.
    final releaseVelocity = MiuixSearchPullGeometry.progressVelocityForDistance(
      distance,
      velocity,
      viewportHeight: viewportHeight,
    ).clamp(-6.0, 6.0).toDouble();
    final commit =
        widget.onTopPullSearch != null &&
        MiuixTopPullSearchDefaults.shouldCommit(
          distance: distance,
          velocity: velocity,
        );
    if (commit) {
      // Hand the painted preview to the pushed route instead of snapping the
      // preview to zero: the search page's Hero continues the same
      // transaction from this exact progress, so no frame flashes back to the
      // search circle.
      final geometry = MiuixSearchPullGeometry.resolve(
        progress: progress,
        sourceRect: _searchButtonRect,
        destinationRect: _searchExpandedRect,
        viewportHeight: viewportHeight,
      );
      final token = coordinator.handoff(
        lease,
        nextOwner: MiuixSharedTags.search,
        sourceRect: _searchButtonRect,
        destinationRect: _searchExpandedRect,
        configuration: geometry,
        surface: MiuixSearchHeroSurface(
          progress: progress,
          pullGeometry: geometry,
        ),
      );
      widget.onTopPullSearch!.call();
      // If the shell rejected the push (duplicate route, edit mode guard) no
      // destination took the transaction over: settle the frozen preview back
      // into the search button on the next frame.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final pending = coordinator.pendingHandoff(
          MiuixMotionChannel.globalSearch,
        );
        if (pending != null &&
            identical(pending.transactionId, token.transactionId)) {
          coordinator.abortHandoff(
            MiuixMotionChannel.globalSearch,
            velocityProgressPerSecond: releaseVelocity,
          );
        }
      });
    } else {
      // The adapter reuses the active lease and seeds the settle spring with
      // the release velocity, so a reversed pull continues from the painted
      // value instead of restarting.
      final future = adapter.settleToWithFuture(0.0, velocity: releaseVelocity);
      if (future == null) {
        adapter.detach();
      } else {
        future.whenCompleteOrCancel(adapter.detach);
      }
    }
  }

  late int _currentPage = widget.initialPage;

  int get currentPage => _currentPage;

  set currentPage(int value) {
    if (value == _currentPage) return;
    _currentPage = value;
    widget.onPageChanged?.call(value);
  }

  bool get _shouldReturnHome =>
      App.isMobile &&
      currentPage != 0 &&
      appdata.settings['returnToHomeOnBack'] == true;

  void Function()? mainViewUpdateHandler;

  /// Set by the active [_NaviMainView] so pages can mirror their own
  /// visibility logic (for example Explore's refresh FAB) onto the floating
  /// bottom capsule.
  void Function(bool visible, BuildContext? pageContext)?
  _mainViewBottomBarHandler;

  void setMiuixBottomBarVisible(bool visible, {BuildContext? pageContext}) {
    _mainViewBottomBarHandler?.call(visible, pageContext);
  }

  late AnimationController controller;

  final _naviItemTapListeners = <NaviItemTapListener>[];

  /// Per-page rolling-header progress (0 expanded, 1 collapsed).
  final Map<int, MiuixHeaderController> _miuixHeaderCollapse = {};

  /// Overflow entries contributed by each page (for example favorite folder
  /// actions). They are listed after the pane's own overflow actions in the
  /// shared More menu of that page.
  final Map<int, List<MenuEntry>> _miuixPageActionEntries = {};

  /// Bumped whenever a page replaces its contributed overflow entries so the
  /// header can re-evaluate whether the More button is needed.
  final ValueNotifier<int> _miuixPageActionRevision = ValueNotifier<int>(0);

  final GlobalKey _miuixMoreButtonKey = GlobalKey(
    debugLabel: 'miuixTopMoreButton',
  );

  /// Rolling-header progress of [page]. Each page owns its notifier so tab
  /// switches keep every tab's title where its own scroll offset left it.
  MiuixHeaderController miuixHeaderCollapseFor(int page) =>
      _miuixHeaderCollapse.putIfAbsent(page, () => MiuixHeaderController());

  /// Replaces the overflow entries [page] contributes to the shared More
  /// menu. Called by pages from `build`; the header rebuild is deferred when
  /// this happens during the build phase.
  void setMiuixPageActionEntries(int page, List<MenuEntry> entries) {
    _miuixPageActionEntries[page] = entries;
    final revision = _miuixPageActionRevision;
    void bump() {
      if (mounted) revision.value++;
    }

    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) => bump());
    } else {
      bump();
    }
  }

  /// Global bounds of the shared More button, or null when it is not on
  /// screen (for example in the legacy Material layout).
  Rect? miuixMoreButtonRect() {
    final renderObject = _miuixMoreButtonKey.currentContext?.findRenderObject();
    if (renderObject is! RenderBox ||
        !renderObject.attached ||
        !renderObject.hasSize) {
      return null;
    }
    return renderObject.localToGlobal(Offset.zero) & renderObject.size;
  }

  void addNaviItemTapListener(NaviItemTapListener listener) {
    _naviItemTapListeners.add(listener);
  }

  void removeNaviItemTapListener(NaviItemTapListener listener) {
    _naviItemTapListeners.remove(listener);
  }

  // Leave enough room for the icon and its short navigation label.
  static const _kBottomBarHeight = 64.0;

  static const _kFoldedSideBarWidth = 72.0;

  static const _kSideBarWidth = 224.0;

  static const _kTopBarHeight = 48.0;

  double get bottomBarHeight =>
      _kBottomBarHeight + MediaQuery.paddingOf(context).bottom;

  double get currentMiuixHeaderExtent =>
      math.max(0, widget.miuixHeaderExtent?.call(currentPage) ?? 0);

  /// The single primary action shown as a glass circle in the Miuix toolbar.
  List<PaneActionEntry> get miuixToolbarActions {
    final visible = <PaneActionEntry>[];
    for (final action in widget.paneActions) {
      if (!action.miuixOverflow && visible.isEmpty) visible.add(action);
    }
    return visible;
  }

  /// Secondary actions collected into the glass overflow menu.
  List<PaneActionEntry> get miuixOverflowActions {
    final overflow = <PaneActionEntry>[];
    var hasVisible = false;
    for (final action in widget.paneActions) {
      if (!action.miuixOverflow && !hasVisible) {
        hasVisible = true;
      } else {
        overflow.add(action);
      }
    }
    return overflow;
  }

  Future<void> showMiuixPaneActions() async {
    final overflow = miuixOverflowActions;
    final pageEntries =
        _miuixPageActionEntries[currentPage] ?? const <MenuEntry>[];
    if (overflow.isEmpty && pageEntries.isEmpty) return;
    final handlers = <VoidCallback>[
      for (final action in overflow)
        if (action.enabled) action.onTap else () {},
      for (final entry in pageEntries) entry.onClick,
    ];
    final selected = await showAppGlassMenu<int>(
      context: context,
      alignment: Alignment.topRight,
      anchorOffset: const Offset(0, 44),
      anchorRect: miuixMoreButtonRect(),
      anchorContext: _miuixMoreButtonKey.currentContext,
      semanticLabel: "More".tl,
      items: [
        for (var i = 0; i < overflow.length; i++)
          AppGlassMenuItem(
            value: i,
            label: overflow[i].label,
            icon: overflow[i].icon,
            enabled: overflow[i].enabled,
            instantDismiss: overflow[i].miuixInstantDismiss,
          ),
        for (var i = 0; i < pageEntries.length; i++)
          AppGlassMenuItem(
            value: overflow.length + i,
            label: pageEntries[i].text,
            icon: pageEntries[i].icon,
            foregroundColor: pageEntries[i].color,
            selected: pageEntries[i].isSelected,
            enabled: true,
          ),
      ],
    );
    if (selected == null || selected < 0 || selected >= handlers.length) {
      return;
    }
    handlers[selected]();
  }

  void onNavigatorStateChange() {
    onRebuild(context);
  }

  void triggerTopPullSearch() {
    if (!mounted) return;
    if (ModalRoute.of(context)?.isCurrent == false) return;
    widget.onTopPullSearch?.call();
  }

  /// Drag-following bridge for the top-edge pull that opens search.
  ///
  /// A tap on the search action keeps the legacy [triggerTopPullSearch] path;
  /// this host only receives the live top-pull gesture.
  late final MiuixTopPullSearchHost topPullSearchHost = _PanePullSearchHost(
    state: this,
  );

  void updatePage(int index) {
    for (var listener in _naviItemTapListeners) {
      listener(index);
    }
    if (widget.observer.routes.length > 1) {
      widget.navigatorKey.currentState!.popUntil((route) => route.isFirst);
    }
    if (currentPage == index) {
      return;
    }
    setState(() {
      currentPage = index;
    });
    mainViewUpdateHandler?.call();
  }

  @override
  void initState() {
    controller = AnimationController(
      duration: const Duration(milliseconds: 250),
      lowerBound: 0,
      upperBound: 3,
      vsync: this,
    );
    widget.observer.addListener(onNavigatorStateChange);
    super.initState();
  }

  @override
  void dispose() {
    _globalSearchListenable?.removeListener(_handleGlobalSearchState);
    _globalSearchListenable = null;
    _topPullAdapter?.dispose();
    _topPullAdapter = null;
    _ownedMotion?.dispose();
    _ownedMotion = null;
    controller.dispose();
    for (final notifier in _miuixHeaderCollapse.values) {
      notifier.dispose();
    }
    _miuixPageActionRevision.dispose();
    widget.observer.removeListener(onNavigatorStateChange);
    super.dispose();
  }

  double targetFormContext(BuildContext context) {
    var width = MediaQuery.sizeOf(context).width;
    double target = 0;
    if (width > changePoint) {
      target = 2;
    }
    if (width > changePoint2) {
      target = 3;
    }
    return target;
  }

  double? animationTarget;

  int _railCachedForm = -1;
  Widget? _railCachedMainView;

  void onRebuild(BuildContext context) {
    double target = targetFormContext(context);
    if (controller.value != target || animationTarget != target) {
      if (controller.isAnimating) {
        if (animationTarget == target) {
          return;
        } else {
          controller.stop();
        }
      }
      final forward = target > controller.value;
      controller.animateTo(
        target,
        duration: forward
            ? MiuixMotion.sideSheetOpen
            : MiuixMotion.sideSheetClose,
        curve: forward ? MiuixMotion.emphasised : MiuixMotion.exit,
      );
      animationTarget = target;
    }
  }

  @override
  Widget build(BuildContext context) {
    onRebuild(context);
    // A parent rebuild (page change, theme, settings) invalidates the cached
    // main view; rail ticks below reuse it until the layout form crosses 2.
    _railCachedForm = -1;
    _railCachedMainView = null;
    // Aspect-scoped reads: the shell must not rebuild on every keyboard
    // inset frame (#107), so avoid a full MediaQuery.of subscription here.
    // Keep Android portrait content full width beside back-gesture regions.
    final sideInsets =
        (App.isIOS ||
            (App.isAndroid &&
                MediaQuery.orientationOf(context) == Orientation.landscape))
        ? EdgeInsets.only(
            left: math.max(
              MediaQuery.viewPaddingOf(context).left,
              MediaQuery.systemGestureInsetsOf(context).left,
            ),
            right: math.max(
              MediaQuery.viewPaddingOf(context).right,
              MediaQuery.systemGestureInsetsOf(context).right,
            ),
          )
        : EdgeInsets.zero;
    return _NaviPopScope(
      action: () async {
        if (!await Navigator.of(context).maybePop() && mounted) {
          await SystemNavigator.pop();
        }
      },
      popGesture: App.isIOS && context.width >= changePoint,
      child: AnimatedBuilder(
        animation: controller,
        builder: (context, child) {
          final value = controller.value;
          final layoutForm = value < 2.0 ? 0 : 1;
          if (_railCachedForm != layoutForm || _railCachedMainView == null) {
            _railCachedForm = layoutForm;
            _railCachedMainView = buildMainView();
          }
          Widget content = Stack(
            children: [
              Positioned(
                left: _kFoldedSideBarWidth * ((value - 2.0).clamp(-1.0, 0.0)),
                top: 0,
                bottom: 0,
                child: buildLeft(),
              ),
              Positioned.fill(
                left:
                    _kFoldedSideBarWidth * ((value - 1).clamp(0, 1)) +
                    (_kSideBarWidth - _kFoldedSideBarWidth) *
                        ((value - 2).clamp(0, 1)),
                child: _railCachedMainView!,
              ),
            ],
          );
          if (sideInsets != EdgeInsets.zero) {
            final paneContent = content;
            content = Padding(
              padding: sideInsets,
              // Keep keyboard-inset subscriptions outside the shell builder.
              child: Builder(
                builder: (context) => MediaQuery.removeViewPadding(
                  context: context,
                  removeLeft: true,
                  removeRight: true,
                  child: paneContent,
                ),
              ),
            );
          }
          return content;
        },
      ),
    );
  }

  Widget buildMainView() {
    return HeroControllerScope(
      controller: MaterialApp.createMaterialHeroController(),
      child: ListenableBuilder(
        listenable: appdata.settings,
        builder: (context, child) => PopScope<Object?>(
          canPop: _canPop && !_shouldReturnHome,
          onPopInvokedWithResult: (didPop, result) async {
            if (didPop) return;
            final handled = await widget.navigatorKey.currentState?.maybePop(
              result,
            );
            if (handled == false && mounted && _shouldReturnHome) {
              updatePage(0);
            }
          },
          child: child!,
        ),
        child: NotificationListener<NavigationNotification>(
          onNotification: (NavigationNotification notification) {
            final bool nextCanPop = !notification.canHandlePop;
            if (nextCanPop != _canPop) {
              setState(() {
                _canPop = nextCanPop;
              });
            }
            // The outer route reports whether the nested page or tab handles Back.
            return true;
          },
          child: Navigator(
            observers: [widget.observer],
            key: widget.navigatorKey,
            onGenerateRoute: (settings) => AppPageRoute(
              preventRebuild: false,
              builder: (context) {
                return _NaviMainView(state: this);
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget buildMainViewContent() => buildMainViewContentFor(currentPage);

  Widget buildMainViewContentFor(int page) => widget.pageBuilder(page);

  Widget buildTop() {
    return Material(
      child: Container(
        padding: const EdgeInsets.only(left: 16, right: 16),
        height: _kTopBarHeight,
        width: double.infinity,
        child: Row(
          children: [
            Text(
              widget.paneItems[currentPage].label,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const Spacer(),
            for (var action in widget.paneActions)
              Tooltip(
                message: action.label,
                child: IconButton(
                  icon: Icon(action.icon),
                  onPressed: action.onTap,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget buildBottom() {
    return Material(
      textStyle: Theme.of(context).textTheme.labelSmall,
      elevation: 0,
      child: Container(
        height: _kBottomBarHeight,
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
              width: 1,
            ),
          ),
        ),
        child: Row(
          children: List<Widget>.generate(widget.paneItems.length, (index) {
            return Expanded(
              child: _SingleBottomNaviWidget(
                enabled: currentPage == index,
                entry: widget.paneItems[index],
                onTap: () {
                  updatePage(index);
                },
                key: ValueKey(index),
              ),
            );
          }),
        ),
      ),
    );
  }

  /// Miuix top bar foreground: the action row and the rolling page title.
  ///
  /// Only the clear foreground is built here. The blurred, tinted gradient
  /// band is painted behind it by [MiuixGradientTopBar] so the page can scroll
  /// underneath instead of being pushed below an opaque strip.
  ///
  /// The title band sits below the action row. At rest the title is large and
  /// left-aligned; as the page scrolls it shrinks and travels to the centre of
  /// the action row, between the action buttons (see
  /// [MiuixRollingHeaderDefaults]). The title is measured once per build and
  /// moved by a [Transform] on the collapse progress only, so scrolling never
  /// rebuilds the page or re-measures text.
  Widget buildMiuixTop() {
    const barHeight = MiuixGradientBarDefaults.barHeight;
    const titleExtent = MiuixRollingHeaderDefaults.titleExtent;
    final theme = miuix.MiuixTheme.of(context);
    final colors = theme.colors;
    final safe = MediaQuery.paddingOf(context);
    final label = widget.paneItems[currentPage].label;
    final collapse = miuixHeaderCollapseFor(currentPage);
    final visible = miuixToolbarActions;
    final hasOverflow = miuixOverflowActions.isNotEmpty;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final maxTitleWidth = math.max(
          0.0,
          width - safe.left - safe.right - 48,
        );
        // Page titles stay inside the fixed 56px band even when the system
        // font scale is large. Without a ceiling the title would push into the
        // action row above and be clipped by the header's bottom edge.
        final systemTextScaler = MediaQuery.textScalerOf(context);
        final titleTextScaler = TextScaler.linear(
          math.min(
            systemTextScaler.scale(MiuixRollingHeaderDefaults.titleFontSize) /
                MiuixRollingHeaderDefaults.titleFontSize,
            1.3,
          ),
        );
        // `MiuixText` resolves to a `Text` whose style is merged on top of the
        // ambient `DefaultTextStyle` (Material's body style adds letter
        // spacing and a font family). Measure with that same effective style;
        // otherwise the real string is wider than the measured width and is
        // silently ellipsized inside the tight title box.
        final measureStyle = DefaultTextStyle.of(context).style.merge(
          theme.textStyles.main.copyWith(
            color: colors.onSurface,
            fontSize: MiuixRollingHeaderDefaults.titleFontSize,
            fontWeight: miuix.adjustFontWeight(
              FontWeight.w600,
              theme.fontWeightAdjustment,
            ),
            height: 1.15,
          ),
        );
        final painter = TextPainter(
          text: TextSpan(text: label, style: measureStyle),
          maxLines: 1,
          ellipsis: '…',
          textDirection: Directionality.of(context),
          textScaler: titleTextScaler,
          locale: Localizations.maybeLocaleOf(context),
        )..layout(maxWidth: maxTitleWidth);
        final titleSize = painter.size;
        // Expanded: left-aligned in the title band below the action row.
        final expandedCenter = Offset(
          24 + safe.left + titleSize.width / 2,
          barHeight + titleExtent / 2,
        );
        // Collapsed: centred in the action row, between the action buttons.
        final collapsedCenter = Offset(width / 2, barHeight / 2);
        final collapsedFontScale =
            MiuixRollingHeaderDefaults.collapsedTitleFontSize /
            MiuixRollingHeaderDefaults.titleFontSize;

        return SizedBox(
          height: barHeight + titleExtent,
          width: double.infinity,
          child: AnimatedBuilder(
            animation: Listenable.merge([
              collapse.visuals,
              _miuixPageActionRevision,
            ]),
            builder: (context, _) {
              final t = collapse.value.clamp(0.0, 1.0).toDouble();
              final overscroll = collapse.overscrollOffset;
              final center =
                  Offset.lerp(expandedCenter, collapsedCenter, t)! +
                  Offset(0, overscroll);
              // Pages publish their overflow entries during their own build,
              // after this header was first built, so the overflow button is
              // decided here where the revision notifier can reveal it.
              final showOverflow =
                  hasOverflow ||
                  (_miuixPageActionEntries[currentPage]?.isNotEmpty ?? false);
              _syncTopPullPreviewMetrics(
                width: width,
                safe: safe,
                barHeight: barHeight,
                visible: visible,
                showOverflow: showOverflow,
              );
              // A long label at a large text scale must not run underneath the
              // search/more buttons when it collapses into their row. Shrink
              // it further if the gap between the two button clusters is too
              // narrow for the normal collapsed title size.
              final actionCount = visible.length + (showOverflow ? 1 : 0);
              final actionClusterWidth = actionCount == 0
                  ? 0.0
                  : actionCount * 42 + (actionCount - 1) * 8;
              final reservedRight = 16 + safe.right + actionClusterWidth;
              final collapsedWidthLimit = math.max(
                0.0,
                width - 2 * (reservedRight + 8),
              );
              final collapsedScale = titleSize.width <= 0
                  ? collapsedFontScale
                  : math.min(
                      collapsedFontScale,
                      collapsedWidthLimit / titleSize.width,
                    );
              final scale = 1 - (1 - collapsedScale) * t;
              return Stack(
                children: [
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: barHeight,
                    child: Padding(
                      padding: EdgeInsets.only(
                        left: 16 + safe.left,
                        right: 16 + safe.right,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          for (
                            var i = 0;
                            i < visible.length + (showOverflow ? 1 : 0);
                            i++
                          ) ...[
                            if (i > 0) const SizedBox(width: 8),
                            if (i < visible.length)
                              _buildMiuixTopActionButton(visible[i])
                            else
                              KeyedSubtree(
                                key: _miuixMoreButtonKey,
                                child: AppGlassCircleButton(
                                  key: const ValueKey('miuix_top_more_button'),
                                  icon: Icons.more_horiz_rounded,
                                  tooltip: "More".tl,
                                  size: 42,
                                  iconSize: 22,
                                  onPressed: showMiuixPaneActions,
                                ),
                              ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    top: 0,
                    // Taps and scroll drags on the title fall through to the
                    // page below the overlay; the action buttons stay
                    // interactive.
                    child: IgnorePointer(
                      // The title is laid out at its natural width and moved
                      // only by paint transforms: its centre is pinned to
                      // [center] and its scale never changes the layout size.
                      // It therefore never depends on a separately measured
                      // box matching the rendered text width.
                      child: Transform.translate(
                        offset: center,
                        child: FractionalTranslation(
                          translation: const Offset(-0.5, -0.5),
                          child: RepaintBoundary(
                            child: Transform.scale(
                              scale: scale,
                              alignment: Alignment.center,
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: maxTitleWidth,
                                ),
                                child: MediaQuery(
                                  data: MediaQuery.of(
                                    context,
                                  ).copyWith(textScaler: titleTextScaler),
                                  child: miuix.MiuixText(
                                    label,
                                    color: colors.onSurface,
                                    fontSize: MiuixRollingHeaderDefaults
                                        .titleFontSize,
                                    fontWeight: FontWeight.w600,
                                    height: 1.15,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    softWrap: false,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }

  /// Full-pane backdrop for the live top-edge pull.
  ///
  /// This is intentionally a plain [BackdropFilter], not a glass widget: the
  /// page beneath the preview gradually blurs while the search surface stays
  /// the single refractive control above it. It mounts only while the preview
  /// has painted progress, so the resting four-tab shell pays no extra blur.
  Widget buildTopPullBackdrop() {
    final coordinator = _motion;
    return IgnorePointer(
      child: ValueListenableBuilder<MiuixMotionState>(
        valueListenable: coordinator.listenableOf(
          MiuixMotionChannel.globalSearch,
        ),
        builder: (context, state, _) {
          if (!_backdropPaintedFor(state)) return const SizedBox.shrink();
          final p = state.visualProgress.clamp(0.0, 1.0).toDouble();
          if (p <= 0.001) return const SizedBox.shrink();
          final reduceEffects =
              GlassAccessibilityData.of(context).reduceTransparency ||
              MediaQuery.highContrastOf(context);
          final blur = reduceEffects ? 0.0 : _kTopPullSearchBlurSigma * p;
          final barrier =
              (Theme.of(context).brightness == Brightness.dark
                      ? Colors.black
                      : Colors.white)
                  .withValues(alpha: 0.26 * p);
          return Stack(
            key: const ValueKey('miuix_top_pull_search_backdrop'),
            fit: StackFit.expand,
            children: [
              if (blur > 0.05)
                BackdropFilter(
                  filter: ui.ImageFilter.blur(
                    sigmaX: blur,
                    sigmaY: blur,
                    tileMode: ui.TileMode.mirror,
                  ),
                  child: const SizedBox.expand(),
                ),
              if (barrier.a > 0.001) ColoredBox(color: barrier),
            ],
          );
        },
      ),
    );
  }

  /// Pull-to-search preview painted in pane coordinates above the dimmed
  /// backdrop: the morphing search surface plus solid source/history content.
  ///
  /// The progress comes from the shared `globalSearch` coordinator, so the
  /// same value drives the pull preview, a cancelled spring and the route
  /// handoff. Content is passed as the cached child of the listenable builder
  /// and only transformed/faded per frame.
  Widget buildTopPullPreview() {
    final coordinator = _motion;
    return IgnorePointer(
      child: ValueListenableBuilder<MiuixMotionState>(
        valueListenable: coordinator.listenableOf(
          MiuixMotionChannel.globalSearch,
        ),
        child: const _TopPullSearchPreviewContent(),
        builder: (context, state, contentChild) {
          if (!_previewPaintedFor(state)) {
            return const SizedBox.shrink();
          }
          final p = state.visualProgress.clamp(0.0, 1.0).toDouble();
          final geometry = _resolveTopPullGeometry(context, p);
          if (geometry.searchWidth <= 0 ||
              geometry.searchHeight <= 0 ||
              geometry.searchTop.isNaN ||
              geometry.searchTop.isInfinite) {
            return const SizedBox.shrink();
          }
          final safe = MediaQuery.paddingOf(context);
          final contentTop =
              geometry.searchTop +
              geometry.searchHeight +
              12.0 +
              geometry.contentOffset;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: geometry.searchLeft,
                top: geometry.searchTop,
                width: geometry.searchWidth,
                height: geometry.searchHeight,
                child: MiuixSearchHeroSurface(
                  key: const ValueKey('miuix_top_pull_search_preview'),
                  progress: p,
                  pullGeometry: geometry,
                ),
              ),
              if (geometry.contentOpacity > 0.001)
                Positioned(
                  left: 16.0 + safe.left,
                  right: 16.0 + safe.right,
                  top: contentTop,
                  child: Opacity(
                    opacity: geometry.contentOpacity.clamp(0.0, 1.0),
                    child: contentChild!,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildMiuixTopActionButton(PaneActionEntry action) {
    if (action.icon == Icons.search) {
      // The search action renders the shared hero surface so the circle, the
      // pull preview, the flight shuttle and the pushed field are one visual
      // object at every stage of the morph. While the preview or the pushed
      // page owns that surface, the toolbar slot renders a same-sized empty
      // placeholder instead so two search buttons are never visible at once.
      final searchAction = MiuixSharedHero(
        tag: MiuixSharedTags.search,
        borderRadius: MiuixSearchHeroSurface.radiusDefault,
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
        surfaceBuilder: (context, progress) =>
            MiuixSearchHeroSurface(progress: progress),
        child: MiuixSearchHeroSurface(
          key: const ValueKey('miuix_top_search_button'),
          progress: 0.0,
          width: MiuixSearchHeroSurface.heightDefault,
          onTap: action.onTap,
          tooltip: action.label,
        ),
      );
      return ValueListenableBuilder<MiuixMotionState>(
        valueListenable: _motion.listenableOf(MiuixMotionChannel.globalSearch),
        child: SizedBox(
          key: _miuixSearchActionMeasureKey,
          width: MiuixSearchHeroSurface.heightDefault,
          height: MiuixSearchHeroSurface.heightDefault,
          child: searchAction,
        ),
        builder: (context, state, child) {
          if (widget.suppressSearchAction || _sourceSuppressedFor(state)) {
            return const SizedBox(
              key: ValueKey('miuix_top_search_button_placeholder'),
              width: MiuixSearchHeroSurface.heightDefault,
              height: MiuixSearchHeroSurface.heightDefault,
            );
          }
          return child!;
        },
      );
    }
    return AppGlassCircleButton(
      key: const ValueKey('miuix_top_primary_button'),
      icon: action.icon,
      tooltip: action.label,
      size: 42,
      iconSize: 21,
      onPressed: action.onTap,
    );
  }

  /// Floating liquid-glass capsule. The caller positions it over the page and
  /// places a lightweight real-time blur behind it.
  ///
  /// The capsule intentionally does not take a [miuix.MiuixBackdrop]: that
  /// path captures the whole page with `toImageSync` on every frame, which is
  /// what made scrolling stutter. At a lower [alpha] the Miuix panel lets the
  /// live blur behind it show through while keeping labels readable.
  Widget buildMiuixBottom() {
    final colors = miuix.MiuixTheme.of(context).colors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final materialColors = context.colorScheme;
    if (isLiquidGlassStyle) {
      // The package tab bar owns the single glass layer for this mode; the
      // caller must not wrap it in another `MiuixLiquidGlassSurface`/
      // `AdaptiveGlass`. `liquidGlassControlQuality` keeps the requested tier
      // within the app's standard/minimal range, and the adaptive scope from
      // `LiquidGlassBootstrap.wrap` remains the runtime ceiling.
      //
      // Key the inactive icon only: GlassTabBar renders a selected overlay
      // beside the unselected row, and a second keyed icon would duplicate the
      // stable identifier in the tree.
      return KeyedSubtree(
        key: const ValueKey('miuix-bottom-navigation-bar'),
        child: GlassTabBar.bottom(
          key: const ValueKey('miuix-nav-capsule-blur'),
          tabs: [
            for (var i = 0; i < widget.paneItems.length; i++)
              GlassTab(
                icon: Icon(
                  widget.paneItems[i].icon,
                  key: ValueKey('miuix-nav-item-icon-$i'),
                ),
                activeIcon: Icon(widget.paneItems[i].activeIcon),
                label: widget.paneItems[i].label,
              ),
          ],
          selectedIndex: currentPage,
          onTabSelected: updatePage,
          quality: liquidGlassControlQuality(context),
          barHeight: 64,
          horizontalPadding: 0,
          verticalPadding: 0,
          barBorderRadius: _kMiuixCapsuleCornerRadius,
          iconSize: 22,
          labelFontSize: 11,
          selectedIconColor: materialColors.primary,
          unselectedIconColor: materialColors.onSurfaceVariant,
          selectedLabelColor: materialColors.primary,
          unselectedLabelColor: materialColors.onSurface,
          indicatorColor: materialColors.primary.withValues(alpha: 0.16),
        ),
      );
    }
    return miuix.MiuixGlassNavigationBar(
      key: const ValueKey('miuix-bottom-navigation-bar'),
      height: 64,
      selectedIndex: currentPage,
      onSelect: updatePage,
      alpha: 0.62,
      shape: const miuix.MiuixGlassShape(cornerRadius: 999),
      material: miuix.MiuixGlassMaterials.puredThinGlass(dark),
      stroke: miuix.MiuixGlassStrokes.forTheme(dark),
      showStroke: true,
      shadow: miuix.MiuixGlassShadows.floating,
      selectedColor: materialColors.onPrimaryContainer,
      unselectedColor: colors.onSurface,
      indicatorColor: materialColors.primaryContainer,
      indicatorPressedColor: materialColors.primaryContainer.withValues(
        alpha: 0.82,
      ),
      items: [
        for (var i = 0; i < widget.paneItems.length; i++)
          miuix.MiuixGlassNavigationItem(
            icon: KeyedSubtree(
              key: ValueKey('miuix-nav-item-icon-$i'),
              child: Icon(
                i == currentPage
                    ? widget.paneItems[i].activeIcon
                    : widget.paneItems[i].icon,
                size: 24,
              ),
            ),
            label: i == currentPage ? widget.paneItems[i].label : null,
            contentDescription: widget.paneItems[i].label,
          ),
      ],
    );
  }

  Widget buildAppLogo({double size = 32}) {
    return ClipOval(
      child: Image.asset(
        LauncherIconService.current.inAppLogoAsset,
        width: size,
        height: size,
        fit: BoxFit.cover,
      ),
    );
  }

  Widget buildLeft() {
    final value = controller.value;
    const paddingHorizontal = 12.0;
    final miuixColors = miuix.MiuixTheme.of(context).colors;
    // 0 = folded icon rail, 1 = fully expanded rail. Mirrors the width formula
    // below so the glass surface and the layout animation share one progress.
    final railProgress = ((value - 2.0).clamp(0.0, 1.0)).toDouble();
    final logoLabelOpacity = MiuixSideRailMetrics.labelOpacityFor(railProgress);
    final logoLabelOffset = MiuixSideRailMetrics.labelOffsetFor(railProgress);
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: paddingHorizontal),
      child: Column(
        children: [
          // Align the logo block with the main view's search bar: mirror the
          // search bar's top margin (8) and height (mobile 52 / desktop 46)
          // so the logo's vertical center lines up with the search box across
          // the divider. Keep these in sync with `_SearchBar` in home_page.dart.
          const SizedBox(height: 8),
          SizedBox(height: MediaQuery.paddingOf(context).top),
          SizedBox(
            height: App.isMobile ? 52 : 46,
            child: miuix.MiuixPressable(
              onPressed: () => updatePage(0),
              borderRadius: BorderRadius.circular(16),
              overlayColor: miuixColors.primary,
              feedbackType: miuix.MiuixPressFeedbackType.sink,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: (isMiuixStyle ? logoLabelOpacity > 0 : value == 3)
                    ? Row(
                        children: [
                          buildAppLogo(),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Opacity(
                              opacity: isMiuixStyle ? logoLabelOpacity : 1.0,
                              child: Transform.translate(
                                offset: Offset(
                                  isMiuixStyle ? logoLabelOffset : 0.0,
                                  0,
                                ),
                                child: miuix.MiuixText(
                                  'VeneraMi',
                                  color: miuixColors.onSurface,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                  maxLines: 1,
                                  softWrap: false,
                                  overflow: TextOverflow.clip,
                                ),
                              ),
                            ),
                          ),
                        ],
                      )
                    : Center(child: buildAppLogo()),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(child: buildLeftScrollable(value)),
        ],
      ),
    );

    // On narrow layouts (`value <= 1`) the rail is parked completely offscreen
    // (`left <= -72`): keep the cheap flat surface there so a hidden rail never
    // pays for a backdrop blur or a glass shader.
    if (isLiquidGlassStyle && value > 1.0) {
      // Liquid Glass sidebar: the rail is one package surface whose shape
      // and glass strength follow `railProgress`; the solid fallback keeps the
      // flat surface look when the quality policy degrades or Reduce
      // Transparency is on.
      final flatSurface = Container(
        width: MiuixSideRailMetrics.widthFor(railProgress),
        height: double.infinity,
        decoration: BoxDecoration(
          color: miuixColors.surface,
          border: Border(
            right: BorderSide(
              color: miuixColors.dividerLine.withValues(alpha: 0.7),
              width: 1.0,
            ),
          ),
        ),
        child: content,
      );
      return Material(
        color: Colors.transparent,
        child: MiuixLiquidSideRail(
          key: const ValueKey('miuix-liquid-side-rail'),
          progress: railProgress,
          solidFallback: (context) => flatSurface,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(
                right: BorderSide(
                  color: miuixColors.dividerLine.withValues(alpha: 0.7),
                  width: 1.0,
                ),
              ),
            ),
            child: content,
          ),
        ),
      );
    }

    return Material(
      color: Colors.transparent,
      child: Container(
        width:
            _kFoldedSideBarWidth +
            (_kSideBarWidth - _kFoldedSideBarWidth) * ((value - 2).clamp(0, 1)),
        height: double.infinity,
        decoration: BoxDecoration(
          color: isMiuixStyle ? miuixColors.surface : null,
          border: Border(
            right: BorderSide(
              color: isMiuixStyle
                  ? miuixColors.dividerLine.withValues(alpha: 0.7)
                  : Theme.of(context).colorScheme.outlineVariant,
              width: 1.0,
            ),
          ),
        ),
        child: content,
      ),
    );
  }

  /// Builds the scrollable body of the side bar (nav items + actions).
  ///
  /// Uses the "scroll only when overflowing" pattern: the content fills the
  /// available height (keeping the actions pinned to the bottom via [Spacer])
  /// when there is room, but becomes scrollable in constrained heights such as
  /// landscape on phones, where it would otherwise overflow and be unreachable.
  Widget buildLeftScrollable(double value) {
    final railProgress = ((value - 2.0).clamp(0.0, 1.0)).toDouble();
    return LayoutBuilder(
      builder: (context, constraints) {
        final navItems = List<Widget>.generate(
          widget.paneItems.length,
          (index) => _SideNaviWidget(
            enabled: currentPage == index,
            entry: widget.paneItems[index],
            showTitle: value == 3,
            railProgress: railProgress,
            miuixStyle: isMiuixStyle,
            onTap: () {
              updatePage(index);
            },
            key: ValueKey(index),
          ),
        );
        final actions = List<Widget>.generate(
          widget.paneActions.length,
          (index) => _PaneActionWidget(
            entry: widget.paneActions[index],
            showTitle: value == 3,
            railProgress: railProgress,
            miuixStyle: isMiuixStyle,
            key: ValueKey(index + widget.paneItems.length),
          ),
        );
        final body = isMiuixStyle
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildSidebarGroup(navItems),
                  const Spacer(),
                  if (actions.isNotEmpty) _buildSidebarGroup(actions),
                  const SizedBox(height: 16),
                ],
              )
            : Column(
                children: [
                  ...navItems,
                  const Spacer(),
                  ...actions,
                  const SizedBox(height: 16),
                ],
              );
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: IntrinsicHeight(child: body),
          ),
        );
      },
    );
  }

  /// One rounded HyperOS-style group for sidebar destinations or actions.
  Widget _buildSidebarGroup(List<Widget> children) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Column(children: children),
      ),
    );
  }
}

class _SideNaviWidget extends StatefulWidget {
  const _SideNaviWidget({
    required this.enabled,
    required this.entry,
    required this.onTap,
    required this.showTitle,
    this.railProgress = 0.0,
    required this.miuixStyle,
    super.key,
  });

  final bool enabled;

  final PaneItemEntry entry;

  final VoidCallback onTap;

  /// Legacy (non-Miuix) label visibility.
  final bool showTitle;

  /// Liquid side rail progress (0 folded .. 1 expanded). In Miuix style the
  /// label fades and slides in with this value instead of popping at `value == 3`.
  final double railProgress;

  final bool miuixStyle;

  @override
  State<_SideNaviWidget> createState() => _SideNaviWidgetState();
}

class _SideNaviWidgetState extends State<_SideNaviWidget> {
  @override
  Widget build(BuildContext context) {
    final selected = widget.enabled;
    if (!widget.miuixStyle) {
      final colorScheme = Theme.of(context).colorScheme;
      final icon = Icon(selected ? widget.entry.activeIcon : widget.entry.icon);
      return InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          height: 38,
          decoration: BoxDecoration(
            color: selected ? colorScheme.primaryContainer : null,
            borderRadius: BorderRadius.circular(12),
          ),
          child: widget.showTitle
              ? Row(
                  children: [
                    icon,
                    const SizedBox(width: 12),
                    Text(widget.entry.label),
                  ],
                )
              : Align(alignment: Alignment.centerLeft, child: icon),
        ),
      ).paddingVertical(4);
    }
    final colors = miuix.MiuixTheme.of(context).colors;
    final materialColors = Theme.of(context).colorScheme;
    final foreground = selected
        ? materialColors.onPrimaryContainer
        : colors.onSurface;
    final icon = Icon(
      selected ? widget.entry.activeIcon : widget.entry.icon,
      color: foreground,
      size: 22,
    );
    final labelOpacity = MiuixSideRailMetrics.labelOpacityFor(
      widget.railProgress,
    );
    final labelOffset = MiuixSideRailMetrics.labelOffsetFor(
      widget.railProgress,
    );
    final showLabel = labelOpacity > 0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: miuix.MiuixPressable(
        onPressed: widget.onTap,
        borderRadius: BorderRadius.circular(999),
        overlayColor: selected ? colors.onPrimaryContainer : colors.primary,
        feedbackType: miuix.MiuixPressFeedbackType.sink,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: miuix.MiuixMotion.standardDecelerate,
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: selected
                ? materialColors.primaryContainer
                : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          child: showLabel
              ? Row(
                  children: [
                    icon,
                    const SizedBox(width: 12),
                    Expanded(
                      child: Opacity(
                        opacity: labelOpacity,
                        child: Transform.translate(
                          offset: Offset(labelOffset, 0),
                          child: miuix.MiuixText(
                            widget.entry.label,
                            color: foreground,
                            fontSize: 15,
                            fontWeight: selected
                                ? FontWeight.w600
                                : FontWeight.w500,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ),
                  ],
                )
              : Align(alignment: Alignment.centerLeft, child: icon),
        ),
      ),
    );
  }
}

class _PaneActionWidget extends StatefulWidget {
  const _PaneActionWidget({
    required this.entry,
    required this.showTitle,
    this.railProgress = 0.0,
    required this.miuixStyle,
    super.key,
  });

  final PaneActionEntry entry;

  /// Legacy (non-Miuix) label visibility.
  final bool showTitle;

  /// Liquid side rail progress (0 folded .. 1 expanded).
  final double railProgress;

  final bool miuixStyle;

  @override
  State<_PaneActionWidget> createState() => _PaneActionWidgetState();
}

class _PaneActionWidgetState extends State<_PaneActionWidget> {
  @override
  Widget build(BuildContext context) {
    if (!widget.miuixStyle) {
      final icon = Icon(widget.entry.icon);
      return InkWell(
        onTap: widget.entry.onTap,
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          height: 38,
          child: widget.showTitle
              ? Row(
                  children: [
                    icon,
                    const SizedBox(width: 12),
                    Text(widget.entry.label),
                  ],
                )
              : Align(alignment: Alignment.centerLeft, child: icon),
        ),
      ).paddingVertical(4);
    }
    final colors = miuix.MiuixTheme.of(context).colors;
    final icon = Icon(widget.entry.icon, color: colors.onSurface, size: 22);
    final labelOpacity = MiuixSideRailMetrics.labelOpacityFor(
      widget.railProgress,
    );
    final labelOffset = MiuixSideRailMetrics.labelOffsetFor(
      widget.railProgress,
    );
    final showLabel = labelOpacity > 0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: miuix.MiuixPressable(
        onPressed: widget.entry.onTap,
        borderRadius: BorderRadius.circular(12),
        overlayColor: colors.primary,
        feedbackType: miuix.MiuixPressFeedbackType.sink,
        child: SizedBox(
          height: 38,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: showLabel
                ? Row(
                    children: [
                      icon,
                      const SizedBox(width: 12),
                      Expanded(
                        child: Opacity(
                          opacity: labelOpacity,
                          child: Transform.translate(
                            offset: Offset(labelOffset, 0),
                            child: miuix.MiuixText(
                              widget.entry.label,
                              color: colors.onSurface,
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                : Align(alignment: Alignment.centerLeft, child: icon),
          ),
        ),
      ),
    );
  }
}

class _SingleBottomNaviWidget extends StatefulWidget {
  const _SingleBottomNaviWidget({
    required this.enabled,
    required this.entry,
    required this.onTap,
    super.key,
  });

  final bool enabled;

  final PaneItemEntry entry;

  final VoidCallback onTap;

  @override
  State<_SingleBottomNaviWidget> createState() =>
      _SingleBottomNaviWidgetState();
}

class _SingleBottomNaviWidgetState extends State<_SingleBottomNaviWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController controller;
  late final _tooltipKey = GlobalKey<TooltipState>();

  bool isHovering = false;

  void _onOhosTooltipTriggered() {
    // Flutter OH skips haptics in Feedback.forLongPress. Match Android's
    // single pulse when the tooltip first opens.
    if (_tooltipKey.currentState?.ensureTooltipVisible() == true) {
      HapticFeedback.vibrate().ignore();
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _SingleBottomNaviWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled != widget.enabled) {
      if (widget.enabled) {
        controller.forward(from: 0);
      } else {
        controller.reverse(from: 1);
      }
    }
  }

  @override
  void initState() {
    super.initState();
    controller = AnimationController(
      value: widget.enabled ? 1 : 0,
      vsync: this,
      duration: _fastAnimationDuration,
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: CurvedAnimation(parent: controller, curve: Curves.ease),
      builder: (context, child) {
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (details) => setState(() => isHovering = true),
          onExit: (details) => setState(() => isHovering = false),
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: widget.onTap,
            child: buildContent(),
          ),
        );
      },
    );
  }

  Widget buildContent() {
    final value = controller.value;
    final colorScheme = Theme.of(context).colorScheme;
    final icon = Icon(
      widget.enabled ? widget.entry.activeIcon : widget.entry.icon,
    );
    final iconSlot = SizedBox(
      height: 30,
      child: Container(
        width: 64,
        decoration: BoxDecoration(
          borderRadius: const BorderRadius.all(Radius.circular(12)),
          color: isHovering ? colorScheme.surfaceContainer : Colors.transparent,
        ),
        child: Center(
          child: Container(
            width: 32 + value * 32,
            height: 28,
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.all(Radius.circular(12)),
              color: value != 0
                  ? colorScheme.secondaryContainer
                  : Colors.transparent,
            ),
            child: Center(child: icon),
          ),
        ),
      ),
    );
    final content = Center(child: iconSlot);
    final tooltipTheme = App.isOhos ? TooltipTheme.of(context) : null;
    final useOhosFeedback =
        tooltipTheme != null &&
        tooltipTheme.enableFeedback != false &&
        (tooltipTheme.triggerMode ?? TooltipTriggerMode.longPress) ==
            TooltipTriggerMode.longPress;
    return Semantics(
      button: true,
      label: widget.entry.label,
      selected: widget.enabled,
      child: Tooltip(
        key: useOhosFeedback ? _tooltipKey : null,
        message: widget.entry.label,
        enableFeedback: useOhosFeedback ? false : null,
        onTriggered: useOhosFeedback ? _onOhosTooltipTriggered : null,
        child: SizedBox(width: double.infinity, height: 52, child: content),
      ),
    );
  }
}

class NaviObserver extends NavigatorObserver implements Listenable {
  var routes = Queue<Route>();

  int get pageCount {
    int count = 0;
    for (var route in routes) {
      if (route is AppPageRoute) {
        count++;
      }
    }
    return count;
  }

  @override
  void didPop(Route route, Route? previousRoute) {
    routes.removeLast();
    notifyListeners();
  }

  @override
  void didPush(Route route, Route? previousRoute) {
    routes.addLast(route);
    notifyListeners();
  }

  @override
  void didRemove(Route route, Route? previousRoute) {
    routes.remove(route);
    notifyListeners();
  }

  @override
  void didReplace({Route? newRoute, Route? oldRoute}) {
    routes.remove(oldRoute);
    if (newRoute != null) {
      routes.add(newRoute);
    }
    notifyListeners();
  }

  List<VoidCallback> listeners = [];

  @override
  void addListener(VoidCallback listener) {
    listeners.add(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    listeners.remove(listener);
  }

  void notifyListeners() {
    for (var listener in listeners) {
      listener();
    }
  }
}

class _NaviPopScope extends StatelessWidget {
  const _NaviPopScope({
    required this.child,
    this.popGesture = false,
    required this.action,
  });

  final Widget child;
  final bool popGesture;
  final VoidCallback action;

  static bool panStartAtEdge = false;

  @override
  Widget build(BuildContext context) {
    Widget res = child;
    if (popGesture) {
      res = GestureDetector(
        onPanStart: (details) {
          if (details.globalPosition.dx < 64) {
            panStartAtEdge = true;
          }
        },
        onPanEnd: (details) {
          if (details.velocity.pixelsPerSecond.dx < 0 ||
              details.velocity.pixelsPerSecond.dx > 0) {
            if (panStartAtEdge) {
              action();
            }
          }
          panStartAtEdge = false;
        },
        child: res,
      );
    }
    return res;
  }
}

/// Identifies which page layer produced a scroll notification so the shared
/// headers and bottom capsule can reject notifications from offstage tabs.
class _NaviPageScope extends InheritedWidget {
  const _NaviPageScope({required this.index, required super.child});

  final int index;

  static _NaviPageScope? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_NaviPageScope>();

  @override
  bool updateShouldNotify(_NaviPageScope oldWidget) => index != oldWidget.index;
}

enum _BottomBarPhase { visible, hiding, hidden, showing }

class _NaviMainView extends StatefulWidget {
  const _NaviMainView({required this.state});

  final NaviPaneState state;

  @override
  State<_NaviMainView> createState() => _NaviMainViewState();
}

class _NaviMainViewState extends State<_NaviMainView>
    with TickerProviderStateMixin {
  NaviPaneState get state => widget.state;

  /// Base duration for moving one full page width. Long enough to read as a
  /// deliberate whole-page slide, short enough to feel attached to the tap.
  static const _pageSwitchDuration = Duration(milliseconds: 300);

  /// Multi-page / retargeted legs cover a different distance than a single tab
  /// step, so their duration is scaled but kept inside a narrow range to stay
  /// responsive during rapid taps.
  static const _minDurationScale = 0.7;
  static const _maxDurationScale = 1.3;

  /// Decelerating curve: most of the distance is covered early, then the page
  /// settles smoothly. No overshoot, no fade.
  static const Curve _pageSwitchCurve = Curves.easeOutCubic;

  /// Motion of the floating bottom capsule: it slides down out of view while
  /// the page scrolls down and back up to its resting place while scrolling
  /// up. Layout height and the bottom safe-area reservation never change.
  static const _bottomBarHideDuration = MiuixMotion.bottomBarHide;
  static const _bottomBarShowDuration = MiuixMotion.bottomBarShow;
  static const Curve _bottomBarCurve = MiuixMotion.capsule;

  /// Capsule height, its resting gap above the bottom safe area and a small
  /// overshoot so the capsule shadow leaves the viewport as well.
  static const _bottomBarHeight = 64.0;
  static const _bottomBarBottomGap = 12.0;
  static const _bottomBarHideOvershoot = 16.0;

  /// Matches Explore's refresh FAB gesture logic: any forward page scroll
  /// hides the capsule, and an upward movement of this distance (or reaching
  /// the top) reveals it again.
  static const double _bottomBarRevealThreshold = 50.0;

  late final AnimationController _slideController;
  late final AnimationController _bottomBarController;

  /// 0 = resting visible, 1 = fully translated below the viewport. This is the
  /// only source of truth for translation, hit-testing and semantics.
  bool get _bottomBarHidden =>
      _bottomBarPhase == _BottomBarPhase.hidden ||
      _bottomBarPhase == _BottomBarPhase.hiding;
  _BottomBarPhase _bottomBarPhase = _BottomBarPhase.visible;

  /// Last scroll position sampled by the FAB-style show/hide logic.
  double? _bottomBarScrollAnchor;

  /// Pointer currently tracked for a horizontal page-swipe gesture.
  int? _pageSwipePointer;
  double _pageSwipeDx = 0.0;
  double _pageSwipeDy = 0.0;
  VelocityTracker? _pageSwipeVelocity;

  /// True once the content handled the gesture itself (vertical scroll,
  /// horizontal filter/chip row or a swipeable tile), so the pointer must not
  /// also switch the main page.
  bool _pageSwipeBlocked = false;
  bool _pageSwipeLifted = false;

  /// True while the active pointer started inside a horizontal filter pager.
  /// Raw pointer movement must not start a main-page slide immediately: the
  /// filter pager owns the gesture until it reaches its first/last page and
  /// emits an edge overscroll, at which point the shell takes over.
  bool _pageSwipeInFilterPager = false;
  bool _pageSwipeFromFilterPager = false;

  /// Set once an actual horizontal scroll notification claimed the current
  /// pointer. Raw pointer fallback then stays off for the rest of the gesture;
  /// non-scrollable rows (no notification) still let Home's raw swipe work.
  bool _pageSwipeDeferredToHorizontal = false;

  /// Finger travel accumulated beyond the filter pager's first/last page.
  double _filterPagerEdgeDx = 0.0;

  /// Signed travel used by [_beginDragSlideForDx]/[_updateDragSlide]. Normal
  /// content swipes track the raw pointer dx; filter-pager edge handoffs track
  /// only the outward overscroll distance so the main page starts from zero at
  /// the boundary instead of jumping by the preceding filter-page travel.
  double _pageSwipeDragDx = 0.0;

  /// Neighbouring page prepared by the active drag, if any. The page is
  /// mounted as soon as the gesture is recognised so its first heavy build is
  /// spread over the drag instead of landing on the release frame.
  int? _pageSwipeTarget;

  /// During a finger drag the rail follows the pointer linearly instead of
  /// running the tap transition curve.
  bool _linearRail = false;

  /// Target tab. Always equals `state.currentPage` between frames.
  int _pageIndex = 0;

  /// Tabs shown at least once. They stay mounted (offstage when inactive) so
  /// returning is instant and preserves scroll offsets, text fields and other
  /// page state instead of recreating the page.
  final Set<int> _mountedPages = <int>{};

  /// Page widgets returned by `pageBuilder`, built once per visited tab.
  final Map<int, Widget> _pageWidgets = <int, Widget>{};

  /// Rail slots for the pages taking part in the current slide. Slots are
  /// contiguous integers; the viewport's left edge sits at `_railOffset` in
  /// slot units and the page in slot `s` is painted at
  /// `(s - _railOffset) * pageWidth` (mirrored in RTL). Adjacent slots tile
  /// the viewport exactly, so a slide never shows a gap or a fade.
  final Map<int, int> _railSlots = <int, int>{};

  double _fromOffset = 0.0;
  double _toOffset = 0.0;
  Duration _slideDuration = _pageSwitchDuration;
  // Normal taps keep the established timing. A finger release carries a
  // bounded velocity hint so a quick swipe settles sooner and feels inertial
  // without overshooting the tiled rail.
  double _slideReleaseVelocity = 0.0;

  @override
  void initState() {
    super.initState();
    _slideController = AnimationController(
      vsync: this,
      duration: _pageSwitchDuration,
    )..addStatusListener(_handleSlideStatus);
    _bottomBarController = AnimationController(
      vsync: this,
      duration: _bottomBarHideDuration,
    )..addStatusListener(_handleBottomBarStatus);
    state.mainViewUpdateHandler = _handlePageUpdate;
    state._mainViewBottomBarHandler = _handleExternalBottomBarVisibility;
    _pageIndex = state.currentPage;
    _railSlots[_pageIndex] = 0;
    _mountedPages.add(_pageIndex);
  }

  void _handleBottomBarStatus(AnimationStatus status) {
    if (!mounted) return;
    if (status == AnimationStatus.completed) {
      if (_bottomBarPhase == _BottomBarPhase.hiding) {
        _bottomBarPhase = _BottomBarPhase.hidden;
      }
    } else if (status == AnimationStatus.dismissed) {
      if (_bottomBarPhase == _BottomBarPhase.showing) {
        _bottomBarPhase = _BottomBarPhase.visible;
      }
    }
  }

  @override
  void didUpdateWidget(covariant _NaviMainView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state != widget.state) {
      if (oldWidget.state.mainViewUpdateHandler == _handlePageUpdate) {
        oldWidget.state.mainViewUpdateHandler = null;
      }
      if (oldWidget.state._mainViewBottomBarHandler ==
          _handleExternalBottomBarVisibility) {
        oldWidget.state._mainViewBottomBarHandler = null;
      }
      state.mainViewUpdateHandler = _handlePageUpdate;
      state._mainViewBottomBarHandler = _handleExternalBottomBarVisibility;
      _snapToPage(state.currentPage);
      _scheduleBottomBarReset();
    }
  }

  @override
  void dispose() {
    if (state.mainViewUpdateHandler == _handlePageUpdate) {
      state.mainViewUpdateHandler = null;
    }
    if (state._mainViewBottomBarHandler == _handleExternalBottomBarVisibility) {
      state._mainViewBottomBarHandler = null;
    }
    _slideController.dispose();
    _bottomBarController.dispose();
    super.dispose();
  }

  /// Horizontal page-engine swipe: dragging left/right on a page that does
  /// not have its own horizontal scrollable switches the bottom menu. This
  /// uses raw pointer tracking instead of a competing gesture recognizer so
  /// the vertical scrollables keep their normal eager drag acceptance and
  /// filters/chip rows/swipeable tiles keep winning their own gestures.
  ///
  /// The floating capsule lifts back into view as soon as the gesture is
  /// recognised, so a page scrolled far enough to auto-hide it reveals it
  /// again while the user swipes to the neighbouring tab.
  ({bool swipeRegion, bool filterPager}) _hitRegions(
    Offset globalPosition,
    int viewId,
  ) {
    final result = HitTestResult();
    GestureBinding.instance.hitTestInView(result, globalPosition, viewId);
    var swipeRegion = false;
    var filterPager = false;
    for (final entry in result.path) {
      final target = entry.target;
      if (target is RenderSwipeRegionMarker) swipeRegion = true;
      if (target is RenderFilterPagerRegionMarker) filterPager = true;
    }
    return (swipeRegion: swipeRegion, filterPager: filterPager);
  }

  void _resetEdgeHandoff() {
    _pageSwipeFromFilterPager = false;
    _filterPagerEdgeDx = 0.0;
  }

  void _resetPointerSwipeState() {
    _resetEdgeHandoff();
    _pageSwipeInFilterPager = false;
    _pageSwipeDeferredToHorizontal = false;
  }

  void _handlePageSwipePointerDown(PointerDownEvent event) {
    if (_pageSwipePointer != null) return;
    _pageSwipePointer = event.pointer;
    _pageSwipeDx = 0.0;
    _pageSwipeDy = 0.0;
    _pageSwipeVelocity = VelocityTracker.withKind(event.kind)
      ..addPosition(event.timeStamp, event.position);
    _pageSwipeLifted = false;
    final regions = _hitRegions(event.position, event.viewId);
    _pageSwipeBlocked = regions.swipeRegion;
    _pageSwipeInFilterPager = regions.filterPager;
    _pageSwipeDeferredToHorizontal = regions.filterPager;
    _pageSwipeFromFilterPager = false;
    _filterPagerEdgeDx = 0.0;
    _pageSwipeDragDx = 0.0;
  }

  void _handlePageSwipePointerMove(PointerMoveEvent event) {
    if (event.pointer != _pageSwipePointer) return;
    _pageSwipeVelocity?.addPosition(event.timeStamp, event.position);
    _pageSwipeDx += event.delta.dx;
    _pageSwipeDy += event.delta.dy;
    // A filter pager or an already-claimed horizontal scroller owns movement
    // until its edge overscroll notification hands the gesture to
    // [_handleFilterPagerEdge]. A non-scrollable Home row emits no horizontal
    // notifications, so raw pointer movement still drives the main page there.
    if (_pageSwipeBlocked ||
        _pageSwipeInFilterPager ||
        _pageSwipeDeferredToHorizontal) {
      return;
    }
    final dx = _pageSwipeDx.abs();
    final dy = _pageSwipeDy.abs();
    if (!_pageSwipeLifted) {
      if (dx < 18.0 || dx <= dy * 1.2) return;
      _pageSwipeLifted = true;
      _resetBottomBar(animate: !MediaQuery.disableAnimationsOf(context));
      _beginDragSlide();
    }
    _updateDragSlide();
  }

  void _beginDragSlide() {
    _beginDragSlideForDx(_pageSwipeDx, fromFilterPager: false);
  }

  bool _beginDragSlideForDx(double dx, {required bool fromFilterPager}) {
    if (!mounted || state.controller.value >= 2) return false;
    if (state.currentPage != _pageIndex || _slideController.isAnimating) {
      return false;
    }
    if (_railSlots.length != 1 || _railSlots[_pageIndex] != 0) return false;
    final rtlSign = Directionality.of(context) == TextDirection.rtl
        ? -1.0
        : 1.0;
    final swipe = dx * rtlSign;
    if (swipe == 0.0) return false;
    final count = state.widget.paneItems.length;
    final target = swipe < 0
        ? math.min(count - 1, _pageIndex + 1)
        : math.max(0, _pageIndex - 1);
    if (target == _pageIndex) return false;
    _ensurePageWidget(target);
    final targetSlot = target > _pageIndex ? 1 : -1;
    _slideController.stop();
    _slideController.value = 0.0;
    _linearRail = true;
    _pageSwipeFromFilterPager = fromFilterPager;
    _pageSwipeDragDx = dx;
    _pageSwipeTarget = target;
    _railSlots[target] = targetSlot;
    _fromOffset = 0.0;
    _toOffset = targetSlot.toDouble();
    setState(() {});
    return true;
  }

  void _updateDragSlide() {
    final target = _pageSwipeTarget;
    if (target == null) return;
    final width = context.size?.width ?? MediaQuery.sizeOf(context).width;
    if (width <= 0) return;
    final rtlSign = Directionality.of(context) == TextDirection.rtl
        ? -1.0
        : 1.0;
    final targetSlot = _railSlots[target];
    if (targetSlot == null) return;
    final travel = -(_pageSwipeDragDx * rtlSign) * targetSlot;
    final progress = (travel / width).clamp(0.0, 1.0).toDouble();
    _slideController.value = progress;
  }

  /// Starts/advances a main-page swipe when a horizontal filter pager is
  /// already at its first or last page and the finger keeps moving outward.
  void _handleFilterPagerEdge(ScrollNotification notification) {
    if (_pageSwipePointer == null || _pageSwipeBlocked) return;
    // Filter pagers hand off from their own pager at depth 0; Home's
    // horizontal thumbnail rows hand off from the leading page only.
    if (!_pageSwipeInFilterPager && _pageIndex != 0) {
      return;
    }
    final DragUpdateDetails? drag;
    if (notification is OverscrollNotification &&
        notification.dragDetails != null) {
      drag = notification.dragDetails;
    } else if (notification is ScrollUpdateNotification &&
        notification.dragDetails != null &&
        notification.metrics.outOfRange) {
      drag = notification.dragDetails;
    } else {
      return;
    }
    if (drag == null) return;
    final rtlSign = Directionality.of(context) == TextDirection.rtl
        ? -1.0
        : 1.0;
    final swipe = drag.delta.dx * rtlSign;
    if (swipe == 0.0) return;
    final count = state.widget.paneItems.length;
    final candidate = swipe < 0
        ? math.min(count - 1, _pageIndex + 1)
        : math.max(0, _pageIndex - 1);
    if (candidate == _pageIndex) {
      if (_pageSwipeFromFilterPager) {
        _cancelDragSlide();
      }
      return;
    }
    if (_pageSwipeFromFilterPager) {
      final target = _pageSwipeTarget;
      final slot = target == null ? null : _railSlots[target];
      // Reversing direction before release no longer points at the prepared
      // neighbour; cancel the handoff so the filter pager can settle back.
      if (target == null || slot == null || swipe * slot > 0) {
        _cancelDragSlide();
        return;
      }
    }
    _filterPagerEdgeDx += drag.delta.dx;
    if (!_pageSwipeFromFilterPager) {
      if (_filterPagerEdgeDx.abs() < 14.0) return;
      if (!_beginDragSlideForDx(_filterPagerEdgeDx, fromFilterPager: true)) {
        _filterPagerEdgeDx = 0.0;
        return;
      }
    }
    _pageSwipeDragDx = _filterPagerEdgeDx;
    _updateDragSlide();
  }

  void _cancelDragSlide() {
    _resetEdgeHandoff();
    final target = _pageSwipeTarget;
    _pageSwipeTarget = null;
    if (target == null) return;
    final slot = _railSlots[target];
    if (slot == null) return;
    if (_slideController.value <= 0.001) {
      _finishCancelledDrag();
      return;
    }
    final progress = _slideController.value.clamp(0.0, 1.0).toDouble();
    _slideController.animateTo(
      0.0,
      duration: Duration(milliseconds: math.max(90, (170 * progress).round())),
      curve: _pageSwitchCurve,
    );
  }

  void _finishCancelledDrag() {
    _slideController.stop();
    _slideController.value = 0.0;
    _linearRail = false;
    if (!mounted) return;
    if (_railSlots.length != 1 || _railSlots[_pageIndex] != 0) {
      setState(() {
        _railSlots
          ..clear()
          ..[_pageIndex] = 0;
        _fromOffset = 0.0;
        _toOffset = 0.0;
      });
    }
  }

  void _handlePageSwipePointerUp(PointerUpEvent event) {
    if (event.pointer != _pageSwipePointer) return;
    state.topPullSearchHost.onPullEnd(0.0, 0.0);
    final dx = _pageSwipeDx;
    final dy = _pageSwipeDy;
    final blocked = _pageSwipeBlocked;
    final lifted = _pageSwipeLifted;
    final target = _pageSwipeTarget;
    final velocity =
        _pageSwipeVelocity?.getVelocity().pixelsPerSecond.dx ?? 0.0;
    final fromFilterPager = _pageSwipeFromFilterPager;
    final dragDx = fromFilterPager ? _filterPagerEdgeDx : dx;
    _pageSwipePointer = null;
    _pageSwipeVelocity = null;
    _pageSwipeBlocked = false;
    _pageSwipeLifted = false;
    _resetPointerSwipeState();
    if (blocked || (!lifted && !fromFilterPager)) {
      _cancelDragSlide();
      return;
    }
    if (target == null) return;
    if (!mounted ||
        state.controller.value >= 2 ||
        state.currentPage != _pageIndex) {
      _cancelDragSlide();
      return;
    }
    final width = context.size?.width ?? MediaQuery.sizeOf(context).width;
    if (width <= 0) {
      _cancelDragSlide();
      return;
    }
    final rtlSign = Directionality.of(context) == TextDirection.rtl
        ? -1.0
        : 1.0;
    final targetSlot = _railSlots[target] ?? (target > _pageIndex ? 1 : -1);
    final progress = (-(dragDx * rtlSign) * targetSlot / width)
        .clamp(0.0, 1.0)
        .toDouble();
    final directionalVelocity = -(velocity * rtlSign) * targetSlot;
    if (dx.abs() <= dy.abs() &&
        progress < 0.22 &&
        directionalVelocity.abs() < 500) {
      _cancelDragSlide();
      return;
    }
    if (progress >= 0.22 || directionalVelocity >= 500) {
      _slideReleaseVelocity = (directionalVelocity / width)
          .clamp(0.0, 3.0)
          .toDouble();
      state.updatePage(target);
    } else {
      _cancelDragSlide();
    }
  }

  void _handlePageSwipePointerCancel(PointerCancelEvent event) {
    if (event.pointer != _pageSwipePointer) return;
    state.topPullSearchHost.onPullEnd(0.0, 0.0);
    _pageSwipePointer = null;
    _pageSwipeVelocity = null;
    _pageSwipeBlocked = false;
    _pageSwipeLifted = false;
    _resetPointerSwipeState();
    _cancelDragSlide();
  }

  /// Tracks whether a descendant scrollable claimed the active gesture, then
  /// delegates to the bottom-capsule show/hide logic.
  bool _handleContentScroll(ScrollNotification notification) {
    final horizontal = notification.metrics.axis == Axis.horizontal;
    final inFilterPager =
        horizontal && MiuixFilterPager.isInside(notification.context);
    // A filter pager's own pager scroll is the only horizontal scroll at
    // depth 0 inside [MiuixFilterPager]. Nested chip rows and swipeable rows
    // sit one viewport deeper and keep owning their drag.
    final primaryFilterPager = inFilterPager && notification.depth == 0;
    final homeHorizontal =
        horizontal &&
        !inFilterPager &&
        _pageIndex == 0 &&
        _pageSwipePointer != null;
    if (inFilterPager) {
      // Switching a filter can briefly show a loading page; lift the bottom
      // capsule immediately so the user can always switch the main tab.
      _resetBottomBar(animate: !MediaQuery.disableAnimationsOf(context));
      if (primaryFilterPager) {
        _handleFilterPagerEdge(notification);
      }
    } else if (homeHorizontal) {
      // Home's horizontal history/local rows scroll until their trailing edge;
      // continuing left there switches to Favorites. If this gesture had
      // already started a tentative raw main-page slide, cancel it so only the
      // row scrolls until the edge handoff takes over.
      final dragged =
          (notification is ScrollUpdateNotification &&
              (notification.scrollDelta ?? 0.0) != 0.0) ||
          (notification is OverscrollNotification &&
              notification.overscroll != 0.0);
      if ((notification is ScrollStartNotification || dragged) &&
          !_pageSwipeFromFilterPager) {
        if (_pageSwipeTarget != null) {
          // Snap the tentative raw slide back immediately so the row owns the
          // gesture and the subsequent edge handoff can start a fresh slide
          // without waiting for a cancel animation to finish.
          _pageSwipeTarget = null;
          _resetEdgeHandoff();
          _finishCancelledDrag();
        }
        _pageSwipeLifted = false;
        _pageSwipeDeferredToHorizontal = true;
      }
      _handleFilterPagerEdge(notification);
    }
    final edgeHandoff = primaryFilterPager || homeHorizontal;
    if (_pageSwipePointer != null && !edgeHandoff) {
      final dragged =
          (notification is ScrollUpdateNotification &&
              (notification.scrollDelta ?? 0.0) != 0.0) ||
          (notification is OverscrollNotification &&
              notification.overscroll != 0.0);
      // A horizontal scroller claims the gesture from its start so its rows
      // never double as a page swipe; a vertical scrollable only blocks once
      // it actually moves (a pre-accepted vertical list emits its start even
      // for a purely horizontal drag).
      if (horizontal
          ? notification is ScrollStartNotification || dragged
          : dragged) {
        _pageSwipeBlocked = true;
        if (_pageSwipeTarget != null) _cancelDragSlide();
      }
    }
    return _handleBottomBarScroll(notification);
  }

  /// Tab taps arrive here (via [NaviPaneState.updatePage]) after the pane's
  /// target page has changed.
  void _handlePageUpdate() {
    if (!mounted) return;
    final target = state.currentPage;
    if (target == _pageIndex) return;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    _resetBottomBar(animate: !reduceMotion);
    if (reduceMotion) {
      setState(() => _snapToPage(target));
      return;
    }
    var animate = false;
    setState(() {
      animate = _prepareSlide(target);
    });
    if (animate) {
      _startSlide(releaseVelocity: _slideReleaseVelocity);
      _slideReleaseVelocity = 0.0;
    }
  }

  /// Brings the floating capsule back to its resting position.
  void _resetBottomBar({required bool animate}) {
    _bottomBarScrollAnchor = null;
    final controller = _bottomBarController;
    if (!animate) {
      controller.stop();
      controller.value = 0.0;
      _bottomBarPhase = _BottomBarPhase.visible;
      return;
    }
    if (controller.value == 0.0 && !controller.isAnimating) {
      _bottomBarPhase = _BottomBarPhase.visible;
      return;
    }
    _bottomBarPhase = _BottomBarPhase.showing;
    controller.animateTo(
      0.0,
      duration: _bottomBarShowDuration,
      curve: _bottomBarCurve,
    );
  }

  /// Mirrors an explicit page-owned show/hide signal (currently Explore's
  /// refresh FAB controller) onto the shared floating capsule. Only the page
  /// that is currently on stage can move it, so offstage tabs and restored
  /// scroll positions cannot fight the active page.
  void _handleExternalBottomBarVisibility(
    bool visible,
    BuildContext? pageContext,
  ) {
    if (!mounted) return;
    if (pageContext != null) {
      final scope = _NaviPageScope.maybeOf(pageContext);
      if (scope != null && scope.index != _pageIndex) return;
    }
    void apply() {
      if (!mounted) return;
      if (!visible) {
        _bottomBarScrollAnchor = null;
        _setBottomBarHidden(true);
      } else {
        _resetBottomBar(animate: !MediaQuery.disableAnimationsOf(context));
      }
    }

    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) => apply());
    } else {
      apply();
    }
  }

  /// Defers the reset until after the frame when it is requested from build
  /// or didUpdateWidget, where notifying animation listeners is unsafe.
  void _scheduleBottomBarReset() {
    _bottomBarPhase = _BottomBarPhase.showing;
    _bottomBarScrollAnchor = null;
    final controller = _bottomBarController;
    if (controller.value == 0.0 && !controller.isAnimating) {
      _bottomBarPhase = _BottomBarPhase.visible;
      return;
    }
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _resetBottomBar(animate: !reduceMotion);
    });
  }

  void _setBottomBarHidden(bool hidden) {
    if (_bottomBarHidden == hidden) return;
    final controller = _bottomBarController;
    if (MediaQuery.disableAnimationsOf(context)) {
      controller.stop();
      controller.value = hidden ? 1.0 : 0.0;
      _bottomBarPhase = hidden
          ? _BottomBarPhase.hidden
          : _BottomBarPhase.visible;
      return;
    }
    _bottomBarPhase = hidden ? _BottomBarPhase.hiding : _BottomBarPhase.showing;
    controller.animateTo(
      hidden ? 1.0 : 0.0,
      duration: hidden ? _bottomBarHideDuration : _bottomBarShowDuration,
      curve: _bottomBarCurve,
    );
  }

  /// Hides the floating bottom capsule while the page scrolls forward and
  /// brings it back while scrolling up, using the same positional rule as
  /// Explore's refresh FAB: hide as soon as the outer list moves forward;
  /// reveal after 50px of upward travel or when it reaches the top. Only the
  /// current page's outermost vertical scroll may drive it, so nested lists,
  /// horizontal tab swipes and chip rows are ignored.
  bool _handleBottomBarScroll(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    final notificationContext = notification.context;
    if (notificationContext != null) {
      final scope = _NaviPageScope.maybeOf(notificationContext);
      if (scope != null && scope.index != _pageIndex) return false;
    }
    if (notification is! ScrollUpdateNotification) return false;
    final metrics = notification.metrics;
    if (metrics.axis != Axis.vertical || !metrics.hasPixels) return false;
    final current = metrics.pixels;
    final overflow = metrics.outOfRange;
    final anchor = _bottomBarScrollAnchor ??= 0.0;
    if (current > anchor && current > 0 && !overflow && !_bottomBarHidden) {
      _setBottomBarHidden(true);
    } else if ((current < anchor - _bottomBarRevealThreshold || current <= 0) &&
        _bottomBarHidden) {
      _setBottomBarHidden(false);
    }
    if (current >= 0 &&
        !overflow &&
        (current > anchor || current < anchor - _bottomBarRevealThreshold)) {
      _bottomBarScrollAnchor = current;
    }
    return false;
  }

  void _ensurePageWidget(int index) {
    if (_pageWidgets.containsKey(index)) return;
    // Page widgets are built once and kept mounted offstage. A swipe drag can
    // pre-build the neighbouring page before it becomes the current target.
    _mountedPages.add(index);
    _pageWidgets[index] = state.buildMainViewContentFor(index);
  }

  /// Current viewport offset in rail slots, expressed in page widths.
  double get _currentRailOffset {
    if (_fromOffset == _toOffset) return _toOffset;
    final t = _linearRail
        ? _slideController.value
        : _pageSwitchCurve.transform(_slideController.value);
    return _fromOffset + (_toOffset - _fromOffset) * t;
  }

  Duration _durationFor(double distance) {
    final scale = distance.clamp(_minDurationScale, _maxDurationScale);
    return Duration(
      milliseconds: (_pageSwitchDuration.inMilliseconds * scale).round(),
    );
  }

  /// Sets up a new slide leg towards [target] starting where the rail
  /// currently is. Returns whether there is any distance to animate.
  bool _prepareSlide(int target) {
    final currentOffset = _currentRailOffset;
    _linearRail = false;
    _pageSwipeTarget = null;
    _ensurePageWidget(target);
    int targetSlot;
    final existingSlot = _railSlots[target];
    if (existingSlot != null) {
      // The target is already on the rail (e.g. tapping the page that is
      // sliding out, or a page visited earlier in a chain of rapid taps).
      targetSlot = existingSlot;
    } else {
      var minSlot = _railSlots.values.first;
      var maxSlot = minSlot;
      for (final slot in _railSlots.values) {
        if (slot < minSlot) minSlot = slot;
        if (slot > maxSlot) maxSlot = slot;
      }
      // Direction follows tab order relative to the last target: a later tab
      // enters from the right (left in RTL), an earlier tab from the other
      // side. The new page is placed right next to the rail so all visible
      // pages tile the viewport without gaps or overlap.
      targetSlot = target > _pageIndex ? maxSlot + 1 : minSlot - 1;
      _railSlots[target] = targetSlot;
    }
    _pageIndex = target;
    _fromOffset = currentOffset;
    _toOffset = targetSlot.toDouble();
    final distance = (_toOffset - _fromOffset).abs();
    _slideDuration = _durationFor(distance);
    return distance > 0.001;
  }

  void _startSlide({double releaseVelocity = 0.0}) {
    final velocity = releaseVelocity.clamp(0.0, 3.0).toDouble();
    // Preserve the existing curve and tile geometry while letting a fast
    // release carry a little more momentum. The duration never drops below
    // 180ms, so a 120Hz frame sequence still has enough samples to remain
    // visually smooth.
    final scale = (1.0 - velocity * 0.045).clamp(0.78, 1.0).toDouble();
    _slideController.duration = Duration(
      milliseconds: math.max(
        180,
        (_slideDuration.inMilliseconds * scale).round(),
      ),
    );
    _slideController.forward(from: 0);
  }

  void _handleSlideStatus(AnimationStatus status) {
    if (!mounted) return;
    // `forward(from: 0)` briefly reports dismissed while retargeting a normal
    // tab slide; only a cancelled drag may clear the rail here.
    if (status == AnimationStatus.dismissed &&
        _linearRail &&
        _pageSwipeTarget == null) {
      _finishCancelledDrag();
      return;
    }
    if (status != AnimationStatus.completed) return;
    // Settle exactly on the target: keep only its layer on the rail, centered,
    // and mark every other visited page offstage (still mounted).
    _linearRail = false;
    setState(() {
      _railSlots
        ..clear()
        ..[_pageIndex] = 0;
      _fromOffset = 0.0;
      _toOffset = 0.0;
    });
  }

  /// Instantly shows [target], cancelling any running slide. Used for reduced
  /// motion and as a safety net when the pane's current page changed without
  /// going through [NaviPaneState.updatePage].
  void _snapToPage(int target) {
    assert(target == state.currentPage);
    _slideController.stop();
    _ensurePageWidget(target);
    _pageIndex = target;
    _pageSwipeTarget = null;
    _linearRail = false;
    _railSlots
      ..clear()
      ..[target] = 0;
    _fromOffset = 0.0;
    _toOffset = 0.0;
  }

  Widget _buildPageLayer({
    required int index,
    required double railOffset,
    required double rtlSign,
    required bool reduceMotion,
  }) {
    final page = _pageWidgets[index]!;
    final slot = _railSlots[index];
    final isCurrent = index == _pageIndex;
    final double dx;
    final bool onstage;
    if (slot == null) {
      dx = 0.0;
      onstage = false;
    } else {
      // Positive dx moves right in both LTR and RTL; multiply by the direction
      // sign so RTL mirrors the travel (a later tab enters from the left).
      dx = (slot - railOffset) * rtlSign;
      onstage = dx > -1.0 && dx < 1.0;
    }
    // RepaintBoundary sits inside the translation so the page is rasterized
    // once and only its layer transform changes per frame. The rolling-header
    // scope gives each page its own collapse progress for the shared title.
    Widget content = RepaintBoundary(
      child: _NaviPageScope(
        index: index,
        child: MiuixRollingHeaderScope(
          collapse: state.miuixHeaderCollapseFor(index),
          pageIndex: index,
          child: page,
        ),
      ),
    );
    if (!reduceMotion) {
      content = FractionalTranslation(
        key: ValueKey<String>('nav-page-slide-$index'),
        translation: Offset(dx, 0.0),
        child: content,
      );
    }
    // Visited pages stay mounted in this stack at a stable position (keyed by
    // tab index). Only the current and sliding pages are onstage; everything
    // else is offstage with tickers muted and no pointer/semantics/focus.
    return Positioned.fill(
      key: ValueKey<String>('nav-page-layer-$index'),
      child: Offstage(
        offstage: !onstage,
        child: TickerMode(
          enabled: onstage,
          child: ExcludeSemantics(
            excluding: !isCurrent,
            child: ExcludeFocus(
              excluding: !isCurrent,
              child: IgnorePointer(ignoring: !isCurrent, child: content),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPageStack(BuildContext context, bool reduceMotion) {
    final rtlSign = Directionality.of(context) == TextDirection.rtl
        ? -1.0
        : 1.0;
    // The rail offset only drives the translation of mounted layer wrappers;
    // the page widgets themselves are cached and never rebuilt per frame.
    final railOffset = reduceMotion ? 0.0 : _currentRailOffset;
    final indices = _mountedPages.toList()..sort();
    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.hardEdge,
      children: [
        for (final index in indices)
          _buildPageLayer(
            index: index,
            railOffset: railOffset,
            rtlSign: rtlSign,
            reduceMotion: reduceMotion,
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    var shouldShowAppBar = state.controller.value < 2;
    // Safety net for an external `currentPage` change that bypassed the
    // update handler. Such a change is snapped instead of animated.
    if (state.currentPage != _pageIndex) {
      _snapToPage(state.currentPage);
      _scheduleBottomBarReset();
    }
    // The initial page is claimed in initState; build its widget lazily here
    // (the page builder is not invoked from initState).
    _ensurePageWidget(_pageIndex);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion &&
        (_railSlots.length != 1 ||
            _railSlots[_pageIndex] != 0 ||
            _fromOffset != _toOffset)) {
      // Reduced motion got enabled mid-slide: finish it at once.
      _slideController.stop();
      _railSlots
        ..clear()
        ..[_pageIndex] = 0;
      _fromOffset = 0.0;
      _toOffset = 0.0;
    }
    // Keep the page slot tight to the main pane width. Every page layer is
    // Positioned.fill inside this clipped viewport, so pages whose content
    // has a natural max width still fill the whole pane and slide the full
    // pane width.
    Widget rawContent = SizedBox.expand(
      child: ClipRect(
        child: AnimatedBuilder(
          animation: _slideController,
          builder: (context, _) => _buildPageStack(context, reduceMotion),
        ),
      ),
    );
    if (state.widget.onTopPullSearch != null) {
      rawContent = MiuixTopPullSearchScope(
        host: state.topPullSearchHost,
        child: rawContent,
      );
    }

    // Plain MaterialApp harnesses/tests can opt into the Miuix style without
    // installing MiuixTheme; only take the glass overlay path when the theme
    // data is actually available.
    if (isMiuixStyle &&
        shouldShowAppBar &&
        miuix.MiuixTheme.maybeOf(context) != null) {
      final colors = miuix.MiuixTheme.of(context).colors;
      final mediaQuery = MediaQuery.of(context);
      final topInset = mediaQuery.padding.top;
      final bottomBarTravel =
          _bottomBarHeight +
          _bottomBarBottomGap +
          mediaQuery.padding.bottom +
          _bottomBarHideOvershoot;
      // The Miuix top bar is a gradient-blur overlay: the page fills the whole
      // pane (including the status bar area) and scrolls underneath the band.
      // Reserve the status bar plus the action row and rolling-title band
      // through MediaQuery so every page's first item still starts below the
      // header, and keep the extra bottom inset for the floating glass capsule.
      final contentMediaQuery = mediaQuery.copyWith(
        padding: mediaQuery.padding.copyWith(
          top:
              topInset +
              MiuixGradientBarDefaults.barHeight +
              MiuixRollingHeaderDefaults.titleExtent,
          bottom: mediaQuery.padding.bottom + 76,
        ),
      );
      final pageContent = Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _handlePageSwipePointerDown,
        onPointerMove: _handlePageSwipePointerMove,
        onPointerUp: _handlePageSwipePointerUp,
        onPointerCancel: _handlePageSwipePointerCancel,
        child: NotificationListener<ScrollNotification>(
          onNotification: _handleContentScroll,
          child: MediaQuery(
            data: contentMediaQuery,
            child: _MiuixOverlayScope(
              active: true,
              child: ColoredBox(color: colors.surface, child: rawContent),
            ),
          ),
        ),
      );
      final topLayer = Positioned(
        left: 0,
        right: 0,
        top: 0,
        child: AnimatedBuilder(
          animation: state.miuixHeaderCollapseFor(state.currentPage).visuals,
          // The foreground window is independent of the band height and
          // keeps the full action-row + title extent so the rolling title
          // never gets clipped while the band shrinks.
          child: state.buildMiuixTop(),
          builder: (context, child) {
            final header = state.miuixHeaderCollapseFor(state.currentPage);
            // Pages with a floating capsule row paint the full gradient
            // backdrop behind that row inside [MiuixCollapsingHeaderBar],
            // so the fade continues below the capsules while they stay
            // sharp above it. Home keeps the standard overlay backdrop
            // with its fade tail extended during overscroll.
            final hasPillRow = state.currentMiuixHeaderExtent > 0;
            final bandExtent =
                MiuixGradientBarDefaults.barHeight + header.contentTopInset;
            return MiuixGradientTopBar(
              color: colors.surface,
              topInset: topInset,
              extent: bandExtent,
              progress: header.blurProgress,
              showBackdrop: !hasPillRow,
              overhang: hasPillRow ? 0.0 : MiuixGradientBarDefaults.overhang,
              childHeight:
                  MiuixGradientBarDefaults.barHeight +
                  MiuixRollingHeaderDefaults.titleExtent,
              child: child!,
            );
          },
        ),
      );
      final bottomLayer = Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: AnimatedBuilder(
                  animation: _bottomBarController,
                  builder: (context, child) {
                    final progress = _bottomBarController.value
                        .clamp(0.0, 1.0)
                        .toDouble();
                    // Once mostly out of view the capsule must not keep
                    // stealing taps from the page or exposing semantics.
                    final away = progress > 0.5;
                    return IgnorePointer(
                      key: const ValueKey('miuix-nav-capsule-ignore'),
                      ignoring: away,
                      child: ExcludeSemantics(
                        key: const ValueKey('miuix-nav-capsule-semantics'),
                        excluding: away,
                        child: Transform.translate(
                          key: const ValueKey('miuix-nav-capsule-motion'),
                          offset: Offset(0, progress * bottomBarTravel),
                          child: Opacity(
                            key: const ValueKey('miuix-nav-capsule-opacity'),
                            opacity: 1.0 - 0.35 * progress,
                            child: child,
                          ),
                        ),
                      ),
                    );
                  },
                  // The capsule's glass is one surface: in Liquid Glass
                  // mode `GlassTabBar.bottom` owns its own glass layer, so
                  // it is rendered directly without an outer surface. In
                  // Miuix mode the adaptive MiuixLiquidGlassSurface keeps
                  // its existing BackdropFilter solid fallback.
                  child: isLiquidGlassStyle
                      ? state.buildMiuixBottom()
                      : MiuixLiquidGlassSurface(
                          key: const ValueKey('miuix-nav-capsule-blur'),
                          role: LiquidGlassRole.bottomBar,
                          radius: _kMiuixCapsuleCornerRadius,
                          blurSigma: _kMiuixCapsuleBlurSigma,
                          activity: _bottomBarController,
                          solidFallback: (context) => Stack(
                            // Keep the panel shadow visible outside the capsule.
                            clipBehavior: Clip.none,
                            children: [
                              // A real-time blur covers only the small capsule
                              // area instead of capturing the whole page.
                              Positioned.fill(
                                child: IgnorePointer(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(999),
                                    child: BackdropFilter(
                                      filter: ui.ImageFilter.blur(
                                        sigmaX: _kMiuixCapsuleBlurSigma,
                                        sigmaY: _kMiuixCapsuleBlurSigma,
                                        tileMode: ui.TileMode.mirror,
                                      ),
                                      child: const SizedBox.expand(),
                                    ),
                                  ),
                                ),
                              ),
                              state.buildMiuixBottom(),
                            ],
                          ),
                          child: state.buildMiuixBottom(),
                        ),
                ),
              ),
            ),
          ),
        ),
      );
      final pullBackdrop = Positioned.fill(child: state.buildTopPullBackdrop());
      final pullPreview = Positioned.fill(child: state.buildTopPullPreview());
      final overlay = Positioned.fill(
        child: Stack(
          children: [topLayer, bottomLayer, pullBackdrop, pullPreview],
        ),
      );
      if (isLiquidGlassStyle) {
        // Hoist the shared Pass-1 frost/backdrop read of the floating Liquid
        // Glass chrome above the full navigation tree. The document remains
        // outside the group; only the top/bottom surfaces opt in.
        return GlassBackdropGroup.hoisted(
          backdrop: Positioned.fill(child: pageContent),
          overlay: overlay,
        );
      }
      return Stack(
        children: [
          Positioned.fill(child: pageContent),
          topLayer,
          bottomLayer,
          pullBackdrop,
          pullPreview,
        ],
      );
    }

    final legacyContent = MediaQuery.removePadding(
      context: context,
      removeTop: shouldShowAppBar,
      child: rawContent,
    );

    return Column(
      children: [
        if (shouldShowAppBar) state.buildTop().paddingTop(context.padding.top),
        Expanded(child: legacyContent),
        if (shouldShowAppBar)
          state.buildBottom().paddingBottom(context.padding.bottom),
      ],
    );
  }
}

/// Blur radius behind the floating Miuix capsule.
const _kMiuixCapsuleBlurSigma = 18.0;

/// Maximum blur sigma of the full-pane backdrop behind the pull search.
const _kTopPullSearchBlurSigma = 14.0;

/// Corner radius of the floating Miuix capsule (half of its 64dp height).
const _kMiuixCapsuleCornerRadius = 32.0;
