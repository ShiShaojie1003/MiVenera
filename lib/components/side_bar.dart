part of 'components.dart';

class SideBarRoute<T> extends PopupRoute<T> {
  SideBarRoute(
    this.widget, {
    this.showBarrier = true,
    this.useSurfaceTintColor = false,
    this.dismissible = true,
    required this.width,
    this.addBottomPadding = true,
    this.addTopPadding = true,
  });

  final Widget widget;

  final bool showBarrier;

  final bool useSurfaceTintColor;

  final bool dismissible;

  final double width;

  final bool addTopPadding;

  final bool addBottomPadding;

  bool _barrierSawPointerDown = false;

  @override
  Color? get barrierColor => showBarrier ? Colors.black54 : Colors.transparent;

  @override
  bool get barrierDismissible => dismissible;

  @override
  String? get barrierLabel => "exit";

  @override
  TickerFuture didPush() {
    _barrierSawPointerDown = false;
    return super.didPush();
  }

  @override
  Widget buildModalBarrier() {
    if (!showBarrier) {
      return const SizedBox.shrink();
    }
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (event) {
        if (event.position == Offset.zero) {
          return;
        }
        _barrierSawPointerDown = true;
      },
      child: ModalBarrier(
        dismissible: dismissible,
        onDismiss: dismissible
            ? () {
                if (!_barrierSawPointerDown) {
                  return;
                }
                navigator?.maybePop();
              }
            : null,
        color: barrierColor,
        semanticsLabel: barrierLabel,
      ),
    );
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    bool showSideBar = MediaQuery.sizeOf(context).width > width;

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

    final sideBarWidth = math.min(width, MediaQuery.sizeOf(context).width);

    final scheme = Theme.of(context).colorScheme;
    final dark = context.brightness == ui.Brightness.dark;
    final miuix = isMiuixStyle;
    final panelRadius = showSideBar
        ? BorderRadius.horizontal(left: Radius.circular(miuix ? 28 : 16))
        : null;
    // Miuix / HyperOS: one flat grouped surface, matching the settings cards,
    // instead of a primary-tinted gradient. The hairline edge separates the
    // panel from the black / off-white canvas on both themes.
    final miuixBorder = showSideBar
        ? Border.all(
            color: scheme.outline.withValues(alpha: dark ? 0.55 : 0.45),
            width: 0.8,
          )
        : null;
    body = Container(
      decoration: BoxDecoration(
        borderRadius: panelRadius,
        color: miuix ? scheme.surfaceContainerLow : scheme.surfaceTint,
        boxShadow: miuix
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: dark ? 0.40 : 0.12),
                  blurRadius: 24,
                  spreadRadius: -8,
                  offset: const Offset(-6, 0),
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
      constraints: BoxConstraints(maxWidth: sideBarWidth),
      height: MediaQuery.sizeOf(context).height,
      child: GestureDetector(
        child: Material(
          // Let the Miuix panel surface above show through instead of the
          // Material canvas color covering it.
          color: miuix ? Colors.transparent : null,
          child: ClipRect(
            clipBehavior: Clip.antiAlias,
            child: Container(
              padding: EdgeInsets.fromLTRB(
                0,
                0,
                MediaQuery.paddingOf(context).right,
                MediaQuery.viewInsetsOf(context).bottom +
                    (addBottomPadding
                        ? MediaQuery.paddingOf(context).bottom
                        : 0),
              ),
              color: useSurfaceTintColor
                  ? Theme.of(context).colorScheme.surfaceTint.withAlpha(20)
                  : null,
              child: body,
            ),
          ),
        ),
      ),
    );

    if (App.isIOS) {
      body = IOSBackGestureDetector(
        enabledCallback: () => true,
        gestureWidth: 20.0,
        onStartPopGesture: () =>
            IOSBackGestureController(controller!, navigator!),
        child: body,
      );
    }

    return Align(alignment: Alignment.centerRight, child: body);
  }

  @override
  Duration get transitionDuration => const Duration(milliseconds: 220);

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    var offset = Tween<Offset>(
      begin: const Offset(1, 0),
      end: const Offset(0, 0),
    );
    return SlideTransition(
      position: offset.animate(
        CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
      ),
      child: RepaintBoundary(child: child),
    );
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
}) {
  return Navigator.of(context).push(
    SideBarRoute(
      widget,
      showBarrier: showBarrier,
      useSurfaceTintColor: useSurfaceTintColor,
      dismissible: dismissible,
      width: width,
      addTopPadding: addTopPadding,
      addBottomPadding: addBottomPadding,
    ),
  );
}
