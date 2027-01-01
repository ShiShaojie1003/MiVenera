part of 'components.dart';

/// Which edge a Miuix side sheet slides from.
///
/// [start] follows the reading direction (left in LTR), [end] is the opposite
/// edge (right in LTR). Callers that need a physical edge should resolve it
/// through [Directionality].
enum MiuixSideSheetSide { start, end }

/// Unified Miuix side-sheet route used by secondary side panels and drawers.
///
/// The panel, barrier and edge shadow all derive from the same route animation
/// progress. The panel itself is moved with a fractional translation (never a
/// per-frame width/position layout change) and wrapped in a [RepaintBoundary]
/// so the content underneath can keep its own layers while the sheet moves.
class MiuixSideSheetRoute<T> extends PageRoute<T>
    with MiuixPredictiveBackRouteMixin<T> {
  MiuixSideSheetRoute(
    this.widget, {
    this.showBarrier = true,
    this.useSurfaceTintColor = false,
    this.dismissible = true,
    required this.width,
    this.addBottomPadding = true,
    this.addTopPadding = true,
    this.side = MiuixSideSheetSide.end,
    this.barrierColorOverride,
    this.reduceMotion = false,
  });

  final Widget widget;

  final bool showBarrier;

  final bool useSurfaceTintColor;

  final bool dismissible;

  final double width;

  final bool addTopPadding;

  final bool addBottomPadding;

  final MiuixSideSheetSide side;

  final Color? barrierColorOverride;

  /// Captured from the pushing context so reduced motion also applies to the
  /// route's transition builder, whose context may sit outside the media
  /// query override installed by the app shell.
  final bool reduceMotion;

  bool _barrierSawPointerDown = false;

  @override
  bool get opaque => false;

  @override
  bool get maintainState => true;

  @override
  Color? get barrierColor => showBarrier
      ? (barrierColorOverride ?? Colors.black54)
      : Colors.transparent;

  @override
  bool get barrierDismissible => dismissible;

  /// A side sheet only dims the page beneath through its own animated
  /// barrier. It must not make that page run its own secondary page-push
  /// parallax/dim as if a full-screen page were pushed on top of it.
  @override
  bool canTransitionFrom(TransitionRoute<dynamic> previousRoute) => false;

  @override
  String? get barrierLabel => "exit";

  @override
  Duration get transitionDuration =>
      reduceMotion ? Duration.zero : MiuixMotion.sideSheetOpen;

  @override
  Duration get reverseTransitionDuration =>
      reduceMotion ? Duration.zero : MiuixMotion.sideSheetClose;

  @override
  TickerFuture didPush() {
    _barrierSawPointerDown = false;
    return super.didPush();
  }

  bool _isLeft(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return switch (side) {
      MiuixSideSheetSide.start => !rtl,
      MiuixSideSheetSide.end => rtl,
    };
  }

  @override
  Widget buildModalBarrier() {
    if (!showBarrier) {
      return const SizedBox.shrink();
    }
    final routeAnimation = animation ?? kAlwaysCompleteAnimation;
    final base = barrierColorOverride ?? Colors.black54;
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (event) {
        if (event.position == Offset.zero) {
          return;
        }
        _barrierSawPointerDown = true;
      },
      child: AnimatedBuilder(
        animation: Listenable.merge([routeAnimation, miuixBackController]),
        builder: (context, _) {
          final opacity = reduceMotion
              ? 1.0
              : miuixBackController.visualProgress(routeAnimation);
          return ModalBarrier(
            dismissible: dismissible,
            onDismiss: dismissible
                ? () {
                    if (!_barrierSawPointerDown) {
                      return;
                    }
                    navigator?.maybePop();
                  }
                : null,
            color: base.withValues(alpha: base.a * opacity),
            semanticsLabel: barrierLabel,
          );
        },
      ),
    );
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    var showPanelSurface = screenWidth > width;

    Widget body = widget;

    if (addTopPadding) {
      body = Padding(
        padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
        child: MediaQuery.removePadding(
          context: context,
          removeTop: true,
          child: body,
        ),
      );
    }

    final sideBarWidth = math.min(width, screenWidth);
    final leftSide = _isLeft(context);

    final scheme = Theme.of(context).colorScheme;
    final dark = context.brightness == ui.Brightness.dark;
    final miuix = isMiuixStyle;
    final panelRadius = showPanelSurface
        ? BorderRadius.horizontal(
            left: Radius.circular(
              miuix && !leftSide
                  ? 28
                  : miuix
                  ? 0
                  : 16,
            ),
            right: Radius.circular(
              miuix && leftSide
                  ? 28
                  : miuix
                  ? 0
                  : 16,
            ),
          )
        : null;
    // Miuix / HyperOS: one flat grouped surface, matching the settings cards,
    // instead of a primary-tinted gradient. The hairline edge separates the
    // panel from the black / off-white canvas on both themes.
    final miuixBorder = showPanelSurface
        ? Border.all(
            color: scheme.outline.withValues(alpha: dark ? 0.55 : 0.45),
            width: 0.8,
          )
        : null;
    body = Container(
      key: const ValueKey('miuix-side-sheet-panel'),
      decoration: BoxDecoration(
        borderRadius: panelRadius,
        color: miuix ? scheme.surfaceContainerLow : scheme.surfaceTint,
        boxShadow: miuix
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: dark ? 0.40 : 0.12),
                  blurRadius: 24,
                  spreadRadius: -8,
                  offset: Offset(leftSide ? 6 : -6, 0),
                ),
              ]
            : dark
            ? [
                BoxShadow(
                  color: Colors.white.withAlpha(50),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
      foregroundDecoration: miuixBorder == null
          ? null
          : BoxDecoration(borderRadius: panelRadius, border: miuixBorder),
      clipBehavior: Clip.antiAlias,
      width: sideBarWidth,
      height: MediaQuery.sizeOf(context).height,
      // The outer rounded Container already clips to the panel shape; keep a
      // single Material + Padding layer (and optional tint) instead of nested
      // ClipRect/Container layers so the moving panel composites cheaply.
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        child: Material(
          // Let the Miuix panel surface above show through instead of the
          // Material canvas color covering it.
          color: miuix ? Colors.transparent : null,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              leftSide ? MediaQuery.paddingOf(context).left : 0,
              0,
              leftSide ? 0 : MediaQuery.paddingOf(context).right,
              MediaQuery.viewInsetsOf(context).bottom +
                  (addBottomPadding ? MediaQuery.paddingOf(context).bottom : 0),
            ),
            child: useSurfaceTintColor
                ? ColoredBox(
                    color: scheme.surfaceTint.withAlpha(20),
                    child: body,
                  )
                : body,
          ),
        ),
      ),
    );

    return body;
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final leftSide = _isLeft(context);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final panelWidth = math.min(width, screenWidth);
    final fixedPanel = SizedBox(
      width: panelWidth,
      height: screenHeight,
      child: RepaintBoundary(child: child),
    );
    // The panel keeps its layout size while only its paint transform changes.
    // Aligning the fixed panel at its edge keeps the translation range exactly
    // one panel width, so progress 0 places it fully off-screen and 1 places
    // it flush against the edge without recomputing position or width.
    Widget panel = Align(
      alignment: leftSide ? Alignment.centerLeft : Alignment.centerRight,
      child: AnimatedBuilder(
        key: const ValueKey('miuix-side-sheet-transition'),
        animation: Listenable.merge([animation, miuixBackController]),
        child: fixedPanel,
        builder: (context, child) {
          final progress = reduceMotion
              ? 1.0
              : miuixBackController.visualProgress(
                  animation,
                  reduceMotion: reduceMotion,
                );
          final dx = leftSide ? -(1 - progress) : (1 - progress);
          return FractionalTranslation(
            translation: Offset(dx, 0),
            child: child,
          );
        },
      ),
    );
    if (App.isIOS) {
      panel = IOSBackGestureDetector(
        enabledCallback: () => true,
        gestureWidth: 20.0,
        onStartPopGesture: () =>
            IOSBackGestureController(controller!, navigator!),
        child: panel,
      );
    }
    return panel;
  }
}

