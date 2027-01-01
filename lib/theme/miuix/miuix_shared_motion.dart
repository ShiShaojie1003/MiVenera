import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:venera/theme/miuix/miuix_motion.dart';
import 'package:venera/theme/miuix/miuix_motion_coordinator.dart';

/// Route-scoped handoff token for the global search transition.
///
/// The tab shell hands its painted search surface state to the pushed search
/// page through this scope; the page reads it during dependency resolution,
/// takes over the same coordinator transaction and thereby releases the
/// preview that was still painted at the handoff frame.
class MiuixSearchHandoff extends InheritedWidget {
  const MiuixSearchHandoff({
    super.key,
    required this.token,
    required super.child,
  });

  final MotionHandoffToken token;

  static MotionHandoffToken? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MiuixSearchHandoff>()?.token;

  @override
  bool updateShouldNotify(MiuixSearchHandoff oldWidget) =>
      token != oldWidget.token;
}

/// Stable identifiers and lightweight wrappers for shared-element motion.
///
/// The tag factory deliberately keeps the route-local marker supplied by the
/// caller. Several pages can show the same comic at once, so using only the
/// source/id pair would create duplicate Hero tags inside one route.
abstract final class MiuixSharedTags {
  static String comicCover(Object heroId) => 'miuix.comic.cover:$heroId';

  static String comicTitle(Object heroId) => 'miuix.comic.title:$heroId';

  static String imageFavorite(
    String sourceKey,
    String id,
    int episode,
    int page,
  ) => 'miuix.image:$sourceKey:$id:$episode:$page';

  static String settingsCategory(int category) =>
      'miuix.settings.category:$category';

  static const String search = 'miuix.global.search';
}

/// The common Hero boundary used by covers, image previews and the search
/// surface. It keeps the flight subtree small and paints it in its own layer so
/// a moving shared element does not invalidate the surrounding list.
///
/// Flutter's Hero owns the transition duration and follows the route's raw
/// controller during predictive-back gestures, so `transitionOnUserGestures`
/// keeps the shared element on the same progress as the page transition.
class MiuixSharedHero extends StatelessWidget {
  const MiuixSharedHero({
    super.key,
    required this.tag,
    required this.child,
    this.borderRadius = 8,
    this.enabled = true,
    this.placeholder,
    this.backgroundColor,
    this.flightChild,
    this.surfaceBuilder,
    this.keepSourceSurface = false,
  });

  final Object tag;
  final Widget child;
  final double borderRadius;
  final bool enabled;
  final WidgetBuilder? placeholder;

  /// Optional cached visual used in the flight overlay instead of rebuilding
  /// the destination subtree.
  final Widget? flightChild;

  /// Optional shared surface widget used by the flight shuttle for the whole
  /// morph.
  ///
  /// When set, the shuttle renders `surfaceBuilder(context, progress)` instead
  /// of swapping between two separate source/destination subtrees. The global
  /// search transition uses this so the circular action, the pull preview and
  /// the search field all reuse one glass surface at every progress value.
  final Widget Function(BuildContext context, double progress)? surfaceBuilder;

