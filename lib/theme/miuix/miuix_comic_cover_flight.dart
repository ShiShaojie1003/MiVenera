import 'dart:async';
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:venera/theme/miuix/miuix_motion.dart';
import 'package:venera/theme/miuix/miuix_shared_motion.dart';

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
    if (image == null) {
      // Keep a shared placeholder Hero when the comic has no cover yet (for
      // example a newly-created local entry); the heroID contract still holds.
      return MiuixSharedHero(
        tag: tag,
        borderRadius: borderRadius,
        backgroundColor: backgroundColor,
        child: child,
      );
    }
    return Hero(
      tag: tag,
      transitionOnUserGestures: true,
      curve: MiuixMotion.emphasised,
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
            // The Hero-provided animation is the same curved progress Flutter
            // uses for the rect tween. Reusing the route animation here added
            // a second curve to the radius/image and made the corners appear
            // to cut early during a reverse. Keep one progress source.
            return _MiuixComicCoverShuttle(
              animation: animation,
              image: provider,
              sourceRadius: sourceHero?.borderRadius ?? borderRadius,
              destinationRadius: destinationHero?.borderRadius ?? borderRadius,
              backgroundColor:
                  destinationHero?.backgroundColor ??
                  sourceHero?.backgroundColor ??
                  Theme.of(context).colorScheme.secondaryContainer,
            );
          },
      child: RepaintBoundary(child: child),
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
  });

  final Animation<double> animation;
  final ImageProvider image;
  final double sourceRadius;
  final double destinationRadius;
  final Color backgroundColor;

  @override
  State<_MiuixComicCoverShuttle> createState() =>
      _MiuixComicCoverShuttleState();
}

class _MiuixComicCoverShuttleState extends State<_MiuixComicCoverShuttle> {
  final MiuixMotionTrack _track = MiuixMotionTrack();

  @override
  Widget build(BuildContext context) {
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
