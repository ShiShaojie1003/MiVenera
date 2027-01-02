part of 'components.dart';

/// The one search-input look used across the app: a glass pill with a leading
/// search icon, a vertically centred text field and an inline clear button.
///
/// Passing [onTap] turns it into a read-only entry point that opens a real
/// search page instead of accepting text.
class AppSearchField extends StatefulWidget {
  const AppSearchField({
    super.key,
    this.controller,
    this.focusNode,
    this.hintText,
    this.autofocus = false,
    this.onChanged,
    this.onSubmitted,
    this.onTap,
    this.trailing,
    this.height,
    this.heroTag,
  }) : assert(trailing == null || onTap != null);

  final TextEditingController? controller;

  final FocusNode? focusNode;

  final String? hintText;

  final bool autofocus;

  final ValueChanged<String>? onChanged;

  /// Called when the user submits the query from the keyboard.
  final ValueChanged<String>? onSubmitted;

  /// Renders the field as a button instead of a text input.
  final VoidCallback? onTap;

  /// An independent action at the end of a read-only search entry.
  final Widget? trailing;

  /// Defaults to [defaultHeight].
  final double? height;

  /// Optional shared-element marker for an entry that opens the full search
  /// page. Kept opt-in so embedded filter fields do not collide with it.
  final Object? heroTag;

  static double get defaultHeight => App.isMobile ? 52 : 46;

  /// For a field hosted in an app bar title, where 52px would leave no margin.
  static const double toolbarHeight = 40;

  @override
  State<AppSearchField> createState() => _AppSearchFieldState();
}

class _AppSearchFieldState extends State<AppSearchField> {
  TextEditingController? _ownedController;

  TextEditingController get _controller =>
      widget.controller ?? (_ownedController ??= TextEditingController());

  @override
  void dispose() {
    _ownedController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final height = widget.height ?? AppSearchField.defaultHeight;
    final hint = widget.hintText ?? "Search".tl;

    Widget surface = MiuixSearchHeroSurface(
      progress: 1.0,
      height: height,
      radius: height / 2,
      padding: EdgeInsets.zero,
      child: _SearchFieldRow(
        controller: _controller,
        focusNode: widget.focusNode,
        hintText: hint,
        height: height,
        autofocus: widget.autofocus,
        onChanged: widget.onChanged,
        onSubmitted: widget.onSubmitted,
        onTap: widget.onTap,
        trailing: widget.trailing,
      ),
    );
    if (widget.heroTag != null) {
      surface = MiuixSharedHero(
        tag: widget.heroTag!,
        borderRadius: height / 2,
        backgroundColor: context.colorScheme.surfaceContainerHigh.withValues(
          alpha: 0.55,
        ),
        child: surface,
      );
    }
    return surface;
  }
}

/// Shared inner content of every app search field.
///
/// The toolbar action, pull preview, search page header and every
/// [AppSearchField] paint the same leading glyph, text metrics and clear
/// affordance. Keeping one row prevents the field from losing its icon or
/// drifting vertically when the morph hands the surface to a different owner.
class _SearchFieldRow extends StatelessWidget {
  const _SearchFieldRow({
    required this.controller,
    required this.hintText,
    required this.height,
    this.focusNode,
    this.autofocus = false,
    this.onChanged,
    this.onSubmitted,
    this.onTap,
    this.trailing,
    this.padding = MiuixSearchHeroSurface.expandedPadding,
    this.contentOpacity = 1.0,
  });

  final TextEditingController controller;
  final String hintText;
  final double height;
  final FocusNode? focusNode;
  final bool autofocus;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onTap;
  final Widget? trailing;

  /// Horizontal inset of the row. The close morph tightens the leading inset
  /// so the persistent search glyph ends centred inside the circular button.
  final EdgeInsets padding;

  /// Opacity of the editable text and clear action. The leading icon stays
  /// visible while the capsule shrinks into the round search action.
  final double contentOpacity;

  @override
  Widget build(BuildContext context) {
    final colors = AppGlassColors.of(context);
    final textStyle = _searchFieldTextStyle(context, color: colors.foreground);
    final hintStyle = textStyle.copyWith(color: colors.secondary);
    final icon = Icon(
      Icons.search,
      size: MiuixSearchHeroSurface.iconSize,
      color: colors.foreground,
    );
    const iconGap = SizedBox(width: 10);

    if (onTap != null) {
      final content = Row(
        children: [
          icon,
          iconGap,
          Expanded(
            child: Text(
              hintText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: hintStyle,
            ),
          ),
        ],
      );
      if (trailing == null) {
        return SizedBox(
          height: height,
          child: InkWell(
            onTap: onTap,
            customBorder: const StadiumBorder(),
            child: Padding(padding: padding, child: content),
          ),
        );
      }
      return SizedBox(
        height: height,
        child: Padding(
          padding: padding,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: InkWell(
                  onTap: onTap,
                  customBorder: const StadiumBorder(),
                  child: content,
                ),
              ),
              const SizedBox(width: 4),
              trailing!,
            ],
          ),
        ),
      );
    }

    final fieldOpacity = contentOpacity.clamp(0.0, 1.0).toDouble();
    Widget textField = TextField(
      controller: controller,
      focusNode: focusNode,
      autofocus: autofocus,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      textInputAction: TextInputAction.search,
      textAlignVertical: TextAlignVertical.center,
      maxLines: 1,
      style: textStyle,
      cursorColor: colors.accent,
      decoration: InputDecoration(
        hintText: hintText,
        hintStyle: hintStyle,
        // The app's Miuix input theme fills fields by default. A
        // search field lives inside a glass pill, so any inherited
        // fill would paint a dark rectangle over the glass; keep the
        // inner decoration fully transparent.
        filled: false,
        fillColor: Colors.transparent,
        isCollapsed: true,
        isDense: true,
        contentPadding: EdgeInsets.zero,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        disabledBorder: InputBorder.none,
        errorBorder: InputBorder.none,
        focusedErrorBorder: InputBorder.none,
      ),
    );
    if (fieldOpacity < 0.999) {
      textField = Opacity(opacity: fieldOpacity, child: textField);
    }
    return SizedBox(
      height: height,
      child: Padding(
        padding: padding,
        child: Row(
          children: [
            icon,
            iconGap,
            Expanded(child: textField),
            ListenableBuilder(
              listenable: controller,
              builder: (context, _) {
                if (controller.text.isEmpty) return const SizedBox.shrink();
                Widget clear = Padding(
                  padding: const EdgeInsetsDirectional.only(start: 4),
                  child: IconButton(
                    iconSize: 20,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 32,
                      height: 32,
                    ),
                    icon: Icon(Icons.clear, color: colors.secondary),
                    tooltip: "Clear".tl,
                    onPressed: () {
                      controller.clear();
                      onChanged?.call("");
                    },
                  ),
                );
                if (fieldOpacity < 0.999) {
                  clear = IgnorePointer(
                    ignoring: fieldOpacity <= 0.001,
                    child: Opacity(opacity: fieldOpacity, child: clear),
                  );
                }
                return clear;
              },
            ),
          ],
        ),
      ),
    );
  }
}
