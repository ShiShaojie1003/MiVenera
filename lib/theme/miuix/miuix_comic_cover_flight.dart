import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:venera/theme/miuix/miuix_motion.dart';
import 'package:venera/theme/miuix/miuix_native_shared_view.dart';
import 'package:venera/theme/miuix/miuix_shared_motion.dart';

/// Hero rect of [heroContext] in the same coordinate space Flutter's Hero
/// controller uses (the route's subtree, before page-transition transforms).
Rect? _miuixHeroRectOf(BuildContext heroContext) {
  final box = heroContext.findRenderObject();
  if (box is! RenderBox || !box.attached || !box.hasSize) return null;
  final route = ModalRoute.of(heroContext);
  final ancestor = route?.subtreeContext?.findRenderObject();
  if (ancestor is! RenderBox || !ancestor.attached || !ancestor.hasSize) {
    return null;
  }
  final rect = MatrixUtils.transformRect(
    box.getTransformTo(ancestor),
    Offset.zero & box.size,
  );
  if (!rect.isFinite || rect.width <= 0 || rect.height <= 0) return null;
  return rect;
}

/// Shared cover-to-details flight that keeps one decoded cover visual alive
/// for the whole transition.
///
/// Unlike the generic [Hero] shuttle this widget captures the source
/// [ImageProvider] and paints it with a plain [Image] (`gaplessPlayback`) in
/// the flight overlay. The source tile and the destination detail page receive
/// the same provider and the provider is precached before pushing, so the
/// shuttle hits Flutter's image cache synchronously instead of mounting a new
/// stateful image widget that starts a second decode and fades from blank.
///
/// The image is cropped once into a canonical cover aspect ratio and then
/// uniformly scaled by [FittedBox] while the outer rounded rectangle morphs.
/// No transform ever scales X and Y by different factors, so changing the
/// tile/cover ratio cannot stretch the picture or jump its crop.
class MiuixComicCoverFlight extends StatelessWidget {
  const MiuixComicCoverFlight({
    super.key,
    required this.tag,
    this.image,
    required this.child,
    this.borderRadius = 8,
    this.aspectRatio = 0.72,
    this.backgroundColor,
    this.enabled = true,
  });

  final Object tag;
  final ImageProvider? image;
  final Widget child;
  final double borderRadius;

  /// Fixed crop ratio used by the flight shuttle. Defaults to the detail cover
  /// ratio (width / height).
  final double aspectRatio;
  final Color? backgroundColor;
  final bool enabled;

  /// Warms the exact provider the flight shuttle will paint.
  ///
  /// Called before navigation; never throws and never delays the route push.
  static Future<void> precache(
    BuildContext context,
    ImageProvider? image,
  ) async {
    if (image == null) return;
    try {
      await precacheImage(
        image,
        context,
        onError: (error, stackTrace) {
          // The destination/list widgets still render their normal error
          // placeholder; the flight falls back to its surface colour.
        },
      );
    } catch (_) {
      // Ignore transient loading failures.
    }
  }

  static void precacheUnawaited(BuildContext context, ImageProvider? image) {
    if (image == null) return;
    unawaited(precache(context, image));
  }

