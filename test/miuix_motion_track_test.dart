import 'package:flutter/animation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/theme/miuix/miuix_motion.dart';

void main() {
  testWidgets('MiuixMotionTrack continues from the visual value when a push is interrupted', (tester) async {
    final controller = AnimationController(
      vsync: tester,
      duration: const Duration(milliseconds: 320),
    );
    final track = MiuixMotionTrack();

    controller.value = 0.4;
    controller.forward();
    final before = track.update(controller);
    expect(before, greaterThan(0.75));

    controller.reverse();
    final handoff = track.update(controller);
    expect((handoff - before).abs(), lessThan(0.001));

    controller.value = 0.38;
    final next = track.update(controller);
    expect(next, lessThan(handoff));
    expect((handoff - next).abs(), lessThan(0.08));

    controller.dispose();
  });

  testWidgets('MiuixMotionTrack reaches both endpoints and supports a normal reverse', (tester) async {
    final controller = AnimationController(
      vsync: tester,
      duration: const Duration(milliseconds: 320),
    );
    final track = MiuixMotionTrack();

    controller.value = 0.0;
    controller.forward();
    track.update(controller);
    controller.value = 1.0;
    expect(track.update(controller), 1.0);

    controller.reverse();
    track.update(controller);
    controller.value = 0.0;
    expect(track.update(controller), 0.0);

    controller.dispose();
  });

  testWidgets('direct gesture frames rebase the next programmatic segment', (tester) async {
    final controller = AnimationController(
      vsync: tester,
      duration: const Duration(milliseconds: 320),
    );
    final track = MiuixMotionTrack();

    controller.value = 1.0;
    controller.forward();
    expect(track.update(controller), 1.0);

    controller.value = 0.62;
    expect(track.update(controller, direct: true), 0.62);

    controller.reverse();
    final handoff = track.update(controller);
    expect(handoff, 0.62);
    controller.value = 0.60;
    final next = track.update(controller);
    expect(next, lessThan(handoff));
    expect((handoff - next).abs(), lessThan(0.05));

    controller.dispose();
  });
}
