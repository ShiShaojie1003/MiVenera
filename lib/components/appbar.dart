part of 'components.dart';

class Appbar extends StatefulWidget implements PreferredSizeWidget {
  const Appbar({
    required this.title,
    this.leading,
    this.actions,
    this.backgroundColor,
    this.style = AppbarStyle.blur,
    super.key,
  });

  final Widget title;

  final Widget? leading;

  final List<Widget>? actions;

  final Color? backgroundColor;

  final AppbarStyle style;

  @override
  State<Appbar> createState() => _AppbarState();

  @override
  Size get preferredSize => const Size.fromHeight(56);
}

class _AppbarState extends State<Appbar> {
  ScrollNotificationObserverState? _scrollNotificationObserver;

  /// Continuous scroll-under progress (0..1) used to interpolate blur and
  /// elevation instead of switching them with a boolean.
  double _scrollUnderProgress = 0.0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scrollNotificationObserver?.removeListener(_handleScrollNotification);
    _scrollNotificationObserver = ScrollNotificationObserver.maybeOf(context);
    _scrollNotificationObserver?.addListener(_handleScrollNotification);
  }

  @override
  void dispose() {
    if (_scrollNotificationObserver != null) {
      _scrollNotificationObserver!.removeListener(_handleScrollNotification);
      _scrollNotificationObserver = null;
    }
    super.dispose();
  }

  void _handleScrollNotification(ScrollNotification notification) {
    if (notification is! ScrollMetricsNotification &&
        notification is! ScrollUpdateNotification) {
      return;
    }
    if (!defaultScrollNotificationPredicate(notification)) return;
    final ScrollMetrics metrics = notification.metrics;
    double? extent;
    switch (metrics.axisDirection) {
      case AxisDirection.up:
        extent = metrics.extentAfter;
      case AxisDirection.down:
        extent = metrics.extentBefore;
      case AxisDirection.right:
      case AxisDirection.left:
        return;
    }
    final next = (extent / MiuixRollingHeaderDefaults.collapseDistance)
        .clamp(0.0, 1.0)
        .toDouble();
    if ((next - _scrollUnderProgress).abs() <= 0.005) return;
    setState(() => _scrollUnderProgress = next);
  }

  @override
  Widget build(BuildContext context) {
    final overlay = _MiuixOverlayScope.of(context);
    final backgroundColor =
        widget.backgroundColor ??
        Theme.of(context).appBarTheme.backgroundColor ??
        context.colorScheme.surface;
    final row = _buildAppBarRow(
      context,
      leading:
          widget.leading ??
          (isLiquidGlassStyle
              ? AppGlassCircleButton(
                  icon: Icons.arrow_back,
                  tooltip: "Back".tl,
                  size: 40,
                  iconSize: 20,
                  onPressed: () => Navigator.maybePop(context),
                )
              : Tooltip(
                  message: "Back".tl,
                  child: IconButton(
                    icon: const Icon(Icons.arrow_back),
                    onPressed: () => Navigator.maybePop(context),
                  ),
                )),
      title: widget.title,
      actions: widget.actions,
    );
    if (overlay) {
      return SizedBox(
        height: _kAppBarHeight + context.padding.top,
        child: Align(
          alignment: Alignment.bottomCenter,
          child: SizedBox(
            height: _kAppBarHeight,
            child: Material(color: backgroundColor, elevation: 0, child: row),
          ),
        ),
      );
    }
    if (isMiuixStyle) {
      // Use the same progressive blur + tint fade as the main pages for the
      // Miuix top bar too. A solid BlurEffect bar leaves a hard horizontal
      // seam at its bottom edge on comic details and other pushed pages.
      final controls = isLiquidGlassStyle
          ? InheritedGlassSurfaceStyle(
              surfaceStyle: GlassSurfaceStyle.solid,
              child: row,
            )
          : row;
      final body = Padding(
        padding: EdgeInsets.only(top: context.padding.top),
        child: controls,
      );
      return SizedBox(
        height: _kAppBarHeight + context.padding.top,
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: [
            IgnorePointer(
              child: MiuixGradientBarBackdrop(
                color: backgroundColor,
                progress: _scrollUnderProgress,
              ),
            ),
            Material(type: MaterialType.transparency, child: body),
          ],
        ),
      );
    }
    final Widget content = Container(
      decoration: BoxDecoration(
        color:
            widget.backgroundColor ??
            Theme.of(context).appBarTheme.backgroundColor ??
            context.colorScheme.surface.toOpacity(0.86),
      ),
      height: _kAppBarHeight + context.padding.top,
      child: row,
    ).paddingTop(context.padding.top);
    if (widget.style == AppbarStyle.shadow) {
      return Material(
        color: backgroundColor,
        elevation: 2 * _scrollUnderProgress,
        child: content,
      );
    } else {
      return BlurEffect(blur: 15 * _scrollUnderProgress, child: content);
    }
  }
}

enum AppbarStyle { blur, shadow }

class SliverAppbar extends StatelessWidget {
  const SliverAppbar({
    super.key,
    required this.title,
    this.leading,
    this.actions,
    this.radius = 0,
    this.style = AppbarStyle.blur,
  });

  final Widget? leading;

  final Widget title;

  final List<Widget>? actions;

  final double radius;

  final AppbarStyle style;

  @override
  Widget build(BuildContext context) {
    return SliverPersistentHeader(
      pinned: true,
      delegate: _MySliverAppBarDelegate(
        leading: leading,
        title: title,
        actions: actions,
        topPadding: MediaQuery.paddingOf(context).top,
        radius: radius,
        style: style,
      ),
    );
  }
}

const _kAppBarHeight = 52.0;

Widget _buildAppBarRow(
  BuildContext context, {
  required Widget? leading,
  required Widget title,
  required List<Widget>? actions,
}) {
  return Row(
    children: [
      const SizedBox(width: 8),
      leading ?? const SizedBox(),
      const SizedBox(width: 16),
      Expanded(
        child: DefaultTextStyle(
          style: DefaultTextStyle.of(context).style.copyWith(fontSize: 20),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          child: title,
        ),
      ),
      ...?actions,
      const SizedBox(width: 8),
    ],
  );
}

class _MySliverAppBarDelegate extends SliverPersistentHeaderDelegate {
  final Widget? leading;

  final Widget title;

  final List<Widget>? actions;

  final double topPadding;

  final double radius;

  final AppbarStyle style;

