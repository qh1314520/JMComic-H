#include <flutter/runtime_effect.glsl>

// Tab optics adapted from GlassTabBar / unzoid liquid-glass (MIT, see
// assets/licenses/liquid-glass-LICENSE.txt). Explicit page and icon samplers
// adapted from dock-gl.js by simot0etf (MIT).
uniform vec4 sceneRect;
uniform vec4 barRect;
uniform vec4 lensRect;
uniform float amount;
uniform float lift;
uniform vec2 faceSize;
uniform vec4 tint;
uniform vec3 accentColor;
uniform sampler2D page;
uniform sampler2D icons;
uniform sampler2D frostedPage;
out vec4 result;

// Outward normal and signed distance, in logical pixels.
vec3 capsule(vec2 p, vec2 h) {
    float r = min(h.x, h.y);
    vec2 v = p - clamp(p, r - h, h - r);
    float l = length(v);
    return vec3(v / max(l, 0.0001), l - r);
}

float profile(float depth, float band) {
    float t = clamp(depth / max(band, 0.0001), 0.0, 1.0);
    return 1.0 - sqrt(t * (2.0 - t));
}

vec3 feed(vec2 p) {
    vec4 s = texture(page, clamp((p - sceneRect.xy) / sceneRect.zw, 0.0, 1.0));
    return s.rgb + (1.0 - s.a) * tint.rgb;
}

vec3 frost(vec2 p) {
    vec4 s = texture(frostedPage, clamp((p - sceneRect.xy) / sceneRect.zw, 0.0, 1.0));
    return s.rgb + (1.0 - s.a) * tint.rgb;
}

// Reconstruct the moving face in the same space as the live BackdropFilter.
// The gap between this contour and the lens reveals the page and its shadow.
vec3 ground(vec2 p) {
    vec3 f = capsule(p - barRect.xy - barRect.zw * 0.5, faceSize * 0.5);
    vec3 outside = feed(p) * (1.0 - 0.08 * (1.0 - smoothstep(0.0, 22.0, f.z)));
    if (f.z > 0.6) return outside;
    vec3 glass = mix(frost(p - f.xy * 6.0 * profile(-f.z, 10.0)), tint.rgb, tint.a);
    float edge = 1.0 - smoothstep(0.0, 1.2, -f.z);
    // Match the subdued dark-mode face rim when it is seen through the lens.
    float rimStrength = mix(0.10, 0.55, step(0.5, tint.r));
    glass = mix(glass, vec3(1.0), edge * rimStrength * abs(f.y));
    return mix(outside, glass, 1.0 - smoothstep(-0.6, 0.6, f.z));
}

vec3 lensBackdrop(vec2 p) {
    vec3 f = capsule(p, lensRect.zw * 0.5);
    float depth = -f.z;
    if (depth <= 0.0) return ground(lensRect.xy + p);
    float size = min(lensRect.z, lensRect.w);
    // The rear ray bends the bar inward without zooming the page.
    float inner = min(60.0, 0.15 * size) * amount * profile(depth, min(20.0, 0.1 * size) * amount);
    float below = 9.0 * lift * profile(depth + inner, 36.0);
    vec3 back = ground(lensRect.xy + p + f.xy * (below * amount - inner));
    back *= 1.0 - mix(0.34, 0.075, step(0.5, tint.r)) * (1.0 - amount);
    return back;
}

// Keep icon ink in one optical sample. Dispersion belongs to the background
// rim and must never split a blue stroke into several coloured silhouettes.
float lensInk(vec2 p) {
    vec3 f = capsule(p, lensRect.zw * 0.5);
    float depth = -f.z;
    if (depth <= 0.0) return 0.0;
    float size = min(lensRect.z, lensRect.w);
    // Only the front ray magnifies the label mask.
    float bend = 0.2 * size * amount * profile(depth, 0.16 * size);
    float curl = 17.5 * amount * profile(depth + bend, 11.2);
    vec2 label = lensRect.xy + (p - f.xy * (bend + curl)) / (1.0 + 0.16 * lift);
    vec2 uv = (label - barRect.xy) / barRect.zw;
    float ink = texture(icons, clamp(uv, 0.0, 1.0)).a;
    return ink;
}

void main() {
    vec2 p = FlutterFragCoord().xy - lensRect.xy;
    vec3 f = capsule(p, lensRect.zw * 0.5);
    float depth = -f.z;
    vec3 seen = lensBackdrop(p);
    if (depth < 3.0 && depth > 0.0) {
        // Sample along the rotated normal only within the dispersive rim.
        vec2 ray = mat2(-0.258819, 0.965926, 0.965926, 0.258819) * f.xy
                 * (0.45 * amount);
        vec3 warm = lensBackdrop(p + ray);
        vec3 cool = lensBackdrop(p - ray);
        vec3 split = vec3(warm.r, (2.0 * seen.g + warm.g + cool.g) * 0.25, cool.b);
        seen = mix(seen, split, (1.0 - depth / 3.0) * amount * 0.35);
    }
    // Dispersion fades into the outermost rim instead of washing the face.
    seen = mix(seen, accentColor, lensInk(p));
    float shine = pow(abs(f.y), 3.0);
    float rim = 1.0 - smoothstep(0.0, 1.3, depth);
    seen *= 1.0 - rim * amount * (0.18 - 0.08 * shine);
    seen += (1.0 - seen) * amount * shine * 0.45 * (1.0 - smoothstep(0.4, 5.0, depth));
    float alpha = smoothstep(-0.35, 0.35, depth) * min(1.0, amount / 0.25);
    result = vec4(seen * alpha, alpha);
}
