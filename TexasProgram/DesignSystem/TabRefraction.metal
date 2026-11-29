#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// Sample the clear middle and the beveled perimeter separately. Dispersion only
// separates colors where the underlying image actually contains an edge.
[[ stitchable ]] half4 tabRefraction(float2 position, SwiftUI::Layer source,
                                     float2 center, float2 extent, float drawRim) {
    float radius = max(1.0f, min(extent.x, extent.y));
    float2 p = position - center;
    float2 cap = p - clamp(p, -max(extent - radius, 0.0f), max(extent - radius, 0.0f));
    float depth = radius - length(cap);
    if (depth <= 0.0f) return half4(0);
    float2 normal = cap / max(length(cap), 0.001f);
    float bevel = 1.0f - smoothstep(0.0f, 9.0f, depth);
    float2 coord = position - p * 0.095f - normal * (7.2f * bevel);
    float2 dispersion = normal * (2.0f * bevel);
    half4 r = source.sample(coord - dispersion);
    half4 g = source.sample(coord);
    half4 b = source.sample(coord + dispersion);
    half4 pixel = half4(r.r, g.g, b.b, max(max(r.a, g.a), b.a));

    float rim = (1.0f - smoothstep(0.35f, 1.15f, depth)) * drawRim;
    float light = dot(normal, normalize(float2(-0.42f, -1.0f)));
    pixel.rgb *= half(1.0f - rim * (0.18f + 0.12f * max(-light, 0.0f)));
    half gleam = half(rim * (0.14f + 0.48f * max(light, 0.0f)));
    pixel.rgb = mix(pixel.rgb, half3(1), gleam);
    pixel.a = max(pixel.a, gleam);
    return pixel * half(smoothstep(0.0f, 0.65f, depth));
}
