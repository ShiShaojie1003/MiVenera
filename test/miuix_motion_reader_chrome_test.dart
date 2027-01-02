import 'package:flutter_test/flutter_test.dart';
import 'package:venera/theme/miuix/miuix_motion.dart';

void main() {
  test('reader chrome curve is non-linear, overshoots and settles', () {
    expect(MiuixMotion.readerChrome.transform(0.0), 0.0);
    expect(MiuixMotion.readerChrome.transform(1.0), 1.0);
    expect(
      MiuixMotion.readerChrome.transform(0.2),
      greaterThan(0.2),
      reason: 'fast non-linear entrance',
    );
    var peak = 0.0;
    for (var i = 0; i <= 100; i++) {
      final value = MiuixMotion.readerChrome.transform(i / 100);
      if (value > peak) peak = value;
    }
    expect(peak, greaterThan(1.02));
    expect(peak, lessThan(1.08));
    expect(
      MiuixMotion.readerChrome.transform(0.68),
      greaterThan(1.0),
      reason: 'inertia overshoot before the final settle',
    );
  });
}