  _MySliverAppBarDelegate({
    this.leading,
    required this.title,
    this.actions,
    required this.topPadding,
    this.radius = 0,
    this.style = AppbarStyle.blur,
  });

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final row = _buildAppBarRow(
      context,
      leading:
          leading ??
          (Navigator.of(context).canPop()
              ? (isLiquidGlassStyle
                    ? AppGlassCircleButton(
                        icon: Icons.arrow_back,
                        tooltip: "Back".tl,
                        size: 40,
                        iconSize: 20,
                        onPressed: () => Navigator.maybePop(context),
                      )
                    : Tooltip(
                        message: "Back".tl,
                        child: IconButton(
                          icon: const Icon(Icons.arrow_back),
                          onPressed: () => Navigator.maybePop(context),
                        ),
                      ))
              : const SizedBox()),
      title: title,
      actions: actions,
    );
    if (_MiuixOverlayScope.of(context)) {
      final color =
          Theme.of(context).appBarTheme.backgroundColor ??
          context.colorScheme.surface;
      return SizedBox.expand(
        child: Align(
          alignment: Alignment.bottomCenter,
          child: SizedBox(
            height: _kAppBarHeight,
            child: Material(color: color, elevation: 0, child: row),
          ),
        ),
      );
    }
    var body = Padding(
      padding: EdgeInsets.only(top: topPadding),
      child: row,
    );

    if (isMiuixStyle) {
      final glassColor =
          Theme.of(context).appBarTheme.backgroundColor ??
          context.colorScheme.surface;
      // Keep the comic-details top bar borderless and visually continuous with
      // the body in both Miuix and Liquid Glass modes. The backdrop fades to
      // transparent instead of ending on a solid rectangle; interactive
      // controls stay in a solid scope for Liquid Glass to avoid nesting.
      final controls = isLiquidGlassStyle
          ? InheritedGlassSurfaceStyle(
              surfaceStyle: GlassSurfaceStyle.solid,
              child: body,
            )
          : body;
      return SizedBox.expand(
        child: Stack(
          fit: StackFit.expand,
          children: [
            IgnorePointer(
              child: MiuixGradientBarBackdrop(
                color: glassColor,
                progress: overlapsContent ? 1.0 : 0.0,
              ),
            ),
            Material(
              type: MaterialType.transparency,
              borderRadius: BorderRadius.circular(radius),
              child: controls,
            ),
          ],
        ),
      );
    }
    if (style == AppbarStyle.blur) {
      return SizedBox.expand(
        child: BlurEffect(
          blur: 15,
          child: Material(
            color:
                Theme.of(context).appBarTheme.backgroundColor ??
                context.colorScheme.surface.toOpacity(0.86),
            elevation: 0,
            borderRadius: BorderRadius.circular(radius),
            child: body,
          ),
        ),
      );
    } else {
      return SizedBox.expand(
        child: Material(
          color:
              Theme.of(context).appBarTheme.backgroundColor ??
              context.colorScheme.surface,
          elevation: shrinkOffset == 0 ? 0 : 2,
          borderRadius: BorderRadius.circular(radius),
          child: body,
        ),
      );
    }
  }

  @override
  double get maxExtent => _kAppBarHeight + topPadding;

  @override
  double get minExtent => _kAppBarHeight + topPadding;

  @override
  bool shouldRebuild(SliverPersistentHeaderDelegate oldDelegate) {
    return oldDelegate is! _MySliverAppBarDelegate ||
        leading != oldDelegate.leading ||
        title != oldDelegate.title ||
        actions != oldDelegate.actions ||
        topPadding != oldDelegate.topPadding ||
        radius != oldDelegate.radius ||
        style != oldDelegate.style;
  }
}

class AppTabBar extends StatefulWidget {
  const AppTabBar({
    super.key,
    this.controller,
    required this.tabs,
    this.actionButton,
    this.trailing,
    this.withUnderLine = true,
  });

  final TabController? controller;

  final List<Tab> tabs;

  final Widget? actionButton;

  /// A fixed action shown after the horizontally scrollable tabs.
  final Widget? trailing;

  final bool withUnderLine;

  @override
  State<AppTabBar> createState() => _AppTabBarState();
}

class _AppTabBarState extends State<AppTabBar> {
  late TabController _controller;

  static const _kTabHeight = 48.0;

  static const tabPadding = EdgeInsets.symmetric(horizontal: 6, vertical: 6);

  static const tabRadius = 8.0;

  _IndicatorPainter? painter;

  var scrollController = ScrollController();

  TabController? _controllerWithListener;

  Animation<double>? _tabAnimation;

  var tabBarKey = GlobalKey();

  var scrollViewportKey = GlobalKey();

  var offsets = <double>[];

  @override
  void dispose() {
    _tabAnimation?.removeListener(onTabChanged);
    scrollController.dispose();
    super.dispose();
  }

  PageStorageBucket get bucket => PageStorage.of(context);

  /// Explicit storage slot for the selected-tab index.
  ///
  /// Writing the index through the context-derived identifier collided with
  /// child scrollables that share the tab bar's PageStorageKey chain (most
  /// notably the liquid segmented track's horizontal [SingleChildScrollView]).
  /// A [ScrollPosition] then read that `int` as `double?` and threw inside
  /// `restoreScrollOffset`, replacing the Discover/Categories content with the
  /// app's error widget. A plain string identifier can never equal a
  /// [PageStorageKey] chain identifier.
  String? get _storageIdentifier {
    final parts = <String>[];
    final key = widget.key;
    if (key is PageStorageKey) {
      parts.add('${key.value}');
    }
    context.visitAncestorElements((element) {
      final ancestorKey = element.widget.key;
      if (ancestorKey is PageStorageKey) {
        parts.add('${ancestorKey.value}');
      }
      return true;
    });
    if (parts.isEmpty) return null;
    return 'app_tab_bar::${parts.join('/')}::${widget.tabs.length}';
  }

  @override
  void didChangeDependencies() {
    _setController(widget.controller ?? DefaultTabController.of(context));
    initPainter();
    super.didChangeDependencies();
    final storageId = _storageIdentifier;
    final stored = storageId == null
        ? null
        : bucket.readState(context, identifier: storageId);
    if (stored is int &&
        stored != _controller.index &&
        stored >= 0 &&
        stored < widget.tabs.length) {
      _controller.index = stored;
    }
  }

