import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:venera/components/liquid_glass/liquid_glass_quality_policy.dart';

LiquidGlassEnvironment _env({
  TargetPlatform platform = TargetPlatform.android,
  bool shaderSupported = true,
  bool impeller = true,
  double refreshRate = 120,
  bool scrolling = false,
  bool animating = false,
  bool reduceTransparency = false,
  bool highContrast = false,
}) {
  return LiquidGlassEnvironment(
    platform: platform,
    shaderSupported: shaderSupported,
    impeller: impeller,
    refreshRate: refreshRate,
    scrolling: scrolling,
    animating: animating,
    reduceTransparency: reduceTransparency,
    highContrast: highContrast,
  );
}

void main() {
  group('LiquidGlassQualityPolicy', () {
    test('chrome roles resolve to premium on capable idle hardware', () {
      for (final role in LiquidGlassQualityPolicy.chromeRoles) {
        expect(
          LiquidGlassQualityPolicy.resolve(
            role: role,
            env: _env(platform: TargetPlatform.iOS),
          ),
          LiquidGlassTier.premium,
          reason: '$role should use premium glass when idle on iOS',
        );
      }
    });

    test('chrome roles drop to standard while scrolling or animating', () {
      final scrolling = _env(platform: TargetPlatform.iOS, scrolling: true);
      final animating = _env(platform: TargetPlatform.iOS, animating: true);
      for (final role in LiquidGlassQualityPolicy.chromeRoles) {
        expect(
          LiquidGlassQualityPolicy.resolve(role: role, env: scrolling),
          LiquidGlassTier.standard,
        );
        expect(
          LiquidGlassQualityPolicy.resolve(role: role, env: animating),
          LiquidGlassTier.standard,
        );
      }
    });

    test('high-refresh Skia platforms never select Impeller premium', () {
      for (final platform in [TargetPlatform.windows, TargetPlatform.linux]) {
        expect(
          LiquidGlassQualityPolicy.resolve(
            role: LiquidGlassRole.bottomBar,
            env: _env(platform: platform, impeller: false, refreshRate: 144),
          ),
          LiquidGlassTier.standard,
        );
      }
    });

    test('60Hz non-Apple chrome stays standard instead of premium', () {
      final env = _env(platform: TargetPlatform.android, refreshRate: 60);
      for (final role in LiquidGlassQualityPolicy.chromeRoles) {
        expect(
          LiquidGlassQualityPolicy.resolve(role: role, env: env),
          LiquidGlassTier.standard,
        );
      }
    });

    test(
      'content roles never request premium and go solid while scrolling',
      () {
        final idle = _env(platform: TargetPlatform.iOS);
        final scrolling = _env(platform: TargetPlatform.iOS, scrolling: true);
        for (final role in LiquidGlassQualityPolicy.contentRoles) {
          expect(
            LiquidGlassQualityPolicy.resolve(role: role, env: idle),
            LiquidGlassTier.minimal,
            reason: '$role must never use a shader tier',
          );
          expect(
            LiquidGlassQualityPolicy.resolve(role: role, env: scrolling),
            LiquidGlassTier.solid,
            reason: '$role must be solid while scrolling',
          );
        }
      },
    );

    test('reduce transparency and high contrast force solid everywhere', () {
      final reduce = _env(
        platform: TargetPlatform.iOS,
        reduceTransparency: true,
      );
      final contrast = _env(platform: TargetPlatform.iOS, highContrast: true);
      for (final role in LiquidGlassRole.values) {
        expect(
          LiquidGlassQualityPolicy.resolve(role: role, env: reduce),
          LiquidGlassTier.solid,
        );
        expect(
          LiquidGlassQualityPolicy.resolve(role: role, env: contrast),
          LiquidGlassTier.solid,
        );
      }
    });

    test(
      'without shader support chrome falls back to minimal blur, content to solid',
      () {
        final env = _env(platform: TargetPlatform.iOS, shaderSupported: false);
        expect(
          LiquidGlassQualityPolicy.resolve(
            role: LiquidGlassRole.bottomBar,
            env: env,
          ),
          LiquidGlassTier.minimal,
        );
        expect(
          LiquidGlassQualityPolicy.resolve(
            role: LiquidGlassRole.listItem,
            env: env,
          ),
          LiquidGlassTier.solid,
        );
      },
    );

    test('toGlassQuality maps every tier and returns null for solid', () {
      expect(
        LiquidGlassQualityPolicy.toGlassQuality(LiquidGlassTier.premium),
        GlassQuality.premium,
      );
      expect(
        LiquidGlassQualityPolicy.toGlassQuality(LiquidGlassTier.standard),
        GlassQuality.standard,
      );
      expect(
        LiquidGlassQualityPolicy.toGlassQuality(LiquidGlassTier.minimal),
        GlassQuality.minimal,
      );
      expect(
        LiquidGlassQualityPolicy.toGlassQuality(LiquidGlassTier.solid),
        isNull,
      );
    });

    test('usesShader is true only for the shader-backed tiers', () {
      expect(
        LiquidGlassQualityPolicy.usesShader(LiquidGlassTier.premium),
        isTrue,
      );
      expect(
        LiquidGlassQualityPolicy.usesShader(LiquidGlassTier.standard),
        isTrue,
      );
      expect(
        LiquidGlassQualityPolicy.usesShader(LiquidGlassTier.minimal),
        isFalse,
      );
      expect(
        LiquidGlassQualityPolicy.usesShader(LiquidGlassTier.solid),
        isFalse,
      );
    });

    test('packageBlur clamps the mapped sigma into the package range', () {
      expect(LiquidGlassQualityPolicy.packageBlur(0), 0);
      expect(LiquidGlassQualityPolicy.packageBlur(14), closeTo(4.9, 0.001));
      expect(LiquidGlassQualityPolicy.packageBlur(100), 20);
    });
  });
}
