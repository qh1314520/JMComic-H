// Adapted from dock-gl.js (simot0etf, MIT). Both passes operate in dp.
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uPress; // -1 for the bar, 0..1 for the lens
uniform float uPixelRatio;
uniform vec2 uCenter;
uniform vec2 uHalfSize;
uniform float uLight;
uniform sampler2D u_texture;
out vec4 fragColor;

float sdCapsule(vec2 p, vec2 halfSize) {
  float r = min(halfSize.x, halfSize.y);
  vec2 q = abs(p) - halfSize + r;
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

vec3 sampleBase(vec2 localPoint) {
  vec2 uv = (uSize * 0.5 + localPoint * uPixelRatio) / uSize;
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  return texture(u_texture, clamp(uv, 0.0, 1.0)).rgb;
}

void main() {
  vec2 point = FlutterFragCoord().xy;
#ifdef IMPELLER_TARGET_OPENGLES
  point.y = uSize.y - point.y;
#endif
  vec2 p = (point - uCenter) / uPixelRatio;
  float r = min(uHalfSize.x, uHalfSize.y);
  // Distance and analytical normal of the capsule. Cast the shadow outside
  // the lens only: magnification must always sample the unshadowed backdrop.
  float d = sdCapsule(p, uHalfSize);
  bool bar = uPress < 0.0;
  float ds = sdCapsule(p - vec2(0.0, bar ? 6.0 : 7.0), uHalfSize);
  vec2 normal = normalize(vec2(
    sdCapsule(p + vec2(.5,0.0),uHalfSize) - sdCapsule(p - vec2(.5,0.0),uHalfSize),
    sdCapsule(p + vec2(0.0,.5),uHalfSize) - sdCapsule(p - vec2(0.0,.5),uHalfSize)
  ) + vec2(.000001));
  float shade = bar ? mix(.18, .08, uLight) * (1.0 - smoothstep(-4.0, 20.0, ds))
                    : .22 * uPress * (1.0 - smoothstep(-6.0, 18.0, ds));
  vec3 result = sampleBase(p) * (1.0 - shade);
  if (d < .5) {
    vec2 n = normal;
    float coverage = clamp(.5 - d, 0.0, 1.0);
    if (bar) {
      float k = clamp(1.0 + d / 12.0, 0.0, 1.0);
      vec2 q = p - n * k * k * 6.0;
      vec3 blurred = vec3(0.0);
      for (int x = -2; x <= 2; x++) {
        for (int y = -2; y <= 2; y++) {
          blurred += sampleBase(q + vec2(float(x), float(y)) * 2.4);
        }
      }
      vec3 tint = mix(vec3(.09,.09,.10), vec3(.97,.97,.98), uLight);
      vec3 base = mix(blurred / 25.0, tint, .66);
      float edge = 1.0 - smoothstep(0.0, 1.4, -d);
      float light = max(0.0, dot(n, normalize(vec2(-.4,-1.0))));
      base = mix(base, vec3(1.0), edge * mix(.4,.55,uLight) * (.2 + .6 * light));
      result = mix(result, base, coverage);
    } else {
      float k = pow(clamp(1.0 + d / (r * .42), 0.0, 1.0), 2.5);
      // ① 放大 — sample closer to the center.
      vec2 q = p / mix(1.0, 1.28, uPress);
      // ② 折射 — bend the outer 42% inward.
      q -= n * k * 9.0 * uPress;
      // ③ 彩边 — separate the red and blue samples near the rim.
      vec2 ca = -n * k * 1.6 * uPress;
      vec3 g = vec3(sampleBase(q + ca).r, sampleBase(q).g, sampleBase(q - ca).b);
      // Keep saturated Apple blue intact under the glass.
      float neutral = 1.0 - smoothstep(.08, .45, g.b - g.r);
      g += (g * .04 + .03) * uPress * neutral;
      float rim = 1.0 - smoothstep(0.0, 1.6, -d);
      float light = dot(n, normalize(vec2(-.5, -1.0)));
      float top = max(0.0, light);
      g = mix(g, vec3(1.0), rim * uPress * (.25 + .6 * top + .35 * max(0.0, -light)));
      g = mix(g, vec3(.35), uLight * uPress * .35 *
              (1.0 - smoothstep(0.0, 2.2, -d)) * (1.0 - top));
      result = mix(result, g, coverage * smoothstep(0.0, .35, uPress));
    }
  }
  fragColor = vec4(result, 1.0);
}
