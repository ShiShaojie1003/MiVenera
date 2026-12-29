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

  PaneActionEntry({
    required this.label,
    required this.icon,
    required this.onTap,
    this.miuixOverflow = false,
    this.enabled = true,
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
  final ValueNotifier<double> collapse;

  /// Index of the page in the hosting [NaviPane].
  final int pageIndex;

  static MiuixRollingHeaderScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MiuixRollingHeaderScope>();

  static ValueNotifier<double>? collapseOf(BuildContext context) =>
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
class MiuixRollingHeaderScrollListener extends StatelessWidget {
  const MiuixRollingHeaderScrollListener({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final collapse = MiuixRollingHeaderScope.collapseOf(context);
    if (collapse == null) return child;
    bool update(ScrollMetrics metrics, int depth) {
      if (depth != 0 || metrics.axis != Axis.vertical) return false;
      if (!metrics.hasPixels || !metrics.hasContentDimensions) return false;
      final next =
          (metrics.pixels / MiuixRollingHeaderDefaults.collapseDistance)
              .clamp(0.0, 1.0)
              .toDouble();
      if ((collapse.value - next).abs() > 0.0005) collapse.value = next;
      return false;
    }

    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (notification) =>
          update(notification.metrics, notification.depth),
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) =>
            update(notification.metrics, notification.depth),
        child: child,
      ),
    );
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
    super.key,
  });

  final List<PaneItemEntry> paneItems;

  final List<PaneActionEntry> paneActions;

  final Widget Function(int page) pageBuilder;

  final void Function(int index)? onPageChanged;

  final int initialPage;

  final NaviObserver observer;

  final GlobalKey<NavigatorState> navigatorKey;

  /// Extra blurred-header height, below the 56-pixel title row, for the given
  /// page. Pages place their own search field or glass filter chips directly
  /// under the title row; the gradient band extends behind them and fades out
  /// after [MiuixGradientBarDefaults.overhang]. Their content inset remains
  /// `topInset + barHeight`, so pages keep control over their first row.
  final double Function(int page)? miuixHeaderExtent;

  @override
  State<NaviPane> createState() => NaviPaneState();

  static NaviPaneState of(BuildContext context) {
    return context.findAncestorStateOfType<NaviPaneState>()!;
  }
}

typedef NaviItemTapListener = void Function(int);