Future<void> showSideBar(
  BuildContext context,
  Widget widget, {
  bool showBarrier = true,
  bool useSurfaceTintColor = false,
  bool dismissible = true,
  double width = 500,
  bool addTopPadding = false,
  bool addBottomPadding = true,
  MiuixSideSheetSide side = MiuixSideSheetSide.end,
  Color? barrierColor,
}) {
  return Navigator.of(context).push(
    MiuixSideSheetRoute(
      widget,
      showBarrier: showBarrier,
      useSurfaceTintColor: useSurfaceTintColor,
      dismissible: dismissible,
      width: width,
      addTopPadding: addTopPadding,
      addBottomPadding: addBottomPadding,
      side: side,
      barrierColorOverride: barrierColor,
      reduceMotion: miuixReduceMotion(context),
    ),
  );
}

/// Shared docked / overlay-like sidebar layout used by the wide favorites page.
///
/// The sidebar and the content both derive their position from one controller.
/// The sidebar moves with a paint transform; the content reserves the sidebar
/// width through one padding value. Unlike the old pair of [AnimatedPositioned]
/// widgets there are no independent left/right layout animations moving two
/// subtrees at once. The content is isolated in a [RepaintBoundary] so its
/// list state and text layout are not invalidated by the sidebar's paint
/// transform.
class MiuixDockedSidebarLayout extends StatefulWidget {
  const MiuixDockedSidebarLayout({
    super.key,
    required this.showSidebar,
    required this.sidebarWidth,
    required this.sidebar,
    required this.child,
  });

