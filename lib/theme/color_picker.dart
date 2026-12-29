import 'package:flutter/material.dart';

/// A compact HSV color picker that matches the app's rounded Miuix style.
///
/// It shows a saturation/value panel with drag support and a hue bar. Colors
/// produced by this picker are always fully opaque because they are used as
/// theme seed colors.
class AppColorPicker extends StatefulWidget {
  const AppColorPicker({
    super.key,
    required this.initialColor,
    required this.onChanged,
    this.onChangeEnd,
    this.panelHeight = 168,
  });

  final Color initialColor;
  final ValueChanged<Color> onChanged;
  final ValueChanged<Color>? onChangeEnd;
  final double panelHeight;

  static const Key svPanelKey = Key('custom_color_sv_panel');
  static const Key hueSliderKey = Key('custom_color_hue_slider');
  static const Key previewKey = Key('custom_color_preview');
  static const Key hexLabelKey = Key('custom_color_hex_label');

  @override
  State<AppColorPicker> createState() => _AppColorPickerState();
}

class _AppColorPickerState extends State<AppColorPicker> {
  late HSVColor _hsv;

  @override
  void initState() {
    super.initState();
    _hsv = _opaqueHsvFromColor(widget.initialColor);
  }

  static HSVColor _opaqueHsvFromColor(Color color) {
    return HSVColor.fromColor(color.withValues(alpha: 1.0));
  }

  @override
  void didUpdateWidget(covariant AppColorPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    final incoming = widget.initialColor.withValues(alpha: 1.0);
    if (incoming.toARGB32() != _hsv.toColor().toARGB32()) {
      final next = _opaqueHsvFromColor(incoming);
      // Preserve the current hue for pure grays so moving out of white/black
      // does not jump the hue to red.
      if (next.saturation == 0 && _hsv.saturation > 0) {
        _hsv = next.withHue(_hsv.hue);
      } else {
        _hsv = next;
      }
    }
  }

  Color get _color => _hsv.toColor().withValues(alpha: 1.0);

  void _update(HSVColor next, {bool ended = false}) {
    setState(() {
      _hsv = next;
    });
    final color = _color;
    widget.onChanged(color);
    if (ended) widget.onChangeEnd?.call(color);
  }

  void _handleSv(TapDownDetails details, Size size) {
    _setFromSv(details.localPosition, size);
  }

  void _handleSvUpdate(DragUpdateDetails details, Size size) {
    _setFromSv(details.localPosition, size);
  }

  void _setFromSv(Offset position, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final saturation = (position.dx / size.width).clamp(0.0, 1.0);
    final value = (1 - position.dy / size.height).clamp(0.0, 1.0);
    _update(_hsv.withSaturation(saturation).withValue(value));
  }

  void _setHue(double dx, double width) {
    if (width <= 0) return;
    final hue = ((dx / width).clamp(0.0, 1.0)) * 360.0;
    _update(_hsv.withHue(hue));
  }

  String get _hex {
    final rgb = _color.toARGB32() & 0xFFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pureHue = HSVColor.fromAHSV(1, _hsv.hue, 1, 1).toColor();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth.isFinite
                ? constraints.maxWidth
                : 240.0;
            final panelSize = Size(width, widget.panelHeight);
            return GestureDetector(
              key: AppColorPicker.svPanelKey,
              behavior: HitTestBehavior.opaque,
              onTapDown: (details) => _handleSv(details, panelSize),
              onPanStart: (details) => _handleSv(
                TapDownDetails(
                  localPosition: details.localPosition,
                  globalPosition: details.globalPosition,
                ),
                panelSize,
              ),
              onPanUpdate: (details) => _handleSvUpdate(details, panelSize),
              onTapUp: (_) => widget.onChangeEnd?.call(_color),
              onPanEnd: (_) => widget.onChangeEnd?.call(_color),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: SizedBox(
                  width: width,
                  height: widget.panelHeight,
                  child: Stack(
                    children: [
                      Positioned.fill(child: ColoredBox(color: pureHue)),
                      const Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [Colors.white, Color(0x00FFFFFF)],
                            ),
                          ),
                        ),
                      ),
                      const Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Color(0x00000000), Colors.black],
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: _hsv.saturation * width - 11,
                        top: (1 - _hsv.value) * widget.panelHeight - 11,
                        child: IgnorePointer(
                          child: Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _color,
                              border: Border.all(color: Colors.white, width: 3),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x66000000),
                                  blurRadius: 4,
                                  offset: Offset(0, 1),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth.isFinite
                ? constraints.maxWidth
                : 240.0;
            return GestureDetector(
              key: AppColorPicker.hueSliderKey,
              behavior: HitTestBehavior.opaque,
              onTapDown: (details) => _setHue(details.localPosition.dx, width),
              onPanStart: (details) => _setHue(details.localPosition.dx, width),
              onPanUpdate: (details) =>
                  _setHue(details.localPosition.dx, width),
              onTapUp: (_) => widget.onChangeEnd?.call(_color),
              onPanEnd: (_) => widget.onChangeEnd?.call(_color),
              child: SizedBox(
                width: width,
                height: 26,
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    Container(
                      height: 14,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(7),
                        gradient: const LinearGradient(
                          colors: [
                            Color(0xFFFF0000),
                            Color(0xFFFFFF00),
                            Color(0xFF00FF00),
                            Color(0xFF00FFFF),
                            Color(0xFF0000FF),
                            Color(0xFFFF00FF),
                            Color(0xFFFF0000),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      left: (_hsv.hue / 360.0 * width - 11).clamp(
                        0.0,
                        width - 22,
                      ),
                      child: IgnorePointer(
                        child: Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: pureHue,
                            border: Border.all(color: Colors.white, width: 3),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x66000000),
                                blurRadius: 4,
                                offset: Offset(0, 1),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Container(
              key: AppColorPicker.previewKey,
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: _color,
                shape: BoxShape.circle,
                border: Border.all(
                  color: theme.colorScheme.outlineVariant,
                  width: 1,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              _hex,
              key: AppColorPicker.hexLabelKey,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ],
    );
  }
}