class NaviPaneState extends State<NaviPane>
    with SingleTickerProviderStateMixin {
  bool _canPop = true;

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

  late AnimationController controller;

  final _naviItemTapListeners = <NaviItemTapListener>[];

  /// Per-page rolling-header progress (0 expanded, 1 collapsed).
  final Map<int, ValueNotifier<double>> _miuixHeaderCollapse = {};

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
  ValueNotifier<double> miuixHeaderCollapseFor(int page) =>
      _miuixHeaderCollapse.putIfAbsent(page, () => ValueNotifier<double>(0));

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
      controller.animateTo(target);
      animationTarget = target;
    }
  }

  @override
  Widget build(BuildContext context) {
    onRebuild(context);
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
                child: buildMainView(),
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

  Widget buildMainViewContent() {
    return widget.pageBuilder(currentPage);
  }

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
            animation: Listenable.merge([collapse, _miuixPageActionRevision]),
            builder: (context, _) {
              final t = collapse.value.clamp(0.0, 1.0).toDouble();
              final center = Offset.lerp(expandedCenter, collapsedCenter, t)!;
              // Pages publish their overflow entries during their own build,
              // after this header was first built, so the overflow button is
              // decided here where the revision notifier can reveal it.
              final showOverflow =
                  hasOverflow ||
                  (_miuixPageActionEntries[currentPage]?.isNotEmpty ?? false);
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

  Widget _buildMiuixTopActionButton(PaneActionEntry action) {
    return AppGlassCircleButton(
      key: ValueKey(
        action.icon == Icons.search
            ? 'miuix_top_search_button'
            : 'miuix_top_primary_button',
      ),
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
    return miuix.MiuixGlassNavigationBar(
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
            icon: Icon(
              i == currentPage
                  ? widget.paneItems[i].activeIcon
                  : widget.paneItems[i].icon,
              size: 24,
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
    return Material(
      color: Colors.transparent,
      child: Container(
        width:
            _kFoldedSideBarWidth +
            (_kSideBarWidth - _kFoldedSideBarWidth) * ((value - 2).clamp(0, 1)),
        height: double.infinity,
        decoration: BoxDecoration(
          // HyperOS sidebars sit on the same flat canvas as the main pages;
          // grouped nav rows below provide the surface hierarchy.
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
        child: Padding(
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
                    child: value == 3
                        ? Row(
                            children: [
                              buildAppLogo(),
                              const SizedBox(width: 10),
                              miuix.MiuixText(
                                'VeneraMi',
                                color: miuixColors.onSurface,
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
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
        ),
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
    return LayoutBuilder(
      builder: (context, constraints) {
        final navItems = List<Widget>.generate(
          widget.paneItems.length,
          (index) => _SideNaviWidget(
            enabled: currentPage == index,
            entry: widget.paneItems[index],
            showTitle: value == 3,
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
    required this.miuixStyle,
    super.key,
  });

  final bool enabled;

  final PaneItemEntry entry;

  final VoidCallback onTap;

  final bool showTitle;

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
          child: widget.showTitle
              ? Row(
                  children: [
                    icon,
                    const SizedBox(width: 12),
                    Expanded(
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
    required this.miuixStyle,
    super.key,
  });

  final PaneActionEntry entry;

  final bool showTitle;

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
            child: widget.showTitle
                ? Row(
                    children: [
                      icon,
                      const SizedBox(width: 12),
                      Expanded(
                        child: miuix.MiuixText(
                          widget.entry.label,
                          color: colors.onSurface,
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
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

class _NaviMainView extends StatefulWidget {
  const _NaviMainView({required this.state});

  final NaviPaneState state;

  @override
  State<_NaviMainView> createState() => _NaviMainViewState();
}

class _NaviMainViewState extends State<_NaviMainView>
    with SingleTickerProviderStateMixin {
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

  late final AnimationController _slideController;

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

  @override
  void initState() {
    super.initState();
    _slideController = AnimationController(
      vsync: this,
      duration: _pageSwitchDuration,
    )..addStatusListener(_handleSlideStatus);
    state.mainViewUpdateHandler = _handlePageUpdate;
    _pageIndex = state.currentPage;
    _railSlots[_pageIndex] = 0;
    _mountedPages.add(_pageIndex);
  }

  @override
  void didUpdateWidget(covariant _NaviMainView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state != widget.state) {
      if (oldWidget.state.mainViewUpdateHandler == _handlePageUpdate) {
        oldWidget.state.mainViewUpdateHandler = null;
      }
      state.mainViewUpdateHandler = _handlePageUpdate;
      _snapToPage(state.currentPage);
    }
  }

  @override
  void dispose() {
    if (state.mainViewUpdateHandler == _handlePageUpdate) {
      state.mainViewUpdateHandler = null;
    }
    _slideController.dispose();
    super.dispose();
  }

  /// Tab taps arrive here (via [NaviPaneState.updatePage]) after the pane's
  /// target page has changed.
  void _handlePageUpdate() {
    if (!mounted) return;
    final target = state.currentPage;
    if (target == _pageIndex) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      setState(() => _snapToPage(target));
      return;
    }
    var animate = false;
    setState(() {
      animate = _prepareSlide(target);
    });
    if (animate) _startSlide();
  }

  void _ensurePageWidget(int index) {
    if (_pageWidgets.containsKey(index)) return;
    // `buildMainViewContent()` always builds the pane's current target, so
    // the widget must be captured the moment the tab becomes that target.
    assert(index == state.currentPage);
    _mountedPages.add(index);
    _pageWidgets[index] = state.buildMainViewContent();
  }

  /// Current viewport offset in rail slots, expressed in page widths.
  double get _currentRailOffset {
    if (_fromOffset == _toOffset) return _toOffset;
    final t = _pageSwitchCurve.transform(_slideController.value);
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

  void _startSlide() {
    _slideController.duration = _slideDuration;
    _slideController.forward(from: 0);
  }

  void _handleSlideStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || !mounted) return;
    // Settle exactly on the target: keep only its layer on the rail, centered,
    // and mark every other visited page offstage (still mounted).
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
      child: MiuixRollingHeaderScope(
        collapse: state.miuixHeaderCollapseFor(index),
        pageIndex: index,
        child: page,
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
    final rawContent = SizedBox.expand(
      child: ClipRect(
        child: AnimatedBuilder(
          animation: _slideController,
          builder: (context, _) => _buildPageStack(context, reduceMotion),
        ),
      ),
    );

    // Plain MaterialApp harnesses/tests can opt into the Miuix style without
    // installing MiuixTheme; only take the glass overlay path when the theme
    // data is actually available.
    if (isMiuixStyle &&
        shouldShowAppBar &&
        miuix.MiuixTheme.maybeOf(context) != null) {
      final colors = miuix.MiuixTheme.of(context).colors;
      final mediaQuery = MediaQuery.of(context);
      final topInset = mediaQuery.padding.top;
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
      return Stack(
        children: [
          Positioned.fill(
            child: MediaQuery(
              data: contentMediaQuery,
              child: _MiuixOverlayScope(
                active: true,
                child: ColoredBox(color: colors.surface, child: rawContent),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: AnimatedBuilder(
              animation: state.miuixHeaderCollapseFor(state.currentPage),
              // The foreground window is independent of the band height and
              // keeps the full action-row + title extent so the rolling title
              // never gets clipped while the band shrinks.
              child: state.buildMiuixTop(),
              builder: (context, child) {
                final collapse = state
                    .miuixHeaderCollapseFor(state.currentPage)
                    .value
                    .clamp(0.0, 1.0)
                    .toDouble();
                // Expanded: status bar + action row + title band + the page's
                // own capsule row. Collapsed: the title band folds away as
                // the page capsule rises by the same 56dp, so the band keeps
                // only the action row plus that page's capsule height.
                final bandExtent =
                    MiuixGradientBarDefaults.barHeight +
                    MiuixRollingHeaderDefaults.titleExtent * (1 - collapse) +
                    state.currentMiuixHeaderExtent;
                return MiuixGradientTopBar(
                  color: colors.surface,
                  topInset: topInset,
                  extent: bandExtent,
                  childHeight:
                      MiuixGradientBarDefaults.barHeight +
                      MiuixRollingHeaderDefaults.titleExtent,
                  child: child!,
                );
              },
            ),
          ),
          Positioned(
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
                    child: Stack(
                      // Keep the panel shadow visible outside the capsule.
                      clipBehavior: Clip.none,
                      children: [
                        // A real-time blur covers only the small capsule area
                        // instead of capturing the whole page every frame.
                        Positioned.fill(
                          child: IgnorePointer(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(999),
                              child: BackdropFilter(
                                key: const ValueKey('miuix-nav-capsule-blur'),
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
                  ),
                ),
              ),
            ),
          ),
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
