import 'package:flutter/material.dart';
import 'package:venera/components/app_slider_theme.dart';
import 'package:venera/components/liquid_glass/liquid_glass_helpers.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';

class CustomSlider extends StatefulWidget {
  const CustomSlider({
    required this.min,
    required this.max,
    required this.value,
    required this.divisions,
    required this.onChanged,
    required this.focusNode,
    this.reversed = false,
    super.key,
  });

  final double min;
  final double max;
  final double value;
  final int divisions;
  final ValueChanged<double> onChanged;
  final FocusNode? focusNode;
  final bool reversed;

  @override
  State<CustomSlider> createState() => _CustomSliderState();
}

class _CustomSliderState extends State<CustomSlider> {
  // Ignore repeated positions beyond an edge during the same gesture.
  double? _reported;

  @override
  Widget build(BuildContext context) {
    if (isLiquidGlassStyle) {
      final clamped = widget.value.clamp(widget.min, widget.max).toDouble();
      double toDisplay(double value) => widget.reversed
          ? (widget.max + widget.min - value)
                .clamp(widget.min, widget.max)
                .toDouble()
          : value;
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: widget.max > widget.min
            ? Directionality(
                textDirection: TextDirection.ltr,
                child: GlassSlider(
                  value: toDisplay(clamped),
                  min: widget.min,
                  max: widget.max,
                  divisions: widget.divisions,
                  focusNode: widget.focusNode,
                  quality: liquidGlassControlQuality(context),
                  onChangeStart: (_) => _reported = null,
                  onChangeEnd: (_) => _reported = null,
                  onChanged: (raw) {
                    final value = toDisplay(raw);
                    if (value == _reported) return;
                    _reported = value;
                    widget.onChanged(value);
                  },
                ),
              )
            : null,
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: widget.max > widget.min
          ? Directionality(
              textDirection: widget.reversed
                  ? TextDirection.rtl
                  : TextDirection.ltr,
              child: SliderTheme(
                data: appSliderTheme(
                  Theme.of(context).colorScheme,
                ).copyWith(padding: EdgeInsets.zero),
                child: Slider(
                  min: widget.min,
                  max: widget.max,
                  value: widget.value.clamp(widget.min, widget.max),
                  divisions: widget.divisions,
                  focusNode: widget.focusNode,
                  onChangeStart: (_) => _reported = null,
                  onChanged: (value) {
                    if (value == _reported) return;
                    _reported = value;
                    widget.onChanged(value);
                  },
                ).withLocalOverlay(),
              ),
            )
          : null,
    );
  }
}
