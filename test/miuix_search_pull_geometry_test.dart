import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:venera/theme/miuix/miuix_search_pull_geometry.dart';

void main() {
  const source = Rect.fromLTWH(322, 7, 42, 42);
  const destination = Rect.fromLTWH(16, 7, 358, 42);

  test('damped drop is bounded and follows the finger smoothly', () {
    expect(MiuixSearchPullGeometry.dampedDistance(0), 0);
    expect(
      MiuixSearchPullGeometry.dampedDistance(40),
      greaterThan(MiuixSearchPullGeometry.dampedDistance(20)),
    );
    expect(
      MiuixSearchPullGeometry.dampedDistance(96),
      greaterThanOrEqualTo(24),
    );
    expect(
      MiuixSearchPullGeometry.dampedDistance(96),
      lessThanOrEqualTo(MiuixSearchPullGeometry.maxDrop),
    );
    expect(
      MiuixSearchPullGeometry.dampedDistance(100000),
      closeTo(MiuixSearchPullGeometry.maxDrop, 0.0001),
    );
    expect(MiuixSearchPullGeometry.dampedDistance(-2), 0);
  });

  test('distance maps to bounded damped progress', () {
    expect(MiuixSearchPullGeometry.progressForDistance(-10), 0);
    final short = MiuixSearchPullGeometry.progressForDistance(48);
    final medium = MiuixSearchPullGeometry.progressForDistance(96);
    final long = MiuixSearchPullGeometry.progressForDistance(100000);
    expect(short, greaterThan(0));
    expect(medium, greaterThan(short));
    expect(long, 1);
    expect(medium, lessThan(1));
    // The second 48px adds less progress than the first 48px: resistance
    // increases with pull length instead of mapping a fixed travel distance.
    expect(
      MiuixSearchPullGeometry.progressForDistance(96) -
          MiuixSearchPullGeometry.progressForDistance(48),
      lessThan(short),
    );
  });

  test('viewport damping targets the upper-middle and is invertible', () {
    const viewport = 844.0;
    const topInset = 40.0;
    final target = MiuixSearchPullGeometry.targetDropForViewport(
      viewport,
      topInset: topInset,
      sourceTop: source.top,
    );
    expect(target, closeTo(viewport * 0.25 - topInset - source.top, 0.001));
    expect(target, greaterThan(MiuixSearchPullGeometry.maxDrop));

    final p100 = MiuixSearchPullGeometry.progressForDistance(
      100,
      viewportHeight: viewport,
    );
    final p200 = MiuixSearchPullGeometry.progressForDistance(
      200,
      viewportHeight: viewport,
    );
    expect(p200 - p100, lessThan(p100));
    expect(
      MiuixSearchPullGeometry.distanceForProgress(
        p100,
        viewportHeight: viewport,
      ),
      closeTo(100, 0.001),
    );
    final velocity = MiuixSearchPullGeometry.progressVelocityForDistance(
      100,
      1000,
      viewportHeight: viewport,
    );
    expect(velocity, greaterThan(0));
    expect(
      MiuixSearchPullGeometry.progressVelocityForDistance(
        200,
        1000,
        viewportHeight: viewport,
      ),
      lessThan(velocity),
    );
  });

  test(
    'geometry expands left, keeps height and shares background progress',
    () {
      final mid = MiuixSearchPullGeometry.resolve(
        progress: 0.5,
        sourceRect: source,
        destinationRect: destination,
      );
      expect(mid.searchLeft, lessThan(source.left));
      expect(mid.currentFieldRect.right, greaterThan(source.right));
      expect(mid.searchHeight, closeTo(42, 0.001));
      expect(mid.searchTop, closeTo(source.top + mid.visualDistance, 0.001));
      expect(mid.verticalDrop, greaterThan(0));
      expect(
        mid.verticalDrop,
        lessThanOrEqualTo(MiuixSearchPullGeometry.maxDrop),
      );
      expect(mid.backgroundBlurProgress, mid.progress);
      expect(mid.backgroundTintProgress, mid.progress);
      expect(mid.cornerRadius, closeTo(21, 0.001));

      final full = MiuixSearchPullGeometry.resolve(
        progress: 1,
        sourceRect: source,
        destinationRect: destination,
      );
      expect(full.searchLeft, closeTo(destination.left, 0.001));
      expect(full.searchWidth, closeTo(destination.width, 0.001));
      expect(
        full.verticalDrop,
        closeTo(
          MiuixSearchPullGeometry.targetDropForViewport(
            MiuixSearchPullGeometry.defaultViewportHeight,
            sourceTop: source.top,
          ),
          0.001,
        ),
      );
    },
  );

  test('content fades in after the early phase and moves up to rest', () {
    final early = MiuixSearchPullGeometry.resolve(
      progress: 0.2,
      sourceRect: source,
      destinationRect: destination,
    );
    final mid = MiuixSearchPullGeometry.resolve(
      progress: .65,
      sourceRect: source,
      destinationRect: destination,
    );
    final full = MiuixSearchPullGeometry.resolve(
      progress: 1,
      sourceRect: source,
      destinationRect: destination,
    );
    expect(early.contentOpacity, 0);
    expect(
      early.contentOffset,
      -MiuixSearchPullGeometry.contentRevealShift,
      reason: 'hidden preview content starts above its resting offset',
    );
    expect(mid.contentOpacity, greaterThan(0));
    expect(mid.contentOpacity, lessThan(1));
    expect(mid.contentOffset, greaterThan(early.contentOffset));
    expect(mid.contentOffset, lessThanOrEqualTo(0));
    expect(full.contentOpacity, 1);
    expect(full.contentOffset, 0);
    // On a cancelled pull progress moves back towards zero, so opacity falls
    // and the offset becomes more negative: the preview fades upward.
    expect(mid.contentOffset, lessThan(0));
  });
}