  @override
  Widget build(BuildContext context) {
    final image = this.image;
    if (!enabled || MiuixMotion.reduceMotionOf(context)) return child;
    final pressFeedback = _MiuixCoverPressFeedback(child: child);
    if (image == null) {
      // Keep a shared placeholder Hero when the comic has no cover yet (for
      // example a newly-created local entry); the heroID contract still holds.
      return MiuixSharedHero(
        tag: tag,
        borderRadius: borderRadius,
        backgroundColor: backgroundColor,
        child: pressFeedback,
      );
    }
    return Hero(
      tag: tag,
      transitionOnUserGestures: true,
      // Small spring overshoot at landing gives the cover pop a Q弹 feel;
      // reverse keeps the plain decelerating exit for an interruption-friendly
      // dismissal.
      curve: MiuixMotion.coverFlight,
      reverseCurve: MiuixMotion.exit,
      // A direct linear rect tween avoids the curved path of
      // MaterialRectArcTween; the cover's content itself is never deformed.
      createRectTween: (begin, end) => RectTween(begin: begin, end: end),
      placeholderBuilder: null,
      flightShuttleBuilder:
          (flightContext, animation, direction, fromContext, toContext) {
            final fromHero = fromContext
                .findAncestorWidgetOfExactType<MiuixComicCoverFlight>();
            final toHero = toContext
                .findAncestorWidgetOfExactType<MiuixComicCoverFlight>();
            final pushing = direction == HeroFlightDirection.push;
            final sourceHero = pushing ? fromHero : toHero;
            final destinationHero = pushing ? toHero : fromHero;
            final provider = fromHero?.image ?? toHero?.image ?? image;
            final backgroundColor =
                destinationHero?.backgroundColor ??
                sourceHero?.backgroundColor ??
                Theme.of(context).colorScheme.secondaryContainer;
            // The Hero-provided animation is the same curved progress Flutter
            // uses for the rect tween. Reusing the route animation here added
            // a second curve to the radius/image and made the corners appear
            // to cut early during a reverse. Keep one progress source.
            return _MiuixComicCoverShuttle(
              animation: animation,
              image: provider,
              sourceRadius: sourceHero?.borderRadius ?? borderRadius,
              destinationRadius: destinationHero?.borderRadius ?? borderRadius,
              backgroundColor: backgroundColor,
              pushing: pushing,
              actualStartRadius: fromHero?.borderRadius ?? borderRadius,
              actualEndRadius: toHero?.borderRadius ?? borderRadius,
              nativeStartRect: _miuixHeroRectOf(fromContext),
              nativeEndRect: _miuixHeroRectOf(toContext),
              // Only touch the byte cache when the opt-in native overlay can
              // actually consume it. The default Flutter flight must not do
              // a cache lookup per flight.
              nativeImageBytes:
                  MiuixNativeSharedViewController.platformAllowsNativeOverlay
                  ? miuixCachedImageBytes(provider)
                  : null,
            );
          },
      child: RepaintBoundary(child: pressFeedback),
    );
  }
}

/// Lightweight press feedback shared by every cover tile: touch-down (or
/// mouse press) dips the cover slightly and releasing springs it back. It uses
/// a raw [Listener] so it never competes with the tile's tap/scroll gesture
/// recognizers; moving past the touch slop cancels the press so scrolling a
/// list does not leave covers shrunk.
class _MiuixCoverPressFeedback extends StatefulWidget {
  const _MiuixCoverPressFeedback({required this.child});

  final Widget child;

  @override
  State<_MiuixCoverPressFeedback> createState() =>
      _MiuixCoverPressFeedbackState();
}

class _MiuixCoverPressFeedbackState extends State<_MiuixCoverPressFeedback> {
  static const double _slop = 14.0;
  static const double _pressedScale = 0.955;

  bool _pressed = false;
  int? _pointer;
  Offset? _downPosition;

  void _onPointerDown(PointerDownEvent event) {
    if (_pointer != null) return;
    _pointer = event.pointer;
    _downPosition = event.position;
    if (!_pressed) {
      setState(() => _pressed = true);
    }
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    final down = _downPosition;
    if (down != null && (event.position - down).distance > _slop) {
      _reset();
    }
  }

  void _onPointerEnd(PointerEvent event) {
    if (event.pointer == _pointer) _reset();
  }

  void _reset() {
    if (_pointer == null && !_pressed) return;
    _pointer = null;
    _downPosition = null;
    if (_pressed) {
      setState(() => _pressed = false);
    }
  }

  @override
  void dispose() {
    _pointer = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MiuixMotion.reduceMotionOf(context)) return widget.child;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _onPointerDown,
      onPointerMove: _onPointerMove,
      onPointerUp: _onPointerEnd,
      onPointerCancel: _onPointerEnd,
      child: AnimatedScale(
        scale: _pressed ? _pressedScale : 1.0,
        duration: _pressed
            ? const Duration(milliseconds: 90)
            : const Duration(milliseconds: 180),
        curve: _pressed ? MiuixMotion.emphasised : MiuixMotion.interactive,
        child: widget.child,
      ),
    );
  }
}

class _MiuixComicCoverShuttle extends StatefulWidget {
  const _MiuixComicCoverShuttle({
    required this.animation,
    required this.image,
    required this.sourceRadius,
    required this.destinationRadius,
    required this.backgroundColor,
    required this.pushing,
    required this.actualStartRadius,
    required this.actualEndRadius,
    required this.nativeStartRect,
    required this.nativeEndRect,
    required this.nativeImageBytes,
  });

  final Animation<double> animation;
  final ImageProvider image;
  final double sourceRadius;
  final double destinationRadius;
  final Color backgroundColor;

  /// True for a push flight (animation 0→1); false for a pop flight
  /// (animation 1→0). The native overlay always drives source→destination
  /// progress, so it derives its own value from this flag.
  final bool pushing;
  final double actualStartRadius;
  final double actualEndRadius;
  final Rect? nativeStartRect;
  final Rect? nativeEndRect;
  final Uint8List? nativeImageBytes;

