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

  test('distance maps to bounded finger progress', () {
    expect(MiuixSearchPullGeometry.progressForDistance(-10), 0);
    expect(
      MiuixSearchPullGeometry.progressForDistance(
        MiuixSearchPullGeometry.triggerDistance / 2,
      ),
      closeTo(0.5, 0.0001),
    );
    expect(
      MiuixSearchPullGeometry.progressForDistance(
        MiuixSearchPullGeometry.triggerDistance * 4,
      ),
      1,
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
          MiuixSearchPullGeometry.dampedDistance(
            MiuixSearchPullGeometry.triggerDistance,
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
    expect(early.contentOffset, MiuixSearchPullGeometry.contentRevealShift);
    expect(mid.contentOpacity, greaterThan(0));
    expect(mid.contentOpacity, lessThan(1));
    expect(mid.contentOffset, lessThan(early.contentOffset));
    expect(full.contentOpacity, 1);
    expect(full.contentOffset, 0);
  });
}
