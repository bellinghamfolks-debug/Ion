#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// Mihrab's shaders. They run per pixel on the GPU through SwiftUI's colorEffect, on top of the
// sky that Canvas draws, so every surface keeps a correct still image when animation is off.

static float hash21(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

static float valueNoise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    float a = hash21(i);
    float b = hash21(i + float2(1, 0));
    float c = hash21(i + float2(0, 1));
    float d = hash21(i + float2(1, 1));
    float2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

static float fbm(float2 p) {
    float v = 0.0;
    float a = 0.5;
    for (int i = 0; i < 4; i++) {
        v += a * valueNoise(p);
        p = p * 2.03 + float2(1.7, 9.2);
        a *= 0.5;
    }
    return v;
}

/// Living sky: high clouds that drift and catch the sun's colour, soft light shafts when the
/// sun is low, golden dust motes in the evening light, and blue-noise dithering so the long
/// gradients never band on any display.
///
/// size: view size in points; time: seconds; glow: sun/moon halo colour; sun: sun position
/// in 0...1 view coordinates; sunLow: 0...1 how close the sun is to the horizon (and visible);
/// clouds: 0...1 cover; dust: 0...1 amount of motes; horizon: horizon line in 0...1.
[[ stitchable ]] half4 mihrabSky(float2 position, half4 color, float2 size, float time, half4 glow,
                                 float2 sun, float sunLow, float clouds, float dust, float horizon) {
    float2 uv = position / size;
    float aspect = size.x / max(size.y, 1.0);
    half3 c = color.rgb;

    // High clouds: stretched noise drifting slowly sideways, only above the horizon.
    if (clouds > 0.01 && uv.y < horizon) {
        float2 cp = float2(uv.x * 2.6 * aspect + time * 0.012, uv.y * 8.0 + time * 0.002);
        float n = fbm(cp);
        float band = smoothstep(0.02, 0.3, uv.y) * (1.0 - smoothstep(horizon * 0.72, horizon * 0.98, uv.y));
        float density = smoothstep(0.62 - clouds * 0.22, 0.92, n) * band * clouds;
        float d = distance(uv * float2(aspect, 1.0), sun * float2(aspect, 1.0));
        half3 lit = mix(half3(1.0), glow.rgb, half(0.55 + 0.4 * sunLow));
        half3 cloud = lit * half(0.78 + 0.35 * exp(-d * 2.5));
        c = mix(c, cloud, half(density * 0.6));
    }

    // Light shafts radiating from a low sun.
    if (sunLow > 0.05) {
        float2 dir = (uv - sun) * float2(aspect, 1.0);
        float angle = atan2(dir.y, dir.x);
        float rays = 0.5 + 0.5 * sin(angle * 18.0 + time * 0.05) * sin(angle * 7.0 - time * 0.03);
        float fall = exp(-length(dir) * 2.2);
        c += glow.rgb * half(rays * fall * sunLow * 0.10);
    }

    // Golden motes drifting upward in the warm light (Asr and Maghrib).
    if (dust > 0.01 && uv.y < horizon) {
        float2 grid = position / 26.0 + float2(0.0, time * 0.35);
        float2 cell = floor(grid);
        float h = hash21(cell);
        if (h > 0.86) {
            float2 local = fract(grid) - 0.5 + 0.3 * float2(sin(time * 0.7 + h * 40.0), cos(time * 0.5 + h * 17.0));
            float mote = smoothstep(0.08, 0.0, length(local));
            float flicker = 0.6 + 0.4 * sin(time * (1.0 + h * 3.0) + h * 30.0);
            float near = exp(-distance(uv, sun) * 1.6);
            c += glow.rgb * half(mote * flicker * dust * (0.25 + near) * 0.55);
        }
    }

    // Blue-noise style dithering (±0.5/255) removes banding in the gradient.
    float dither = (hash21(position + fract(time)) - 0.5) / 255.0;
    c += half3(dither);
    return half4(c, color.a);
}

/// Aged paper for the manuscript reading theme: fibres, slow mottling and darker edges.
[[ stitchable ]] half4 manuscriptPaper(float2 position, half4 color, float2 size, float strength) {
    float2 uv = position / size;
    float mottling = fbm(position / 140.0) - 0.5;
    float fibres = fbm(float2(position.x / 3.0, position.y / 60.0)) - 0.5;
    float2 e = min(uv, 1.0 - uv);
    float vignette = smoothstep(0.0, 0.18, min(e.x, e.y));
    half3 c = color.rgb;
    c *= half(1.0 + mottling * 0.07 * strength + fibres * 0.035 * strength);
    c *= half(mix(0.86, 1.0, vignette * (1.0 - 0.0 * strength)));
    float grain = (hash21(position) - 0.5) * 0.03 * strength;
    c += half3(grain);
    return half4(c, color.a);
}

/// A sweep of light across gold leaf, for ornaments at moments of completion.
[[ stitchable ]] half4 goldSheen(float2 position, half4 color, float2 size, float progress) {
    float2 uv = position / size;
    float band = (uv.x + uv.y * 0.6) - (progress * 2.0 - 0.4);
    float sheen = exp(-band * band * 60.0);
    half3 c = color.rgb + half3(1.0, 0.93, 0.75) * half(sheen * 0.55) * color.a;
    return half4(c, color.a);
}