  /// Whether the flight keeps painting the outgoing (from) hero's visual for
  /// the whole transition instead of swapping to the incoming hero's subtree.
  ///
  /// Cover images are painted by stateful image widgets. Swapping to the
  /// destination's freshly mounted image widget starts a second decode and can
  /// show a blank tile for several frames even though the tapped cover was
  /// already on screen. Keeping the outgoing, already-decoded visual removes
  /// that gap; the destination cover continues loading underneath the flight.
  final bool keepSourceSurface;

  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    if (!enabled || MiuixMotion.reduceMotionOf(context)) {
      return child;
    }
    final fallbackBackground =
        backgroundColor ?? Theme.of(context).colorScheme.secondaryContainer;
    return Hero(
      tag: tag,
      transitionOnUserGestures: true,
      curve: MiuixMotion.emphasised,
      reverseCurve: MiuixMotion.exit,
      // Keep the shared element on a direct rect lerp. The previous arc tween
      // introduced a needless curved trajectory and made large cover flights
      // harder to keep continuous with the route progress.
      createRectTween: (begin, end) => RectTween(begin: begin, end: end),
      // With no custom placeholder let Flutter keep the source child offstage
      // (preserving its state) for the duration of the flight. Rebuilding the
      // source child here painted it again under the moving shuttle, which
      // read as a ghosted double image on long morphs such as the round search
      // action expanding into the search field.
      placeholderBuilder: placeholder == null
          ? null
          : (context, size, child) => placeholder!(context),
      flightShuttleBuilder:
          (flightContext, animation, direction, fromContext, toContext) {
            final fromHero = fromContext
                .findAncestorWidgetOfExactType<MiuixSharedHero>();
            final toHero = toContext
                .findAncestorWidgetOfExactType<MiuixSharedHero>();
            final pushing = direction == HeroFlightDirection.push;
            final sourceHero = pushing ? fromHero : toHero;
            final destinationHero = pushing ? toHero : fromHero;
            final surfaceBuilder =
                destinationHero?.surfaceBuilder ??
                sourceHero?.surfaceBuilder ??
                toHero?.surfaceBuilder ??
                fromHero?.surfaceBuilder;
            final sourceRadius = sourceHero?.borderRadius ?? borderRadius;
            final destinationRadius =
                destinationHero?.borderRadius ?? borderRadius;
            // The route whose animation actually drives the morph: for a push
            // the destination route, for a pop the source (popped) route. A
            // push diverted into a pop keeps the original destination route,
            // whose animation is now running in reverse.
            // The Hero-provided animation is the same curved progress Flutter
            // uses for the rect tween. Reusing the route animation here added
            // a second curve to the radius/image and made the corners appear
            // to cut early during a reverse. Keep one progress source.
            final keepSourceSurface =
                fromHero?.keepSourceSurface == true ||
                toHero?.keepSourceSurface == true;
            final outgoing = _flightSurface(fromHero, toHero, child);
            return _MiuixSharedHeroShuttle(
              animation: animation,
              sourceRadius: sourceRadius,
              destinationRadius: destinationRadius,
              sourceSurface: keepSourceSurface
                  ? outgoing
                  : _flightSurface(sourceHero, destinationHero, child),
              destinationSurface: keepSourceSurface
                  ? outgoing
                  : _flightSurface(destinationHero, sourceHero, child),
              sourceBackground: keepSourceSurface
                  ? fromHero?.backgroundColor ?? toHero?.backgroundColor
                  : sourceHero?.backgroundColor,
              destinationBackground: keepSourceSurface
                  ? fromHero?.backgroundColor ?? toHero?.backgroundColor
                  : destinationHero?.backgroundColor,
              fallbackBackground: fallbackBackground,
              surfaceBuilder: surfaceBuilder,
            );
          },
      child: RepaintBoundary(child: child),
    );
  }

  static Widget _flightSurface(
    MiuixSharedHero? preferred,
    MiuixSharedHero? fallback,
    Widget child,
  ) {
    return preferred?.flightChild ??
        preferred?.child ??
        fallback?.flightChild ??
        fallback?.child ??
        child;
  }
}

/// Stateful Hero flight surface that follows the active route animation.
///
/// Flutter captures the flight direction when the shuttle is first built and
/// keeps the same shuttle when a push is diverted into a pop (for example the
/// user taps back while the destination is still flying in). Reading the route
/// animation through a [MiuixMotionTrack] instead of the captured direction
/// keeps the radius continuous across that handoff, while the surface and
/// background switch from the destination to the source as soon as the active
/// route enters reverse.
class _MiuixSharedHeroShuttle extends StatefulWidget {
  const _MiuixSharedHeroShuttle({
    required this.animation,
    required this.sourceRadius,
    required this.destinationRadius,
    required this.sourceSurface,
    required this.destinationSurface,
    required this.sourceBackground,
    required this.destinationBackground,
    required this.fallbackBackground,
    this.surfaceBuilder,
  });

  final Animation<double> animation;
  final double sourceRadius;
  final double destinationRadius;
  final Widget sourceSurface;
  final Widget destinationSurface;
  final Color? sourceBackground;
  final Color? destinationBackground;
  final Color fallbackBackground;
  final Widget Function(BuildContext context, double progress)? surfaceBuilder;

  @override
  State<_MiuixSharedHeroShuttle> createState() =>
      _MiuixSharedHeroShuttleState();
}

class _MiuixSharedHeroShuttleState extends State<_MiuixSharedHeroShuttle> {
  final MiuixMotionTrack _track = MiuixMotionTrack();

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: widget.animation,
        builder: (context, _) {
          final progress = _track.update(
            widget.animation,
            reduceMotion: MiuixMotion.reduceMotionOf(context),
            // Hero already applies its push/reverse curve to this animation.
            // Reading it directly keeps radius and image bounds phase-locked
            // to the actual rect tween and makes a mid-flight reverse
            // continuous.
            direct: true,
          );
          final status = widget.animation.status;
          final reverse =
              status == AnimationStatus.reverse ||
              status == AnimationStatus.dismissed;
          final radius =
              lerpDouble(
                widget.sourceRadius,
                widget.destinationRadius,
                progress,
              ) ??
              widget.sourceRadius;
          final background = reverse
              ? widget.sourceBackground ??
                    widget.destinationBackground ??
                    widget.fallbackBackground
              : widget.destinationBackground ??
                    widget.sourceBackground ??
                    widget.fallbackBackground;
          final surfaceBuilder = widget.surfaceBuilder;
          if (surfaceBuilder != null) {
            return surfaceBuilder(context, progress);
          }
          return Material(
            color: background,
            clipBehavior: Clip.antiAlias,
            borderRadius: BorderRadius.circular(radius),
            child: reverse ? widget.sourceSurface : widget.destinationSurface,
          );
        },
      ),
    );
  }
}
