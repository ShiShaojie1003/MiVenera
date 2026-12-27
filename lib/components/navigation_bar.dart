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

  PaneActionEntry({
    required this.label,
    required this.icon,
    required this.onTap,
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

class NaviPane extends StatefulWidget {
  const NaviPane({
    required this.paneItems,
    required this.paneActions,
    required this.pageBuilder,
    this.initialPage = 0,
    this.onPageChanged,
    required this.observer,
    required this.navigatorKey,
    super.key,
  });

  final List<PaneItemEntry> paneItems;

  final List<PaneActionEntry> paneActions;

  final Widget Function(int page) pageBuilder;

  final void Function(int index)? onPageChanged;

  final int initialPage;

  final NaviObserver observer;

  final GlobalKey<NavigatorState> navigatorKey;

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

  /// Miuix top bar foreground row (title and actions).
  ///
  /// Only the clear foreground is built here. The blurred, tinted gradient
  /// band is painted behind it by [MiuixGradientTopBar] so the page can scroll
  /// underneath instead of being pushed below an opaque strip.
  Widget buildMiuixTop() {
    final colors = miuix.MiuixTheme.of(context).colors;
    final safe = MediaQuery.paddingOf(context);
    return SizedBox(
      height: MiuixGradientBarDefaults.barHeight,
      width: double.infinity,
      child: Padding(
        padding: EdgeInsets.only(left: 16 + safe.left, right: 16 + safe.right),
        child: Row(
          children: [
            Expanded(
              // Taps and scroll drags on the title fall through to the page
              // below the overlay; the action buttons stay interactive.
              child: IgnorePointer(
                child: miuix.MiuixText(
                  widget.paneItems[currentPage].label,
                  color: colors.onSurface,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            for (final action in widget.paneActions)
              Padding(
                padding: const EdgeInsets.only(left: 2),
                child: Tooltip(
                  message: action.label,
                  child: miuix.MiuixIconButton(
                    minWidth: 40,
                    minHeight: 40,
                    backgroundColor: Colors.transparent,
                    onPressed: action.onTap,
                    child: Icon(action.icon, size: 22, color: colors.onSurface),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Floating liquid-glass capsule. The caller positions it over the page and
  /// feeds the sampled content through [_backdrop].
  Widget buildMiuixBottom(miuix.MiuixBackdrop backdrop) {
    final colors = miuix.MiuixTheme.of(context).colors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final materialColors = context.colorScheme;
    return miuix.MiuixGlassNavigationBar(
      backdrop: backdrop,
      height: 64,
      selectedIndex: currentPage,
      onSelect: updatePage,
      alpha: 0.94,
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

class _NaviMainViewState extends State<_NaviMainView> {
  NaviPaneState get state => widget.state;

  final _backdrop = miuix.MiuixLayerBackdrop();

  @override
  void initState() {
    state.mainViewUpdateHandler = () {
      setState(() {});
    };
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    var shouldShowAppBar = state.controller.value < 2;
    // Keep the page slot tight to the main pane width.  The default
    // AnimatedSwitcher layout is intentionally intrinsic/centered; without
    // an explicit width constraint a page whose content has a natural max
    // width can leave a large unused area on wide desktop windows (the home
    // feed is the most visible example).
    final rawContent = SizedBox.expand(
      child: AnimatedSwitcher(
        duration: _fastAnimationDuration,
        switchInCurve: miuix.MiuixMotion.standardDecelerate,
        switchOutCurve: miuix.MiuixMotion.standardDecelerate,
        transitionBuilder: (child, animation) {
          final offset = Tween<Offset>(
            begin: const Offset(0, 0.012),
            end: Offset.zero,
          ).animate(animation);
          return FadeTransition(
            opacity: animation,
            child: SlideTransition(position: offset, child: child),
          );
        },
        child: state.buildMainViewContent(),
      ),
    );

    if (isMiuixStyle && shouldShowAppBar) {
      final colors = miuix.MiuixTheme.of(context).colors;
      final mediaQuery = MediaQuery.of(context);
      final topInset = mediaQuery.padding.top;
      // The Miuix top bar is a gradient-blur overlay: the page fills the whole
      // pane (including the status bar area) and scrolls underneath the band.
      // Reserve the status bar plus the bar row through MediaQuery so every
      // page's first item still starts below the bar, and keep the extra
      // bottom inset for the floating glass capsule.
      final contentMediaQuery = mediaQuery.copyWith(
        padding: mediaQuery.padding.copyWith(
          top: topInset + MiuixGradientBarDefaults.barHeight,
          bottom: mediaQuery.padding.bottom + 76,
        ),
      );
      return Stack(
        children: [
          Positioned.fill(
            child: miuix.MiuixLayerBackdropCapture(
              backdrop: _backdrop,
              child: MediaQuery(
                data: contentMediaQuery,
                child: _MiuixOverlayScope(
                  active: true,
                  child: ColoredBox(color: colors.surface, child: rawContent),
                ),
              ),
            ),
          ),
          // The band sits outside the backdrop capture so the floating glass
          // capsule samples only the page, never the blurred bar itself.
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: MiuixGradientTopBar(
              color: colors.surface,
              topInset: topInset,
              child: state.buildMiuixTop(),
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
                    child: state.buildMiuixBottom(_backdrop),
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