  @override
  void didUpdateWidget(covariant AppTabBar oldWidget) {
    if (widget.controller != oldWidget.controller) {
      _setController(widget.controller ?? DefaultTabController.of(context));
      initPainter();
    }
    super.didUpdateWidget(oldWidget);
  }

  void _setController(TabController controller) {
    var animation = controller.animation;
    if (_controllerWithListener == controller && _tabAnimation == animation) {
      return;
    }
    _tabAnimation?.removeListener(onTabChanged);
    _controller = controller;
    _controllerWithListener = controller;
    _tabAnimation = animation;
    _tabAnimation?.addListener(onTabChanged);
  }

  void initPainter() {
    var old = painter;
    painter = _IndicatorPainter(
      controller: _controller,
      color: context.colorScheme.primary,
      padding: tabPadding,
      radius: tabRadius,
    );
    if (old != null && old.offsets != null && old.itemHeight != null) {
      painter!.update(old.offsets!, old.itemHeight!);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (isMiuixStyle) {
      // Each Miuix pill listens to the controller itself and only rebuilds
      // when its selected state flips. Wrapping the whole row in an
      // AnimatedBuilder rebuilt every pill (and its glass layer) on every
      // animation tick while switching sources.
      return buildMiuixTabBar(context, null);
    }
    return AnimatedBuilder(
      animation: _controller.animation ?? _controller,
      builder: buildTabBar,
    );
  }

  void _tabLayoutCallback(List<double> offsets, double itemHeight) {
    painter!.update(offsets, itemHeight);
    this.offsets = offsets;
  }

  Widget buildTabBar(BuildContext context, Widget? _) {
    var scrollable = SmoothScrollProvider(
      controller: scrollController,
      builder: (context, controller, physics) {
        return SingleChildScrollView(
          key: const PageStorageKey('scroll'),
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.zero,
          controller: controller,
          physics: physics is BouncingScrollPhysics
              ? const ClampingScrollPhysics()
              : physics,
          child: CustomPaint(
            painter: painter,
            child: _TabRow(
              callback: _tabLayoutCallback,
              children: List.generate(widget.tabs.length, buildTab)
                ..addIfNotNull(widget.actionButton?.padding(tabPadding)),
            ),
          ).paddingHorizontal(4),
        );
      },
    );
    Widget child;
    if (widget.trailing == null) {
      child = SizedBox(
        key: scrollViewportKey,
        width: double.infinity,
        child: scrollable,
      );
    } else {
      child = Row(
        children: [
          Expanded(key: scrollViewportKey, child: scrollable),
          Container(
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(
                  color: context.colorScheme.outlineVariant,
                  width: 0.6,
                ),
              ),
            ),
            child: widget.trailing,
          ),
        ],
      );
    }
    return Container(
      key: tabBarKey,
      height: _kTabHeight,
      width: double.infinity,
      decoration: widget.withUnderLine
          ? BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: context.colorScheme.outlineVariant,
                  width: 0.6,
                ),
              ),
            )
          : null,
      child: widget.tabs.isEmpty ? const SizedBox() : child,
    );
  }

  /// HyperOS 4 style: a horizontally scrollable row of frosted glass pill
  /// chips with an optional circular glass trailing action.
  Widget buildMiuixTabBar(BuildContext context, Widget? _) {
    if (isLiquidGlassStyle) {
      return buildLiquidGlassTabBar(context);
    }
    final hasTrailing = widget.trailing != null;
    final scrollable = SmoothScrollProvider(
      controller: scrollController,
      builder: (context, controller, physics) {
        return SingleChildScrollView(
          key: const PageStorageKey('scroll'),
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.only(left: 12, right: hasTrailing ? 4 : 12),
          controller: controller,
          physics: physics is BouncingScrollPhysics
              ? const ClampingScrollPhysics()
              : physics,
          child: _TabRow(
            callback: _tabLayoutCallback,
            children: [
              for (var i = 0; i < widget.tabs.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: _MiuixGlassTabChip(
                    key: ValueKey('miuix-tab-${widget.tabs[i].key ?? i}'),
                    index: i,
                    controller: _controller,
                    tab: widget.tabs[i],
                    onTap: () => onTabClicked(i),
                  ),
                ),
            ],
          ),
        );
      },
    );
    Widget child;
    if (!hasTrailing) {
      child = SizedBox(
        key: scrollViewportKey,
        width: double.infinity,
        child: scrollable,
      );
    } else {
      child = Row(
        children: [
          Expanded(key: scrollViewportKey, child: scrollable),
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: widget.trailing,
            ),
          ),
        ],
      );
    }
    return SizedBox(
      key: tabBarKey,
      height: _kTabHeight,
      width: double.infinity,
      child: widget.tabs.isEmpty ? const SizedBox() : child,
    );
  }

  /// Liquid Glass source/category switcher.
  ///
  /// The package segmented control owns the indicator drag, jelly stretch and
  /// press lens. Only the selected index is bridged to TabController, so the
  /// expensive glass layer is not rebuilt by the surrounding page animation.
  Widget buildLiquidGlassTabBar(BuildContext context) {
    final hasTrailing = widget.trailing != null;
    final segments = [
      for (final tab in widget.tabs)
        AppLiquidSegment(
          label: tab.text ?? '',
          icon: tab.icon,
          id: tab.key,
          semanticLabel: tab.text,
        ),
    ];
    if (segments.isEmpty) return const SizedBox.shrink();
    final selectedIndex = _controller.index
        .clamp(0, segments.length - 1)
        .toInt();
    final control = AppLiquidSegmentedTabs(
      key: const ValueKey('liquid-glass-tab-segmented-control'),
      segments: segments,
      selectedIndex: selectedIndex,
      position: _controller.animation,
      onSelected: onTabClicked,
      height: _kTabHeight,
      scrollController: scrollController,
    );
    // Align gives the control loose width constraints so a short tab list
    // shrinks the glass track to its content instead of leaving an empty tail.
    Widget child = SizedBox(
      key: scrollViewportKey,
      height: _kTabHeight,
      child: Align(alignment: Alignment.centerLeft, child: control),
    );
    if (hasTrailing) {
      child = Row(
        children: [
          Expanded(child: child),
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: widget.trailing,
            ),
          ),
        ],
      );
    }
    return SizedBox(
      key: tabBarKey,
      height: _kTabHeight,
      width: double.infinity,
      child: child,
    );
  }

  int? previousIndex;

  void onTabChanged() {
    if (!mounted) {
      return;
    }
    final int i = _controller.index;
    if (i == previousIndex) {
      return;
    }
    previousIndex = i;
    final storageId = _storageIdentifier;
    if (storageId != null) {
      bucket.writeState(context, i, identifier: storageId);
    }
    // AppLiquidSegmentedTabs receives a stable selectedIndex alongside the
    // TabController animation. Rebuild only when the settled index changes so
    // tab colors and semantics stay current without rebuilding the glass track
    // on every animation tick.
    if (isLiquidGlassStyle) {
      setState(() {});
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _controller.index != i) {
        return;
      }
      updateScrollOffset(i);
    });
  }

  void updateScrollOffset(int i) {
    if (!mounted ||
        i < 0 ||
        i + 1 >= offsets.length ||
        !scrollController.hasClients) {
      return;
    }
    final tabBarContext =
        scrollViewportKey.currentContext ?? tabBarKey.currentContext;
    final renderObject = tabBarContext?.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) {
      return;
    }
    // try to scroll to center the tab
    final double tabLeft = offsets[i];
    final double tabRight = offsets[i + 1];
    final double tabWidth = tabRight - tabLeft;
    final double tabCenter = tabLeft + tabWidth / 2;
    final double tabBarWidth = renderObject.size.width;
    double scrollOffset = tabCenter - tabBarWidth / 2;
    if (scrollOffset == scrollController.offset) {
      return;
    }
    scrollOffset = scrollOffset.clamp(
      0.0,
      scrollController.position.maxScrollExtent,
    );
    scrollController.animateTo(
      scrollOffset,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeInOut,
    );
  }

  void onTabClicked(int i) {
    _controller.animateTo(i);
  }

  Widget buildTab(int i) {
    return InkWell(
      onTap: () => onTabClicked(i),
      borderRadius: BorderRadius.circular(tabRadius),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: DefaultTextStyle(
          style: DefaultTextStyle.of(context).style.copyWith(
            color: i == _controller.animation?.value.round()
                ? context.colorScheme.primary
                : context.colorScheme.onSurface,
            fontWeight: FontWeight.w500,
          ),
          child: widget.tabs[i],
        ),
      ),
    ).padding(tabPadding);
  }
}