  final bool showSidebar;
  final double sidebarWidth;
  final Widget sidebar;
  final Widget child;

  @override
  State<MiuixDockedSidebarLayout> createState() =>
      _MiuixDockedSidebarLayoutState();
}

class _MiuixDockedSidebarLayoutState extends State<MiuixDockedSidebarLayout>
    with SingleTickerProviderStateMixin {
  late final MiuixCancelableMotionController _controller;

  @override
  void initState() {
    super.initState();
    _controller = MiuixCancelableMotionController(
      vsync: this,
      initialValue: widget.showSidebar ? 1.0 : 0.0,
      duration: MiuixMotion.sideSheetOpen,
    );
  }

  @override
  void didUpdateWidget(covariant MiuixDockedSidebarLayout oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.showSidebar == widget.showSidebar) return;
    // A spring preserves the release velocity when the toggle is reversed
    // mid-flight. It starts from the painted value and ends at the exact target,
    // with only a small settle overshoot.
    _controller.springTo(
      widget.showSidebar ? 1.0 : 0.0,
      velocity: _controller.velocity,
      spring: MiuixMotion.sideSheetSpring,
      reduceMotion: miuixReduceMotion(context),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final sidebar = isMiuixStyle
        ? Container(
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              borderRadius: const BorderRadius.horizontal(
                right: Radius.circular(28),
              ),
              border: Border.all(
                color: colors.outline.withValues(alpha: dark ? 0.55 : 0.45),
                width: 0.8,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: dark ? 0.40 : 0.12),
                  blurRadius: 24,
                  spreadRadius: -8,
                  offset: const Offset(6, 0),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: widget.sidebar,
          )
        : widget.sidebar;
    return AnimatedBuilder(
      animation: _controller.animation,
      child: RepaintBoundary(child: widget.child),
      builder: (context, content) {
        final progress = _controller.value.clamp(0.0, 1.0).toDouble();
        final hidden = progress <= 0.001;
        return ClipRect(
          child: Stack(
            children: [
              Positioned.fill(
                child: Padding(
                  padding: EdgeInsets.only(
                    left: widget.sidebarWidth * progress,
                  ),
                  child: content,
                ),
              ),
              Positioned(
                top: 0,
                bottom: 0,
                left: 0,
                width: widget.sidebarWidth,
                child: IgnorePointer(
                  ignoring: hidden,
                  child: ExcludeSemantics(
                    excluding: hidden,
                    child: Transform.translate(
                      key: const ValueKey('miuix-docked-sidebar-motion'),
                      offset: Offset(-widget.sidebarWidth * (1 - progress), 0),
                      child: RepaintBoundary(child: sidebar),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
