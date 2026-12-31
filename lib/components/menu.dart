part of "components.dart";

Future<void> showMenuX(
  BuildContext context,
  Offset location,
  List<MenuEntry> entries, {
  String? title,
  String? subtitle,
  Widget? leading,
  Rect? anchorRect,
  bool adaptivePlacement = false,
}) async {
  // Keep each action in place while allowing page-specific callbacks to win.
  final actions = <MenuAction, MenuEntry>{};
  for (final entry in entries) {
    if (entry.action != null) actions[entry.action!] = entry;
  }
  final used = <MenuAction>{};
  final resolved = <MenuEntry>[
    for (final entry in entries)
      if (entry.action == null)
        entry
      else if (used.add(entry.action!))
        actions[entry.action!]!,
  ];
  if (resolved.isEmpty) return;
  if (isLiquidGlassStyle) {
    // Menus are opaque matte sheets with readable labels, matching the other
    // Liquid Glass cards and dialogs. A translucent glass sheet with nested
    // list tiles rendered blank on device, so keep this on the solid fast path.
    final surface = Theme.of(context).colorScheme.surface;
    final selected = await GlassModalSheet.show<MenuEntry>(
      context: context,
      useRootNavigator: true,
      detents: const {GlassSheetDetent.fitted},
      isDismissible: true,
      dismissible: true,
      surfaceStyle: kLiquidGlassCardSurfaceStyle,
      expandedColor: surface,
      expandedDarkColor: surface,
      quality: liquidGlassControlQuality(context),
      horizontalMargin: 12,
      padding: EdgeInsets.zero,
      builder: (sheetContext) => _LiquidGlassMenuSheet(
        entries: resolved,
        title: title,
        subtitle: subtitle,
        leading: leading,
      ),
    );
    selected?.onClick();
    return;
  }
  if (App.isMobile && isMiuixStyle) {
    // The Miuix style replaces the tall phone bottom sheet with a compact
    // glass panel anchored at the trigger. It keeps the same entries, header
    // and callbacks while covering far less of the screen.
    //
    // When the caller knows the trigger's bounds (for example a comic tile's
    // "more" button), the panel is anchored to that button and may open
    // adaptively above/below it. Without an anchor the legacy fixed location
    // placement is preserved.
    final anchored = anchorRect != null;
    await showAppGlassActionMenu(
      context: context,
      entries: resolved,
      title: title,
      subtitle: subtitle,
      leading: leading,
      alignment: anchored ? Alignment.topRight : Alignment.topLeft,
      anchorRect: anchorRect,
      adaptivePlacement: anchored && adaptivePlacement,
      anchorOffset: anchored
          ? Offset.zero
          : Offset(
              location.dx - AppGlassMenuMetrics.inset,
              location.dy - AppGlassMenuMetrics.inset,
            ),
    );
    return;
  }
  final MenuEntry? selected;
  if (App.isMobile) {
    selected = await showModalBottomSheet<MenuEntry>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      constraints: BoxConstraints(
        maxWidth: 560,
        maxHeight: MediaQuery.sizeOf(context).height * 0.9,
      ),
      builder: (context) => _MobileMenu(
        entries: resolved,
        title: title,
        subtitle: subtitle,
        leading: leading,
      ),
    );
  } else {
    selected = await Navigator.of(
      context,
      rootNavigator: true,
    ).push<MenuEntry>(_MenuRoute(resolved, location));
  }
  selected?.onClick();
}

class _LiquidGlassMenuSheet extends StatelessWidget {
  const _LiquidGlassMenuSheet({
    required this.entries,
    this.title,
    this.subtitle,
    this.leading,
  });

  final List<MenuEntry> entries;
  final String? title;
  final String? subtitle;
  final Widget? leading;