class TabPageSelectorItem {
  const TabPageSelectorItem({
    required this.label,
    this.subtitle,
    this.searchTerms = '',
  });

  final String label;

  final String? subtitle;

  final String searchTerms;
}

/// Opens the shared source selector panel for a tab controller.
///
/// A selected item is applied to [controller]; choosing manage invokes
/// [onManage] without changing the selected tab. Returns after the panel is
/// closed and any pending action has been dispatched.
Future<void> showTabPageSelector(
  BuildContext context, {
  required TabController controller,
  required List<TabPageSelectorItem> items,
  VoidCallback? onManage,
}) async {
  if (items.isEmpty) {
    return;
  }
  var selectedIndex = controller.index;
  if (selectedIndex < 0 || selectedIndex >= items.length) {
    selectedIndex = 0;
  }
  var applied = false;
  void apply(Object? result) {
    if (applied) return;
    if (result is int && result >= 0 && result < controller.length) {
      applied = true;
      controller.animateTo(result);
    } else if (result == _TabPageSelectorAction.manage) {
      applied = true;
      onManage?.call();
    }
  }

  if (isMiuixStyle) {
    // In Miuix the source selector is a secondary page like every other
    // full-screen menu: push it with the shared side-push transition and
    // predictive back instead of a fading dialog route. Apply the chosen
    // source as soon as the row is tapped so switching does not wait for the
    // outgoing transition before loading the new page.
    final result = await context.to<Object?>(
      () => _TabPageSelectorPanel(
        items: items,
        selectedIndex: selectedIndex,
        canManage: onManage != null,
        onSelect: apply,
        popRoot: false,
      ),
    );
    if (!context.mounted) return;
    apply(result);
  } else {
    final result = await showPopUpWidget<Object?>(
      context,
      _TabPageSelectorPanel(
        items: items,
        selectedIndex: selectedIndex,
        canManage: onManage != null,
      ),
    );
    if (!context.mounted) return;
    apply(result);
  }
}

class TabPageSelectorButton extends StatelessWidget {
  const TabPageSelectorButton({
    super.key,
    required this.controller,
    required this.items,
    this.onManage,
  });

  final TabController controller;

  final List<TabPageSelectorItem> items;

  final VoidCallback? onManage;

  Future<void> _openSelector(BuildContext context) async {
    await showTabPageSelector(
      context,
      controller: controller,
      items: items,
      onManage: onManage,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (isMiuixStyle) {
      return AppGlassCircleButton(
        icon: Icons.format_list_bulleted_rounded,
        tooltip: 'Select Source'.tl,
        onPressed: items.isEmpty ? null : () => _openSelector(context),
        size: 42,
        iconSize: 21,
        enabled: items.isNotEmpty,
      );
    }
    return SizedBox.square(
      dimension: _AppTabBarState._kTabHeight,
      child: IconButton(
        tooltip: 'Select Source'.tl,
        icon: const Icon(Icons.format_list_bulleted_rounded),
        onPressed: items.isEmpty ? null : () => _openSelector(context),
      ),
    );
  }
}

/// One Miuix glass pill in [AppTabBar].
///
/// It subscribes to the shared controller animation and only calls [setState]
/// when the rounded selection flips, so a source switch does not rebuild every
/// pill on every frame. The pill intentionally skips [BackdropFilter] blur: its
/// nearly opaque glass fill and rim carry the look while avoiding one backdrop
/// capture per source pill on every frame.
class _MiuixGlassTabChip extends StatefulWidget {
  const _MiuixGlassTabChip({
    super.key,
    required this.index,
    required this.controller,
    required this.tab,
    required this.onTap,
  });

  final int index;
  final TabController controller;
  final Tab tab;
  final VoidCallback onTap;

  @override
  State<_MiuixGlassTabChip> createState() => _MiuixGlassTabChipState();
}

class _MiuixGlassTabChipState extends State<_MiuixGlassTabChip> {
  Animation<double>? _animation;
  late bool _selected;

  bool _resolveSelected() {
    final animation = widget.controller.animation;
    final current = animation?.value.round() ?? widget.controller.index;
    return widget.index == current;
  }

  @override
  void initState() {
    super.initState();
    _selected = _resolveSelected();
    _animation = widget.controller.animation;
    _animation?.addListener(_handleAnimation);
  }