  @override
  State<_MiuixComicCoverShuttle> createState() =>
      _MiuixComicCoverShuttleState();
}

class _MiuixComicCoverShuttleState extends State<_MiuixComicCoverShuttle> {
  final MiuixMotionTrack _track = MiuixMotionTrack();

  MiuixNativeSharedViewController? _native;
  bool _nativeCompleted = false;

  double get _actualProgress {
    final raw = widget.animation.value.clamp(0.0, 1.0).toDouble();
    return widget.pushing ? raw : 1.0 - raw;
  }

  @override
  void initState() {
    super.initState();
    widget.animation.addStatusListener(_onAnimationStatus);
    final native = _createNativeController();
    _native = native;
    if (native != null) {
      native.addListener(_onNativeChanged);
      native.attach(_actualProgress);
    }
  }

  MiuixNativeSharedViewController? _createNativeController() {
    final bytes = widget.nativeImageBytes;
    final start = widget.nativeStartRect;
    final end = widget.nativeEndRect;
    if (bytes == null || start == null || end == null) return null;
    if (!MiuixNativeSharedViewController.platformAllowsNativeOverlay) {
      return null;
    }
    return MiuixNativeSharedViewController(
      id: MiuixNativeSharedViewId.next('comic-cover'),
      startRect: start,
      endRect: end,
      startRadius: widget.actualStartRadius,
      endRadius: widget.actualEndRadius,
      backgroundColor: widget.backgroundColor,
      imageBytes: bytes,
    );
  }

  void _onNativeChanged() {
    if (mounted) setState(() {});
  }

  void _onAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed ||
        status == AnimationStatus.dismissed) {
      _completeNative();
    }
  }

  void _completeNative() {
    if (_nativeCompleted) return;
    final native = _native;
    if (native == null) return;
    _nativeCompleted = true;
    native.complete(forward: _actualProgress >= 0.5);
  }

  @override
  void dispose() {
    widget.animation.removeStatusListener(_onAnimationStatus);
    final native = _native;
    _native = null;
    if (native != null) {
      native.removeListener(_onNativeChanged);
      if (!_nativeCompleted) {
        _nativeCompleted = true;
        native.complete(forward: _actualProgress >= 0.5);
      }
      native.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final actualProgress = _actualProgress;
    _native?.update(actualProgress);
    if (_native?.overlayActive ?? false) {
      // Android owns the visual for the rest of the flight. Painting the
      // Flutter copy here as well produced two slightly offset shared
      // elements; an empty surface keeps the Hero overlay layout stable while
      // avoiding the duplicate. Keep listening to the animation so native
      // progress stays phase-locked until the route settles.
      return AnimatedBuilder(
        animation: widget.animation,
        builder: (context, _) {
          _native?.update(_actualProgress);
          return const SizedBox.expand(
            key: ValueKey('miuix-cover-native-overlay-active'),
          );
        },
      );
    }
    // Build the image widget once and reuse it as AnimatedBuilder's child:
    // only the rounded clip changes each tick. Painting the cached provider
    // directly with BoxFit.cover avoids the giant 1000px FittedBox layout
    // subtree that used to be re-laid out on every flight frame, and low
    // filter quality keeps the moving cover below the raster budget on
    // high-refresh screens while remaining visually smooth at flight sizes.
    final image = SizedBox.expand(
      child: Image(
        image: widget.image,
        fit: BoxFit.cover,
        alignment: Alignment.center,
        gaplessPlayback: true,
        filterQuality: FilterQuality.low,
        excludeFromSemantics: true,
        errorBuilder: (context, error, stackTrace) => const SizedBox.expand(),
      ),
    );
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: widget.animation,
        child: image,
        builder: (context, child) {
          final progress = _track.update(
            widget.animation,
            reduceMotion: MiuixMotion.reduceMotionOf(context),
            // Hero already applies its push/reverse curve to this animation.
            // Reading it directly keeps radius and image bounds phase-locked
            // to the actual rect tween and makes a mid-flight reverse
            // continuous.
            direct: true,
          );
          _native?.update(_actualProgress);
          final radius =
              lerpDouble(
                widget.sourceRadius,
                widget.destinationRadius,
                progress,
              ) ??
              widget.sourceRadius;
          return ClipRRect(
            key: const ValueKey('miuix-comic-cover-flight-shuttle'),
            borderRadius: BorderRadius.circular(radius),
            child: ColoredBox(color: widget.backgroundColor, child: child),
          );
        },
      ),
    );
  }
}
