part of 'components.dart';

/// One item in an [AppLiquidSegmentedTabs] pill row.
@immutable
class AppLiquidSegment {
  const AppLiquidSegment({
    required this.label,
    this.icon,
    this.id,
    this.semanticLabel,
  }) : assert(
         label != '' || icon != null,
         'A segment needs a label or an icon',
       );

  final String label;
  final Widget? icon;
  final Object? id;
  final String? semanticLabel;
}

/// Scrollable Liquid Glass pill switcher shared by Favorites, Explore and
/// Categories.
///
/// The outer translucent track is the glass layer; the selected item is a
/// single flat, pale-primary capsule with a theme-colored rim and a deep
/// accent label. Both the track and the selected capsule use the same tokens
/// on every page, so the three filter rows stay visually identical even though
/// pages can layer their own content beneath the bar.
///
/// The selected capsule can be driven by [position] — a continuous index
/// animation such as [TabController.animation] — so a [TabBarView] swipe moves
/// the capsule in the same frame as the page instead of jumping after the
/// settle. When [position] is null (for example the Favorites folder row), the
/// control animates between [selectedIndex] values itself.
///
/// The whole control is wrapped in a [SwipeRegionMarker], telling the main
/// navigation shell that a horizontal drag starting on a capsule belongs to
/// this bar and must not also switch the bottom-level page.
class AppLiquidSegmentedTabs extends StatefulWidget {
  const AppLiquidSegmentedTabs({
    super.key,
    required this.segments,
    required this.selectedIndex,
    required this.onSelected,
    this.position,
    this.continuousPosition,
    this.height = 48,
    this.padding = const EdgeInsets.all(2),
    this.scrollController,
    this.dragIndicator = true,
  });

  final List<AppLiquidSegment> segments;

  /// Logical selected index. Used for semantics, fallback layout and discrete
  /// animation when [position] is null.
  final int selectedIndex;

  final ValueChanged<int> onSelected;

  /// Optional continuous position in tab-index units (`0 .. n - 1`). Pass
  /// [TabController.animation] to bind the capsule to the page pager.
  final Animation<double>? position;

  /// Secondary continuous index source for non-[Animation] pager positions,
  /// such as a [PageController]'s fractional page while Favorites switches
  /// folders. Takes precedence over the discrete selection animation.
  final ValueListenable<double>? continuousPosition;

  final double height;
  final EdgeInsetsGeometry padding;
  final ScrollController? scrollController;

  /// Whether dragging the selected capsule moves the selection.
  final bool dragIndicator;

  @override
  State<AppLiquidSegmentedTabs> createState() => _AppLiquidSegmentedTabsState();
}