  @override
  void didUpdateWidget(covariant _MiuixGlassTabChip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _animation?.removeListener(_handleAnimation);
      _animation = widget.controller.animation;
      _animation?.addListener(_handleAnimation);
    }
    final next = _resolveSelected();
    if (next != _selected) {
      _selected = next;
    }
  }

  void _handleAnimation() {
    final next = _resolveSelected();
    if (next == _selected) return;
    setState(() => _selected = next);
  }

  @override
  void dispose() {
    _animation?.removeListener(_handleAnimation);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selected;
    final colors = AppGlassColors.of(context);
    final tab = widget.tab;
    final foreground = selected
        ? colors.chipSelectedForeground
        : colors.foreground;

    // Keep a real [Tab] in the tree for a text-only tab so the public widget
    // structure (and callers looking up `Tab` widgets) stays intact, but let
    // the chip's [DefaultTextStyle] drive its color and weight.
    final Widget label;
    if (tab.icon == null && tab.text != null) {
      label = SizedBox(
        height: 20,
        child: Tab(key: tab.key, text: tab.text, height: 20),
      );
    } else if (tab.child != null) {
      label = tab.child!;
    } else if (tab.icon != null && tab.text == null) {
      label = IconTheme.merge(
        data: IconThemeData(size: 18, color: foreground),
        child: tab.icon!,
      );
    } else {
      label = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (tab.icon != null)
            IconTheme.merge(
              data: IconThemeData(size: 18, color: foreground),
              child: tab.icon!,
            ),
          if (tab.icon != null && tab.text != null) const SizedBox(width: 6),
          if (tab.text != null) Text(tab.text!),
        ],
      );
    }

    if (isLiquidGlassStyle) {
      // One shader-glass pill per source tab without BackdropFilter blur.
      return GlassButton.custom(
        onTap: widget.onTap,
        isSelected: selected,
        shape: const LiquidRoundedSuperellipse(borderRadius: 1000),
        style: selected ? GlassButtonStyle.prominent : GlassButtonStyle.filled,
        tintColor: selected ? colors.chipSelectedBackground : null,
        quality: liquidGlassControlQuality(context),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 36),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                DefaultTextStyle(
                  style: DefaultTextStyle.of(context).style.copyWith(
                    color: foreground,
                    fontSize: 14,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    height: 1.2,
                  ),
                  child: label,
                ),
              ],
            ),
          ),
        ),
      );
    }

    return AppGlassSurface(
      borderRadius: BorderRadius.circular(999),
      selected: selected,
      tint: selected ? colors.chipSelectedBackground : null,
      borderColor: selected ? colors.chipSelectedBorder : null,
      blur: 0,
      padding: EdgeInsets.zero,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: widget.onTap,
          customBorder: const StadiumBorder(),
          overlayColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.pressed)) {
              return foreground.withValues(alpha: 0.12);
            }
            if (states.contains(WidgetState.hovered)) {
              return foreground.withValues(alpha: 0.06);
            }
            return null;
          }),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 36),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DefaultTextStyle(
                    style: DefaultTextStyle.of(context).style.copyWith(
                      color: foreground,
                      fontSize: 14,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      height: 1.2,
                    ),
                    child: label,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum _TabPageSelectorAction { manage }

class _TabPageSelectorPanel extends StatefulWidget {
  const _TabPageSelectorPanel({
    required this.items,
    required this.selectedIndex,
    required this.canManage,
    this.onSelect,
    this.popRoot = true,
  });

  final List<TabPageSelectorItem> items;

  final int selectedIndex;

  final bool canManage;

  final ValueChanged<Object?>? onSelect;

  /// Whether the panel lives on the root navigator (legacy popup) instead of
  /// the nearest navigator (Miuix side-push page).
  final bool popRoot;

  @override
  State<_TabPageSelectorPanel> createState() => _TabPageSelectorPanelState();
}

class _TabPageSelectorPanelState extends State<_TabPageSelectorPanel> {
  static const _itemExtent = 64.0;

  late final TextEditingController searchController;

  late final ScrollController scrollController;

  var query = '';

  @override
  void initState() {
    super.initState();
    searchController = TextEditingController();
    final initialOffset = widget.selectedIndex * _itemExtent - _itemExtent;
    scrollController = ScrollController(
      initialScrollOffset: initialOffset > 0 ? initialOffset : 0,
    );
  }

  @override
  void dispose() {
    searchController.dispose();
    scrollController.dispose();
    super.dispose();
  }

  List<int> get filteredIndexes {
    final normalizedQuery = query.trim().toLowerCase();
    if (normalizedQuery.isEmpty) {
      return List.generate(widget.items.length, (index) => index);
    }
    return List.generate(widget.items.length, (index) => index).where((index) {
      final item = widget.items[index];
      return item.label.toLowerCase().contains(normalizedQuery) ||
          (item.subtitle?.toLowerCase().contains(normalizedQuery) ?? false) ||
          item.searchTerms.toLowerCase().contains(normalizedQuery);
    }).toList();
  }

  void updateQuery(String value) {
    setState(() {
      query = value;
    });
    if (scrollController.hasClients) {
      scrollController.jumpTo(0);
    }
  }

  void closeWith(Object result) {
    if (result is int) widget.onSelect?.call(result);
    Navigator.of(context, rootNavigator: widget.popRoot).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final indexes = filteredIndexes;
    return PopUpWidgetScaffold(
      title: 'Select Source'.tl,
      tailing: [
        if (widget.canManage)
          TextButton.icon(
            icon: const Icon(Icons.tune_rounded),
            label: Text('Manage'.tl),
            onPressed: () => closeWith(_TabPageSelectorAction.manage),
          ),
      ],
      body: Material(
        color: context.colorScheme.surface,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
              child: AppSearchField(
                controller: searchController,
                hintText: 'Search Sources'.tl,
                // Let the selector panel finish opening before the keyboard
                // animates in; autofocus made every open stutter behind a
                // resizing IME and an animating route.
                autofocus: false,
                onChanged: updateQuery,
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '${'Enabled'.tl} ${widget.items.length}',
                style: ts.s12.withColor(context.colorScheme.onSurfaceVariant),
              ).paddingHorizontal(16).paddingVertical(6),
            ),
            Expanded(
              child: ClipRect(
                child: indexes.isEmpty
                    ? Center(
                        child: Text(
                          'No matching items'.tl,
                          style: ts.withColor(
                            context.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    : ListView.builder(
                        controller: scrollController,
                        itemExtent: _itemExtent,
                        padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                        itemCount: indexes.length,
                        itemBuilder: (context, visibleIndex) {
                          final index = indexes[visibleIndex];
                          final item = widget.items[index];
                          final selected = index == widget.selectedIndex;
                          return ListTile(
                            selected: selected,
                            selectedTileColor:
                                context.colorScheme.secondaryContainer,
                            selectedColor:
                                context.colorScheme.onSecondaryContainer,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                            title: Text(
                              item.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: item.subtitle == null
                                ? null
                                : Text(
                                    item.subtitle!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                            trailing: selected
                                ? const Icon(Icons.check_rounded)
                                : null,
                            onTap: () => closeWith(index),
                          );
                        },
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

typedef _TabRenderCallback =
    void Function(List<double> offsets, double itemHeight);

class _TabRow extends Row {
  const _TabRow({required this.callback, required super.children});

  final _TabRenderCallback callback;

  @override
  RenderFlex createRenderObject(BuildContext context) {
    return _RenderTabFlex(
      direction: Axis.horizontal,
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.center,
      textDirection: Directionality.of(context),
      verticalDirection: VerticalDirection.down,
      callback: callback,
    );
  }

  @override
  void updateRenderObject(BuildContext context, _RenderTabFlex renderObject) {
    super.updateRenderObject(context, renderObject);
    renderObject.callback = callback;
  }
}

class _RenderTabFlex extends RenderFlex {
  _RenderTabFlex({
    required super.direction,
    required super.mainAxisSize,
    required super.mainAxisAlignment,
    required super.crossAxisAlignment,
    required TextDirection super.textDirection,
    required super.verticalDirection,
    required this.callback,
  });

  _TabRenderCallback callback;

  @override
  void performLayout() {
    super.performLayout();
    RenderBox? child = firstChild;
    final List<double> xOffsets = <double>[];
    while (child != null) {
      final FlexParentData childParentData =
          child.parentData! as FlexParentData;
      xOffsets.add(childParentData.offset.dx);
      assert(child.parentData == childParentData);
      child = childParentData.nextSibling;
    }
    xOffsets.add(size.width);
    callback(xOffsets, firstChild!.size.height);
  }
}

class _IndicatorPainter extends CustomPainter {
  _IndicatorPainter({
    required this.controller,
    required this.color,
    required this.padding,
    this.radius = 4.0,
  }) : super(repaint: controller.animation);

  final TabController controller;
  final Color color;
  final EdgeInsets padding;
  final double radius;

  List<double>? offsets;
  double? itemHeight;
  Rect? _currentRect;

  void update(List<double> offsets, double itemHeight) {
    this.offsets = offsets;
    this.itemHeight = itemHeight;
  }

  int get maxTabIndex => offsets!.length - 2;

  Rect indicatorRect(Size tabBarSize, int tabIndex) {
    assert(offsets != null);
    assert(offsets!.isNotEmpty);
    assert(tabIndex >= 0);
    assert(tabIndex <= maxTabIndex);
    var (tabLeft, tabRight) = (offsets![tabIndex], offsets![tabIndex + 1]);

    const horizontalPadding = 12.0;

    var rect = Rect.fromLTWH(
      tabLeft + padding.left + horizontalPadding,
      _AppTabBarState._kTabHeight - 3.6,
      tabRight - tabLeft - padding.horizontal - horizontalPadding * 2,
      3,
    );

    return rect;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (offsets == null || itemHeight == null) {
      return;
    }
    final double index = controller.index.toDouble();
    final double value = controller.animation!.value;
    final bool ltr = index > value;
    final int from = (ltr ? value.floor() : value.ceil()).clamp(0, maxTabIndex);
    final int to = (ltr ? from + 1 : from - 1).clamp(0, maxTabIndex);
    final Rect fromRect = indicatorRect(size, from);
    final Rect toRect = indicatorRect(size, to);
    _currentRect = Rect.lerp(fromRect, toRect, (value - from).abs());
    final Paint paint = Paint()..color = color;
    final RRect rrect = RRect.fromRectAndCorners(
      _currentRect!,
      topLeft: Radius.circular(radius),
      topRight: Radius.circular(radius),
    );
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) {
    return false;
  }
}

class TabViewBody extends StatefulWidget {
  /// Create a tab view body, which will show the child at the current tab index.
  const TabViewBody({super.key, required this.children, this.controller});

  final List<Widget> children;

  final TabController? controller;

  @override
  State<TabViewBody> createState() => _TabViewBodyState();
}

class _TabViewBodyState extends State<TabViewBody> {
  late TabController _controller;

  int _currentIndex = 0;

  void updateIndex() {
    if (_controller.index != _currentIndex) {
      setState(() {
        _currentIndex = _controller.index;
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller = widget.controller ?? DefaultTabController.of(context);
    _currentIndex = _controller.index;
    _controller.addListener(updateIndex);
  }

  @override
  void dispose() {
    super.dispose();
    _controller.removeListener(updateIndex);
  }

  @override
  Widget build(BuildContext context) {
    return widget.children[_currentIndex];
  }
}

class SearchBarController {
  _SearchBarMixin? _state;

  final void Function(String text)? onSearch;

  String currentText;

  void setText(String text) {
    _state?.setText(text);
  }

  String get text => _state?.getText() ?? '';

  set text(String text) {
    setText(text);
  }

  SearchBarController({this.onSearch, this.currentText = ''});
}

abstract mixin class _SearchBarMixin {
  void setText(String text);

  String getText();
}

class SliverSearchBar extends StatefulWidget {
  const SliverSearchBar({
    super.key,
    required this.controller,
    this.onChanged,
    this.action,
    this.focusNode,
    this.heroTag,
    this.heroEnabled = true,
    this.motion,
    this.handoffSourceRect,
    this.handoffDestinationRect,
  });

  final SearchBarController controller;

  final void Function(String)? onChanged;

  final Widget? action;

  final FocusNode? focusNode;

  final Object? heroTag;

  /// Whether the shared Hero handles the transition from the toolbar action.
  ///
  /// Disabled when the page was pushed from a pull-down handoff: the handoff
  /// already starts the shared surface at the finger's progress, which
  /// Flutter's Hero cannot express for a push flight (it requires 0.0).
  final bool heroEnabled;

  /// Coordinator whose `globalSearch` channel drives this field's surface
  /// progress during a handoff-driven push. Null renders a settled field.
  final MiuixMotionCoordinator? motion;

  /// Real bounds of the top-pull preview at handoff. Used to continue the
  /// exact same damped geometry in the pushed page.
  final Rect? handoffSourceRect;
  final Rect? handoffDestinationRect;

  @override
  State<SliverSearchBar> createState() => _SliverSearchBarState();
}

class _SliverSearchBarState extends State<SliverSearchBar>
    with _SearchBarMixin {
  late TextEditingController _editingController;

  late SearchBarController _controller;

  @override
  void initState() {
    _controller = widget.controller;
    _controller._state = this;
    _editingController = TextEditingController(text: _controller.currentText);
    super.initState();
  }

  @override
  void didUpdateWidget(covariant SliverSearchBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller == oldWidget.controller) {
      return;
    }
    _controller.currentText = _editingController.text;
    if (_controller._state == this) {
      _controller._state = null;
    }
    _controller = widget.controller;
    _controller._state = this;
    _editingController.text = _controller.currentText;
  }

  @override
  void dispose() {
    _controller.currentText = _editingController.text;
    if (_controller._state == this) {
      _controller._state = null;
    }
    _editingController.dispose();
    super.dispose();
  }

  @override
  void setText(String text) {
    _editingController.text = text;
  }

  @override
  String getText() {
    return _editingController.text;
  }

  @override
  Widget build(BuildContext context) {
    return SliverPersistentHeader(
      pinned: true,
      delegate: _SliverSearchBarDelegate(
        editingController: _editingController,
        controller: _controller,
        topPadding: MediaQuery.paddingOf(context).top,
        onChanged: widget.onChanged,
        action: widget.action,
        focusNode: widget.focusNode,
        heroTag: widget.heroTag,
        heroEnabled: widget.heroEnabled,
        motion: widget.motion,
        handoffSourceRect: widget.handoffSourceRect,
        handoffDestinationRect: widget.handoffDestinationRect,
      ),
    );
  }
}

class _SliverSearchBarDelegate extends SliverPersistentHeaderDelegate {
  final TextEditingController editingController;

  final SearchBarController controller;

  final double topPadding;

  final void Function(String)? onChanged;

  final Widget? action;

  final FocusNode? focusNode;

  final Object? heroTag;

  final bool heroEnabled;

  final MiuixMotionCoordinator? motion;

  final Rect? handoffSourceRect;
  final Rect? handoffDestinationRect;

  const _SliverSearchBarDelegate({
    required this.editingController,
    required this.controller,
    required this.topPadding,
    this.onChanged,
    this.action,
    this.focusNode,
    this.heroTag,
    this.heroEnabled = true,
    this.motion,
    this.handoffSourceRect,
    this.handoffDestinationRect,
  });

  static const _kAppBarHeight = 52.0;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    // Latest Miuix look: a flat header over the page surface — no solid
    // theme-colored wrap and no bottom divider. The field itself is the
    // shared glass pill so the circle button keeps morphing into it.
    // The field lives inside the shared search hero surface, so the circular
    // toolbar action, the pull preview, the flight shuttle and this persistent
    // field are the same glass pill at every stage of the morph, with the
    // same leading glyph, centred text and inline clear button.
    return Builder(
      builder: (context) {
        final transition = MiuixSearchTransitionScope.maybeOf(context);
        if (transition == null || !transition.closeMorph) {
          final field = _SearchFieldRow(
            controller: editingController,
            hintText: "Search".tl,
            height: MiuixSearchHeroSurface.heightDefault,
            focusNode: focusNode,
            onChanged: onChanged,
            onSubmitted: (text) {
              controller.onSearch?.call(text);
            },
          );
          return Container(
            height: _kAppBarHeight + topPadding,
            width: double.infinity,
            padding: EdgeInsets.only(top: topPadding),
            color: Theme.of(context).colorScheme.surface,
            child: Row(
              children: [
                const SizedBox(width: 8),
                const BackButton(),
                Expanded(child: _buildSearchSurface(context, field)),
                if (action != null) action!,
                const SizedBox(width: 8),
              ],
            ),
          );
        }
        return _buildClosingMorph(context, transition);
      },
    );
  }

  /// Reverse of the top-pull/expand morph: the back arrow fades away, the
  /// content below the header fades in SearchPage, and the actual search
  /// capsule continuously interpolates into the circular toolbar button.
  Widget _buildClosingMorph(
    BuildContext context,
    MiuixSearchTransitionScope transition,
  ) {
    final p = transition.progress.clamp(0.0, 1.0).toDouble();
    final closeT = 1.0 - p;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final top = topPadding + (_kAppBarHeight - 42.0) / 2;
        final fieldWidth = math.max(1.0, width - 64.0);
        final fieldRect = Rect.fromLTWH(56.0, top, fieldWidth, 42.0);
        final fallbackTarget = Rect.fromLTWH(
          width - 16.0 - 42.0,
          topPadding + 7.0,
          42.0,
          42.0,
        );
        final target = _validCloseTarget(
          transition.closeTargetRect,
          fallbackTarget,
          width,
        );
        final rect = Rect.lerp(fieldRect, target, closeT)!;
        final leftInset = 16.0 + (10.5 - 16.0) * closeT;
        final closingField = _SearchFieldRow(
          controller: editingController,
          hintText: "Search".tl,
          height: MiuixSearchHeroSurface.heightDefault,
          focusNode: focusNode,
          onChanged: onChanged,
          onSubmitted: (text) {
            controller.onSearch?.call(text);
          },
          padding: EdgeInsets.only(left: leftInset, right: 16.0),
          contentOpacity: p,
        );
        final capsule = MiuixSearchHeroSurface(
          key: const ValueKey('miuix_search_closing_capsule'),
          progress: p,
          width: rect.width,
          height: rect.height,
          radius: rect.height / 2,
          padding: EdgeInsets.zero,
          child: ClipRect(
            child: OverflowBox(
              alignment: Alignment.centerLeft,
              minWidth: fieldRect.width,
              maxWidth: fieldRect.width,
              minHeight: fieldRect.height,
              maxHeight: fieldRect.height,
              child: IgnorePointer(child: closingField),
            ),
          ),
        );
        return Container(
          height: _kAppBarHeight + topPadding,
          width: double.infinity,
          color: Colors.transparent,
          child: Stack(
            children: [
              Positioned(
                left: 8.0,
                top: topPadding,
                width: 48.0,
                height: _kAppBarHeight,
                child: IgnorePointer(
                  child: Opacity(
                    opacity: p,
                    child: const Center(child: BackButton()),
                  ),
                ),
              ),
              Positioned.fromRect(
                rect: rect,
                child: IgnorePointer(child: capsule),
              ),
              if (action != null)
                Positioned(
                  right: 8.0,
                  top: topPadding,
                  height: _kAppBarHeight,
                  child: IgnorePointer(
                    child: Opacity(
                      opacity: p,
                      child: Center(child: action!),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  static Rect _validCloseTarget(Rect? rect, Rect fallback, double width) {
    if (rect == null ||
        !rect.isFinite ||
        rect.width <= 0.0 ||
        rect.height <= 0.0 ||
        rect.left < 0.0 ||
        rect.left > width) {
      return fallback;
    }
    return rect;
  }

  /// Builds the shared search surface for this field.
  ///
  /// A handoff-driven push (pull preview) owns the progress through the
  /// `globalSearch` channel, so the surface continues exactly from the
  /// handed-off value while the page slides in. A regular push keeps the
  /// shared Hero flight from the toolbar action.
  Widget _buildSearchSurface(BuildContext context, Widget field) {
    final motion = this.motion;
    if (motion != null) {
      return ValueListenableBuilder<MiuixMotionState>(
        valueListenable: motion.listenableOf(MiuixMotionChannel.globalSearch),
        builder: (context, state, _) {
          final p = state.visualProgress.clamp(0.0, 1.0).toDouble();
          final sourceRect = handoffSourceRect;
          final destinationRect = handoffDestinationRect;
          final geometry =
              sourceRect != null &&
                  destinationRect != null &&
                  sourceRect.width > 0 &&
                  destinationRect.width > 0
              ? MiuixSearchPullGeometry.resolve(
                  progress: p,
                  sourceRect: sourceRect,
                  destinationRect: destinationRect,
                )
              : null;
          return MiuixSearchHeroSurface(
            progress: p,
            pullGeometry: geometry,
            padding: EdgeInsets.zero,
            child: field,
          );
        },
      );
    }
    return MiuixSharedHero(
      tag: heroTag ?? const _NoSearchHeroTag(),
      enabled: heroTag != null && heroEnabled,
      borderRadius: MiuixSearchHeroSurface.radiusDefault,
      backgroundColor: Theme.of(
        context,
      ).colorScheme.surfaceContainerHigh.withValues(alpha: 0.55),
      // The flight keeps the lightweight glyph surface; the actual TextField
      // is mounted by the destination only after the flight completes. This
      // avoids a second text field/icon fading in mid-flight.
      surfaceBuilder: (context, progress) =>
          MiuixSearchHeroSurface(progress: progress),
      child: MiuixSearchHeroSurface(
        progress: 1.0,
        padding: EdgeInsets.zero,
        child: field,
      ),
    );
  }

  @override
  double get maxExtent => _kAppBarHeight + topPadding;

  @override
  double get minExtent => _kAppBarHeight + topPadding;

  @override
  bool shouldRebuild(covariant SliverPersistentHeaderDelegate oldDelegate) {
    return oldDelegate is! _SliverSearchBarDelegate ||
        editingController != oldDelegate.editingController ||
        controller != oldDelegate.controller ||
        topPadding != oldDelegate.topPadding ||
        action != oldDelegate.action ||
        onChanged != oldDelegate.onChanged ||
        focusNode != oldDelegate.focusNode ||
        heroTag != oldDelegate.heroTag ||
        heroEnabled != oldDelegate.heroEnabled ||
        motion != oldDelegate.motion ||
        handoffSourceRect != oldDelegate.handoffSourceRect ||
        handoffDestinationRect != oldDelegate.handoffDestinationRect;
  }
}

class _NoSearchHeroTag {
  const _NoSearchHeroTag();
}

class AppSearchBar extends StatefulWidget {
  const AppSearchBar({super.key, required this.controller, this.action});

  final SearchBarController controller;

  final Widget? action;

  @override
  State<AppSearchBar> createState() => _SearchBarState();
}

class _SearchBarState extends State<AppSearchBar> with _SearchBarMixin {
  late TextEditingController _editingController;

  late SearchBarController _controller;

  @override
  void setText(String text) {
    _editingController.text = text;
  }

  @override
  String getText() {
    return _editingController.text;
  }

  @override
  void initState() {
    _controller = widget.controller;
    _controller._state = this;
    _editingController = TextEditingController(text: _controller.currentText);
    super.initState();
  }

  @override
  void didUpdateWidget(covariant AppSearchBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller == oldWidget.controller) {
      return;
    }
    _controller.currentText = _editingController.text;
    if (_controller._state == this) {
      _controller._state = null;
    }
    _controller = widget.controller;
    _controller._state = this;
    _editingController.text = _controller.currentText;
  }

  @override
  void dispose() {
    _controller.currentText = _editingController.text;
    if (_controller._state == this) {
      _controller._state = null;
    }
    _editingController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.paddingOf(context).top;
    // Same flat header and shared glass pill as the pinned sliver bar: plain
    // surface, no divider under the row and no duplicate clear button outside
    // the pill.
    final field = _SearchFieldRow(
      controller: _editingController,
      hintText: "Search".tl,
      height: MiuixSearchHeroSurface.heightDefault,
      onSubmitted: (text) {
        _controller.onSearch?.call(text);
      },
    );
    return Container(
      height: _kAppBarHeight + topPadding,
      width: double.infinity,
      padding: EdgeInsets.only(top: topPadding),
      color: Theme.of(context).colorScheme.surface,
      child: Row(
        children: [
          const SizedBox(width: 8),
          const BackButton(),
          Expanded(
            child: MiuixSearchHeroSurface(
              progress: 1.0,
              padding: EdgeInsets.zero,
              child: field,
            ),
          ),
          if (widget.action != null) widget.action!,
          const SizedBox(width: 8),
        ],
      ),
    );
  }
}

class TabActionButton extends StatelessWidget {
  const TabActionButton({
    super.key,
    required this.icon,
    required this.text,
    required this.onPressed,
  });

  final Icon icon;

  final String text;

  final void Function() onPressed;

  static const _kTabHeight = 46.0;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: _kTabHeight,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: IconTheme(
          data: IconThemeData(size: 20, color: context.colorScheme.primary),
          child: Row(
            children: [
              icon,
              const SizedBox(width: 8),
              Text(text, style: ts.withColor(context.colorScheme.primary)),
            ],
          ),
        ),
      ),
    );
  }
}
