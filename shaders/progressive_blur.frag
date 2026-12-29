#version 460 core
#include <flutter/runtime_effect.glsl>

// Progressive backdrop blur for the Miuix top bar.
//
// Used as the image filter of a BackdropFilter on Impeller, so the engine binds
// the captured backdrop to uTexture. The blur radius follows a smooth vertical
// ramp inside the blurred rect (uRegion) while the surface tint fades over the
// same span. Two passes (horizontal then vertical) combine into a separable
// 2-D Gaussian; the same widget instance only needs one clip rect.

uniform vec2 uSize; // engine: input texture size in pixels
uniform vec2 uDirection; // (1, 0) horizontal, (0, 1) vertical
uniform float uMaxSigma; // strongest blur sigma, in logical pixels
uniform vec2 uViewSize; // view size in logical pixels
uniform vec4 uRegion; // blurred rect as LTRB fractions of the view
uniform float uHold; // 0..1 fraction of the rect kept at full blur
uniform sampler2D uTexture; // engine: the captured backdrop

out vec4 fragColor;

const int kTaps = 12;

vec4 tap(vec2 uv) {
  vec2 halfTexel = 0.5 / uSize;
  return texture(uTexture, clamp(uv, uRegion.xy + halfTexel, uRegion.zw - halfTexel));
}

void main() {
  vec2 uv = FlutterFragCoord().xy / uSize;
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif

  float span = max(uRegion.w - uRegion.y, 0.00001);
  float local = clamp((uv.y - uRegion.y) / span, 0.0, 1.0);
  float strength = 1.0 - smoothstep(uHold, 1.0, local);
  float sigma = uMaxSigma * strength * (uSize.y / max(uViewSize.y, 1.0));
  if (sigma < 0.5) {
    fragColor = tap(uv);
    return;
  }

  float stepPx = (3.0 * sigma) / float(kTaps);
  vec2 stepUv = uDirection * stepPx / uSize;
  vec4 sum = tap(uv);
  float total = 1.0;
  for (int i = 1; i <= kTaps; i++) {
    float x = float(i) * stepPx;
    float w = exp(-(x * x) / (2.0 * sigma * sigma));
    sum += tap(uv + stepUv * float(i)) * w;
    sum += tap(uv - stepUv * float(i)) * w;
    total += 2.0 * w;
  }
  fragColor = sum / total;
}
