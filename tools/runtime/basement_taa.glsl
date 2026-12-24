#[compute]

#version 450

#VERSION_DEFINES

// Temporal stabilization at presentation resolution. The NGX result is
// unjittered. Only the depth and velocity lookups use the input-grid jitter.
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(rgba16f, set = 0, binding = 0) uniform restrict readonly image2D reconstructed;
layout(set = 0, binding = 1) uniform sampler2D depth_map;
layout(set = 0, binding = 2) uniform sampler2D velocity_map;
layout(set = 0, binding = 3) uniform sampler2D previous;
layout(rgba16f, set = 0, binding = 4) uniform restrict writeonly image2D history;
layout(rgba16f, set = 0, binding = 5) uniform restrict writeonly image2D output_frame;

layout(push_constant, std430) uniform Params {
    vec2 jitter;
    float history_weight;
    float reset;
} params;

float luma(vec3 c) {
    return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

void main() {
    ivec2 pixel = ivec2(gl_GlobalInvocationID.xy);
    ivec2 size = imageSize(reconstructed);
    if (any(greaterThanEqual(pixel, size))) {
        return;
    }
    vec2 uv = (vec2(pixel) + 0.5) / vec2(size);
    ivec2 source_size = textureSize(depth_map, 0);
    ivec2 src = clamp(ivec2(uv * vec2(source_size) + params.jitter), ivec2(0), source_size - 1);
    float depth = texelFetch(depth_map, src, 0).r;
    vec2 motion = texelFetch(velocity_map, src, 0).rg;
    vec2 old_uv = uv + motion;
    vec2 border = 0.5 / vec2(size);
    vec3 current = imageLoad(reconstructed, pixel).rgb;
    vec3 result = current;
    // UV velocity maps a pixel in the current frame to the previous one.
    // The alpha of each private history holds reversed Z, never opacity.
    if (params.reset == 0.0 && all(greaterThanEqual(old_uv, border)) && all(lessThanEqual(old_uv, 1.0 - border))) {
        vec4 old = textureLod(previous, old_uv, 0.0);
        float dz = abs(old.a - depth) / max(max(depth, old.a), 0.0001);
        float speed = length(motion * vec2(size));
        float trust = (1.0 - smoothstep(0.025, 0.112, dz)) * (1.0 - smoothstep(3.0, 29.0, speed));
        if (trust > 0.0) {
            // Clip in the current cross, with a small tolerance for subpixel
            // highlights. Do not mix in adjacent colors on stationary edges.
            ivec2 lim = size - 1;
            vec3 l = imageLoad(reconstructed, max(pixel - ivec2(1,0), ivec2(0))).rgb;
            vec3 r = imageLoad(reconstructed, min(pixel + ivec2(1,0), lim)).rgb;
            vec3 u = imageLoad(reconstructed, max(pixel - ivec2(0,1), ivec2(0))).rgb;
            vec3 d = imageLoad(reconstructed, min(pixel + ivec2(0,1), lim)).rgb;
            vec3 lo = min(current, min(min(l,r), min(u,d)));
            vec3 hi = max(current, max(max(l,r), max(u,d)));
            float y = max(0.0, luma(current));
            float old_y = max(0.0, luma(old.rgb));
            float delta = abs(old_y - y) / (0.03 + max(old_y,y));
            float detail = luma(hi-lo) / (0.025 + luma(hi));
            float margin = 0.0007 + 0.012 * y;
            vec3 bounded = clamp(old.rgb, lo - margin, hi + margin);
            // Give fast changes in illumination (including flash frames) full
            // authority. A stable flat area does not need another long history.
            float stable = 1.0 - smoothstep(0.28, 0.83, delta);
            float weight = params.history_weight * trust * stable * mix(0.46, 1.0, smoothstep(0.025, 0.43, detail));
            result = mix(current, bounded, weight);
        }
    }
    imageStore(history, pixel, vec4(result, depth));
    imageStore(output_frame, pixel, vec4(result, 1.0));
}