  Widget _tile(BuildContext context, MenuEntry entry) {
    final colorScheme = Theme.of(context).colorScheme;
    final accent = entry.destructive ? colorScheme.error : entry.color;
    // Always state the label colors explicitly: GlassListTile falls back to
    // the Cupertino label color, which can match the sheet fill and leave the
    // menu looking blank.
    return GlassListTile(
      leading: entry.icon == null ? null : Icon(entry.icon),
      leadingIconColor: accent ?? colorScheme.onSurfaceVariant,
      title: Text(entry.text),
      titleStyle: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w500,
        color: accent ?? colorScheme.onSurface,
      ),
      subtitle: entry.subtitle == null ? null : Text(entry.subtitle!),
      subtitleStyle: TextStyle(
        fontSize: 13,
        color: colorScheme.onSurfaceVariant,
      ),
      trailing: entry.isSelected
          ? Icon(Icons.check_rounded, size: 20, color: colorScheme.primary)
          : null,
      onTap: () => Navigator.pop(context, entry),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final muted = colorScheme.onSurfaceVariant;
    final children = <Widget>[];

    void addSection(List<MenuEntry> items, {MenuGroup? group}) {
      if (items.isEmpty) return;
      if (children.isNotEmpty) {
        children.add(const SizedBox(height: 6));
      }
      if (group != null) {
        children.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Row(
              children: [
                Icon(group.icon, size: 18, color: muted),
                const SizedBox(width: 8),
                Text(
                  group.label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: muted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        );
      }
      for (final entry in items) {
        children.add(_tile(context, entry));
      }
    }

    if (title != null || subtitle != null || leading != null) {
      children.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Row(
            children: [
              // Comic menus pass a cover that fills whatever space it gets
              // (`width/height: infinity`); without a bounded slot the Row's
              // unbounded main axis turns that into an infinite-size layout
              // error and leaves the whole sheet blank. Match the Miuix header.
              if (leading != null) ...[
                SizedBox(width: 36, height: 48, child: leading),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (title != null)
                      Text(
                        title!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: colorScheme.onSurface,
                        ),
                      ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: muted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    addSection([
      for (final entry in entries)
        if (entry.group == null && !entry.destructive) entry,
    ]);
    for (final group in MenuGroup.values) {
      addSection([
        for (final entry in entries)
          if (entry.group == group && !entry.destructive) entry,
      ], group: group);
    }
    addSection([
      for (final entry in entries)
        if (entry.destructive) entry,
    ]);

    return SafeArea(
      top: false,
      child: Material(
        type: MaterialType.transparency,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.75,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuRoute extends PopupRoute<MenuEntry>
    with _MiuixPopupMotion<MenuEntry> {
  final List<MenuEntry> entries;

  final Offset location;

  _MenuRoute(this.entries, this.location);

  @override
  Color? get barrierColor => null;

  @override
  bool get barrierDismissible => true;

  @override
  String get barrierLabel => 'Close'.tl;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => _DesktopMenu(entries: entries, location: location);

  @override
  Duration get transitionDuration => MiuixMotion.popup;

  @override
  Duration get reverseTransitionDuration => MiuixMotion.popup;

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MiuixMotion.reduceMotionOf(context)) return child;
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final progress = _updateMotion(animation).clamp(0.0, 1.0);
        return Opacity(
          opacity: progress,
          child: Transform.scale(
            alignment: Alignment.topLeft,
            scale: 0.96 + (1.0 - 0.96) * progress,
            child: child,
          ),
        );
      },
    );
  }
}

class _DesktopMenu extends StatefulWidget {
  const _DesktopMenu({required this.entries, required this.location});

  final List<MenuEntry> entries;
  final Offset location;

  @override
  State<_DesktopMenu> createState() => _DesktopMenuState();
}

class _DesktopMenuState extends State<_DesktopMenu> {
  ButtonStyle get _buttonStyle => ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(Size(0, 44)),
    padding: const WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    ),
    textStyle: WidgetStatePropertyAll(
      Theme.of(context).textTheme.labelLarge?.copyWith(fontSize: 15),
    ),
  );

  final _controller = MenuController();
  final _focusNode = FocusNode();
  final _itemFocusNodes = <FocusNode>[];
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _controller.open(position: widget.location);
    });
  }

  @override
  void dispose() {
    _focusNode.dispose();
    for (final node in _itemFocusNodes) {
      node.dispose();
    }
    super.dispose();
  }

  void _close([MenuEntry? entry]) {
    if (!mounted || _closing) return;
    _closing = true;
    _controller.close();
    Navigator.of(context).pop(entry);
  }

  Widget _item(MenuEntry entry, {FocusNode? focusNode}) {
    final color = entry.destructive ? context.colorScheme.error : entry.color;
    return MenuItemButton(
      focusNode: focusNode,
      closeOnActivate: false,
      onPressed: () => _close(entry),
      leadingIcon: entry.icon == null ? null : Icon(entry.icon, size: 20),
      style: _buttonStyle.copyWith(
        foregroundColor: color == null ? null : WidgetStatePropertyAll(color),
      ),
      child: Text(entry.text, softWrap: true),
    );
  }

  List<Widget> _items() {
    final entries = widget.entries;
    var focusIndex = 0;
    FocusNode nextFocusNode() {
      if (focusIndex == _itemFocusNodes.length) {
        _itemFocusNodes.add(FocusNode());
      }
      return _itemFocusNodes[focusIndex++];
    }

    final result = <Widget>[
      for (final entry in entries)
        if (entry.group == null && !entry.destructive)
          _item(entry, focusNode: nextFocusNode()),
    ];
    final grouped = <Widget>[];
    for (final group in MenuGroup.values) {
      final items = entries
          .where((entry) => entry.group == group && !entry.destructive)
          .toList();
      if (items.isEmpty) continue;
      grouped.add(
        items.length == 1
            ? _item(items.single, focusNode: nextFocusNode())
            : SubmenuButton(
                focusNode: nextFocusNode(),
                style: _buttonStyle,
                leadingIcon: Icon(group.icon, size: 20),
                menuChildren: items.map(_item).toList(),
                child: Text(group.label),
              ),
      );
    }
    if (result.isNotEmpty && grouped.isNotEmpty) {
      result.add(const Divider(height: 12));
    }
    result.addAll(grouped);
    final destructive = entries.where((entry) => entry.destructive).toList();
    if (result.isNotEmpty && destructive.isNotEmpty) {
      result.add(const Divider(height: 12));
    }
    for (final entry in destructive) {
      result.add(_item(entry, focusNode: nextFocusNode()));
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final width = math.min(360.0, MediaQuery.sizeOf(context).width - 24);
    final style = MenuStyle(
      backgroundColor: WidgetStatePropertyAll(
        context.colorScheme.surfaceContainer,
      ),
      minimumSize: WidgetStatePropertyAll(Size(math.min(272, width), 0)),
      maximumSize: WidgetStatePropertyAll(Size(width, double.infinity)),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
    return MenuTheme(
      data: MenuThemeData(style: style),
      child: MenuAnchor(
        controller: _controller,
        childFocusNode: _focusNode,
        consumeOutsideTap: true,
        onClose: _close,
        menuChildren: _items(),
        child: Focus(
          focusNode: _focusNode,
          onKeyEvent: (node, event) {
            if (event is KeyDownEvent) {
              if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
                _itemFocusNodes.first.requestFocus();
                return KeyEventResult.handled;
              }
              if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
                _itemFocusNodes.last.requestFocus();
                return KeyEventResult.handled;
              }
            }
            return KeyEventResult.ignored;
          },
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

enum MenuAction {
  read,
  details,
  favorite,
  readLater,
  collection,
  select,
  download,
  migrate,
  remove,
}

enum MenuGroup {
  organize,
  source,
  export,
  more;

  String get label => switch (this) {
    organize => 'Organize'.tl,
    source => 'Source'.tl,
    export => 'Export'.tl,
    more => 'more'.tl,
  };

  IconData get icon => switch (this) {
    organize => Icons.folder_outlined,
    source => Icons.hub_outlined,
    export => Icons.ios_share_outlined,
    more => Icons.more_horiz,
  };
}

enum MenuEntryRole { normal, primary, quick }

class MenuEntry {
  final String text;
  final IconData? icon;
  final Color? color;
  final void Function() onClick;
  final MenuAction? action;
  final MenuGroup? group;
  final MenuEntryRole role;
  final bool destructive;
  final bool isSelected;
  final String? compactText;
  final String? subtitle;

  const MenuEntry({
    required this.text,
    this.icon,
    this.color,
    required this.onClick,
    this.action,
    this.group,
    this.role = MenuEntryRole.normal,
    this.destructive = false,
    this.isSelected = false,
    this.compactText,
    this.subtitle,
  });
}