class _AppLiquidSegmentedTabsState extends State<AppLiquidSegmentedTabs>
    with TickerProviderStateMixin {
  static const _selectionDuration = Duration(milliseconds: 260);
  static const _releaseDuration = Duration(milliseconds: 240);
  static const _edgePadding = 12.0;

  late final AnimationController _selectionController;
  late final AnimationController _releaseController;
  ScrollController? _ownedScrollController;

  final GlobalKey _stackKey = GlobalKey();
  final List<GlobalKey> _tabKeys = <GlobalKey>[];

  List<Rect> _tabRects = const [];
  double _selectionFrom = 0;
  double _selectionTo = 0;
  double? _dragPosition;
  double _releaseFrom = 0;
  double _releaseTo = 0;
  bool _releaseActive = false;
  bool _measureScheduled = false;
  double? _lastMaxWidth;

  ScrollController get _scrollController =>
      widget.scrollController ??
      (_ownedScrollController ??= ScrollController());

  @override
  void initState() {
    super.initState();
    _selectionFrom = _selectionTo = widget.selectedIndex.toDouble();
    _selectionController = AnimationController(
      vsync: this,
      duration: _selectionDuration,
      value: 1,
    );
    _releaseController = AnimationController(
      vsync: this,
      duration: _releaseDuration,
    )..addStatusListener(_handleReleaseStatus);
    _syncTabKeys();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scheduleMeasure();
  }

  @override
  void didUpdateWidget(covariant AppLiquidSegmentedTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    final segmentsChanged =
        oldWidget.segments.length != widget.segments.length ||
        oldWidget.segments.any(
          (old) => !widget.segments.any(
            (next) => next.id == old.id && next.label == old.label,
          ),
        );
    if (segmentsChanged) {
      _syncTabKeys();
      _tabRects = const [];
      _dragPosition = null;
      if (_releaseActive) {
        _releaseController.stop();
        _releaseActive = false;
      }
      _scheduleMeasure();
    }
    if (oldWidget.scrollController != widget.scrollController) {
      // The old internally-owned controller is no longer in use. It is safe to
      // dispose after the scroll view detaches on the next frame.
      final previous = _ownedScrollController;
      if (previous != null) {
        _ownedScrollController = null;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) previous.dispose();
        });
      }
    }
    final selectedChanged = oldWidget.selectedIndex != widget.selectedIndex;
    if (widget.position != null || widget.continuousPosition != null) {
      // The external pager owns the continuous position. Keep the discrete
      // fallback synchronized for the brief window before the next layout.
      _selectionFrom = _selectionTo = widget.selectedIndex.toDouble();
      _selectionController.value = 1;
    } else if (selectedChanged || segmentsChanged) {
      if (_releaseActive) {
        // The capsule is already travelling to the newly selected item.
        _selectionFrom = _selectionTo = widget.selectedIndex.toDouble();
        _selectionController.value = 1;
      } else {
        _animateSelection(widget.selectedIndex);
      }
    }
    if (selectedChanged) _scheduleEnsureVisible(widget.selectedIndex);
  }

  @override
  void dispose() {
    _selectionController.dispose();
    _releaseController.dispose();
    _ownedScrollController?.dispose();
    super.dispose();
  }

  void _syncTabKeys() {
    while (_tabKeys.length < widget.segments.length) {
      _tabKeys.add(GlobalKey(debugLabel: 'liquid-segment-${_tabKeys.length}'));
    }
    if (_tabKeys.length > widget.segments.length) {
      _tabKeys.removeRange(widget.segments.length, _tabKeys.length);
    }
  }

  bool get _reduceMotion =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  double get _discretePosition {
    final t = Curves.easeOutCubic.transform(_selectionController.value);
    return _selectionFrom + (_selectionTo - _selectionFrom) * t;
  }

  double get _effectivePosition {
    if (_dragPosition != null) return _dragPosition!;
    if (_releaseActive) {
      final t = Curves.easeOutCubic.transform(_releaseController.value);
      return _releaseFrom + (_releaseTo - _releaseFrom) * t;
    }
    final external = widget.position;
    if (external != null) return external.value;
    final continuous = widget.continuousPosition;
    if (continuous != null) return continuous.value;
    return _discretePosition;
  }

  void _animateSelection(int target) {
    final from = _discretePosition;
    final to = target.toDouble();
    if (_reduceMotion || (to - from).abs() < 0.001) {
      _selectionController.stop();
      _selectionFrom = _selectionTo = to;
      _selectionController.value = 1;
      return;
    }
    _selectionFrom = from;
    _selectionTo = to;
    _selectionController
      ..duration = _selectionDuration
      ..forward(from: 0);
  }

  void _handleReleaseStatus(AnimationStatus status) {
    if (!mounted) return;
    if (status != AnimationStatus.completed &&
        status != AnimationStatus.dismissed) {
      return;
    }
    if (!_releaseActive) return;
    setState(() {
      _releaseActive = false;
      if (widget.position == null && widget.continuousPosition == null) {
        _selectionFrom = _selectionTo = widget.selectedIndex.toDouble();
        _selectionController.value = 1;
      }
    });
  }

  void _scheduleMeasure() {
    if (_measureScheduled) return;
    _measureScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measureScheduled = false;
      if (!mounted) return;
      final stackContext = _stackKey.currentContext;
      final stackBox = stackContext?.findRenderObject();
      if (stackBox is! RenderBox || !stackBox.hasSize) return;
      final rects = <Rect>[];
      for (final key in _tabKeys) {
        final box = key.currentContext?.findRenderObject();
        if (box is! RenderBox || !box.hasSize) return;
        final origin = box.localToGlobal(Offset.zero, ancestor: stackBox);
        rects.add(origin & box.size);
      }
      if (rects.length != _tabRects.length ||
          Iterable<int>.generate(rects.length).any((i) {
            final a = rects[i];
            final b = _tabRects[i];
            return (a.left - b.left).abs() > 0.05 ||
                (a.top - b.top).abs() > 0.05 ||
                (a.width - b.width).abs() > 0.05 ||
                (a.height - b.height).abs() > 0.05;
          })) {
        setState(() => _tabRects = rects);
      }
      _scheduleEnsureVisible(widget.selectedIndex);
    });
  }

  void _scheduleEnsureVisible(int index) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (index < 0 || index >= _tabRects.length) return;
      final controller = _scrollController;
      if (!controller.hasClients) return;
      final position = controller.position;
      final viewport = position.viewportDimension;
      if (viewport <= 0) return;
      final rect = _tabRects[index];
      var target = position.pixels;
      if (rect.left - target < _edgePadding) {
        target = rect.left - _edgePadding;
      } else if (rect.right - target > viewport - _edgePadding) {
        target = rect.right - viewport + _edgePadding;
      }
      target = target.clamp(position.minScrollExtent, position.maxScrollExtent);
      if ((target - position.pixels).abs() <= 0.5) return;
      controller.animateTo(
        target,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    });
  }

  Rect? _indicatorRect(double position) {
    if (_tabRects.length != widget.segments.length || _tabRects.isEmpty) {
      return null;
    }
    final clamped = position.clamp(0.0, (_tabRects.length - 1).toDouble());
    final lower = clamped.floor();
    final upper = clamped.ceil();
    if (lower == upper) return _tabRects[lower];
    final t = clamped - lower;
    final a = _tabRects[lower];
    final b = _tabRects[upper];
    return Rect.fromLTWH(
      a.left + (b.left - a.left) * t,
      a.top + (b.top - a.top) * t,
      a.width + (b.width - a.width) * t,
      a.height + (b.height - a.height) * t,
    );
  }

  double _positionForDx(double dx) {
    final rects = _tabRects;
    if (rects.isEmpty) return 0;
    if (rects.length == 1 || dx <= rects.first.center.dx) return 0;
    if (dx >= rects.last.center.dx) return (rects.length - 1).toDouble();
    for (var i = 0; i < rects.length - 1; i++) {
      final a = rects[i].center.dx;
      final b = rects[i + 1].center.dx;
      if (dx <= b) {
        final t = b == a ? 0.0 : (dx - a) / (b - a);
        return i + t.clamp(0.0, 1.0);
      }
    }
    return (rects.length - 1).toDouble();
  }

  void _handleDragStart(DragStartDetails details) {
    if (!widget.dragIndicator || _tabRects.isEmpty) return;
    _releaseController.stop();
    _releaseController.value = 0;
    setState(() {
      _releaseActive = false;
      _dragPosition = _effectivePosition.clamp(
        0.0,
        (widget.segments.length - 1).toDouble(),
      );
    });
  }

  void _handleDragUpdate(DragUpdateDetails details) {
    if (_dragPosition == null || _tabRects.isEmpty) return;
    final box = _stackKey.currentContext?.findRenderObject();
    if (box is! RenderBox) return;
    final local = box.globalToLocal(details.globalPosition);
    final next = _positionForDx(
      local.dx,
    ).clamp(0.0, (widget.segments.length - 1).toDouble());
    setState(() => _dragPosition = next);
  }

  void _handleDragEnd(DragEndDetails details) {
    final released = _dragPosition;
    if (released == null) return;
    var target = released.round();
    final velocity = details.primaryVelocity ?? 0;
    if (velocity > 500) {
      target = released.floor() + 1;
    } else if (velocity < -500) {
      target = released.ceil() - 1;
    }
    target = target.clamp(0, widget.segments.length - 1);
    _settleDrag(released, target);
  }

  void _handleDragCancel() {
    final released = _dragPosition;
    if (released == null) return;
    _settleDrag(released, widget.selectedIndex);
  }

  void _settleDrag(double from, int target) {
    if (_reduceMotion) {
      setState(() => _dragPosition = null);
    } else {
      _releaseFrom = from;
      _releaseTo = target.toDouble();
      setState(() {
        _dragPosition = null;
        _releaseActive = true;
      });
      _releaseController
        ..duration = _releaseDuration
        ..forward(from: 0);
    }
    if (target != widget.selectedIndex &&
        target >= 0 &&
        target < widget.segments.length) {
      widget.onSelected(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.segments.isEmpty) return const SizedBox.shrink();
    final colors = AppGlassColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final dark = colors.dark;
    final primary = scheme.primary;
    // The capsule row is persistent navigation chrome, so the track follows
    // the shared chrome quality policy: iOS 27 multi-pass premium glass on
    // capable Impeller devices, the single-pass standard shader elsewhere,
    // and a flat solid track under reduce-transparency / high-contrast.
    final chromeTier = LiquidGlassQualityPolicy.resolve(
      role: LiquidGlassRole.topBar,
      env: LiquidGlassEnvironment.fromContext(context),
    );
    final solidTrack = chromeTier == LiquidGlassTier.solid;
    final trackQuality =
        LiquidGlassQualityPolicy.toGlassQuality(chromeTier) ??
        GlassQuality.minimal;
    // Pale theme-color selected capsule with a theme-colored rim and a subtle
    // top-to-bottom wash. The `color` stays the opaque bottom tone so widget
    // contrast checks and non-gradient fallbacks keep a solid value.
    final primaryWash = dark ? const Color(0xFF1C1C1E) : Colors.white;
    final selectedFillTop = Color.alphaBlend(
      primary.withValues(alpha: dark ? 0.20 : 0.14),
      primaryWash,
    );
    final selectedFill = Color.alphaBlend(
      primary.withValues(alpha: dark ? 0.24 : 0.18),
      primaryWash,
    );
    final selectedBorder = Color.alphaBlend(
      primary.withValues(alpha: dark ? 0.68 : 0.52),
      Colors.white.withValues(alpha: dark ? 0.10 : 0.60),
    );
    final selectedForeground = dark
        ? Color.lerp(primary, Colors.white, 0.4)!
        : Color.lerp(primary, Colors.black, 0.44)!;
    final unselectedForeground = Color.lerp(
      colors.foreground,
      colors.secondary,
      0.65,
    )!;
    final textBase =
        Theme.of(context).textTheme.bodyMedium ?? const TextStyle();
    final idlePosition = _effectivePosition.clamp(
      0.0,
      (widget.segments.length - 1).toDouble(),
    );
    final activeIndex = idlePosition.round().clamp(
      0,
      widget.segments.length - 1,
    );
    final innerHeight = math.max(0.0, widget.height - 4);

    final listenable = Listenable.merge([
      if (widget.position != null) widget.position!,
      if (widget.continuousPosition != null) widget.continuousPosition!,
      _selectionController,
      _releaseController,
    ]);

    Widget buildTabLabel(
      AppLiquidSegment segment, {
      required Color color,
      required bool selected,
    }) {
      final labelStyle = textBase.copyWith(
        color: color,
        fontSize: 14,
        height: 1.2,
        fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
      );
      if (segment.icon != null && segment.label.isNotEmpty) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconTheme.merge(
              data: IconThemeData(color: color, size: 18),
              child: segment.icon!,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                segment.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: labelStyle,
              ),
            ),
          ],
        );
      }
      if (segment.icon != null) {
        return IconTheme.merge(
          data: IconThemeData(color: color, size: 18),
          child: segment.icon!,
        );
      }
      return Text(
        segment.label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: labelStyle,
      );
    }

    Widget buildTab(int index) {
      final segment = widget.segments[index];
      final selected = index == activeIndex;
      final foreground = selected ? selectedForeground : unselectedForeground;
      return KeyedSubtree(
        key: _tabKeys[index],
        child: Semantics(
          container: true,
          button: true,
          selected: selected,
          label: segment.semanticLabel ?? segment.label,
          onTap: () => widget.onSelected(index),
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: () => widget.onSelected(index),
            child: SizedBox(
              height: innerHeight,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Center(
                  child: buildTabLabel(
                    segment,
                    color: foreground,
                    selected: selected,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    Widget buildContent(BuildContext context) {
      return AnimatedBuilder(
        animation: listenable,
        builder: (context, _) {
          final position = _effectivePosition.clamp(
            0.0,
            (widget.segments.length - 1).toDouble(),
          );
          final indicator = _indicatorRect(position);
          return Stack(
            key: _stackKey,
            clipBehavior: Clip.none,
            children: [
              if (indicator != null)
                Positioned(
                  key: const ValueKey('liquid-segmented-selected-indicator'),
                  left: indicator.left,
                  top: indicator.top,
                  width: indicator.width,
                  height: indicator.height,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: selectedFill,
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [selectedFillTop, selectedFill],
                        ),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: selectedBorder, width: 1),
                        boxShadow: [
                          BoxShadow(
                            color: primary.withValues(
                              alpha: dark ? 0.26 : 0.18,
                            ),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                            spreadRadius: -3,
                          ),
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: dark ? 0.28 : 0.06,
                            ),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                            spreadRadius: -2,
                          ),
                        ],
                      ),
                      child: CustomPaint(
                        painter: _LiquidCapsuleSheenPainter(dark: dark),
                      ),
                    ),
                  ),
                ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < widget.segments.length; i++) buildTab(i),
                ],
              ),
              if (widget.dragIndicator && indicator != null)
                Positioned(
                  left: indicator.left,
                  top: indicator.top,
                  width: indicator.width,
                  height: indicator.height,
                  child: RawGestureDetector(
                    behavior: HitTestBehavior.opaque,
                    excludeFromSemantics: true,
                    gestures: {
                      HorizontalDragGestureRecognizer:
                          GestureRecognizerFactoryWithHandlers<
                            HorizontalDragGestureRecognizer
                          >(
                            () {
                              // Captain of a team so the capsule drag beats
                              // the enclosing horizontal tab scroller while
                              // the pointer starts on the selected capsule.
                              final team = GestureArenaTeam();
                              final drag = HorizontalDragGestureRecognizer(
                                debugOwner: this,
                              )..team = team;
                              team.captain = drag;
                              return drag;
                            },
                            (instance) {
                              instance
                                ..onStart = _handleDragStart
                                ..onUpdate = _handleDragUpdate
                                ..onEnd = _handleDragEnd
                                ..onCancel = _handleDragCancel;
                            },
                          ),
                    },
                    child: const SizedBox.expand(),
                  ),
                ),
            ],
          );
        },
      );
    }

    return SwipeRegionMarker(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxTrackWidth = math.max(0.0, constraints.maxWidth);
          if (_lastMaxWidth != maxTrackWidth) {
            _lastMaxWidth = maxTrackWidth;
            _scheduleMeasure();
          }
          final maxContentWidth = math.max(
            0.0,
            maxTrackWidth - widget.padding.horizontal,
          );
          final Widget trackChild = ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxContentWidth),
            child: SingleChildScrollView(
              // Keep the horizontal track's offset isolated from any parent
              // PageStorage slot (AppTabBar stores the selected tab index in
              // the same page bucket).
              key: PageStorageKey<String>(
                'liquid-segmented-scroll:'
                '${widget.segments.map((segment) => segment.id ?? segment.label).join('|')}',
              ),
              controller: _scrollController,
              scrollDirection: Axis.horizontal,
              physics: const ClampingScrollPhysics(),
              child: buildContent(context),
            ),
          );
          return Align(
            alignment: AlignmentDirectional.centerStart,
            child: solidTrack
                ? DecoratedBox(
                    key: const ValueKey('liquid-segmented-track'),
                    decoration: BoxDecoration(
                      color: Color.alphaBlend(
                        scheme.onSurface.withValues(alpha: dark ? 0.12 : 0.08),
                        scheme.surface.withValues(alpha: dark ? 0.94 : 0.96),
                      ),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: scheme.outlineVariant.withValues(alpha: 0.6),
                      ),
                    ),
                    child: Padding(padding: widget.padding, child: trackChild),
                  )
                : GlassContainer(
                    key: const ValueKey('liquid-segmented-track'),
                    shape: const LiquidRoundedSuperellipse(borderRadius: 999),
                    quality: trackQuality,
                    padding: widget.padding,
                    child: trackChild,
                  ),
          );
        },
      ),
    );
  }
}

/// Soft top-edge specular sheen painted over the selected capsule.
///
/// Kept as a painter so the capsule keeps a single [DecoratedBox] carrying the
/// fill, gradient, rim and shadow values that theming and tests read.
class _LiquidCapsuleSheenPainter extends CustomPainter {
  const _LiquidCapsuleSheenPainter({required this.dark});

  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(size.height / 2),
    );
    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        stops: const [0.0, 0.55, 1.0],
        colors: [
          Colors.white.withValues(alpha: dark ? 0.10 : 0.42),
          Colors.white.withValues(alpha: 0),
          Colors.transparent,
        ],
      ).createShader(Offset.zero & size);
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(covariant _LiquidCapsuleSheenPainter oldDelegate) =>
      oldDelegate.dark != dark;
}
