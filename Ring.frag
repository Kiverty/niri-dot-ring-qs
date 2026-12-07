// Compile with: /usr/lib64/qt6/bin/qsb --qt6 -o Ring.frag.qsb Ring.frag
#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;     // shimmer clock, seconds
    float cell;     // dot pitch, logical px
    float fill;     // dot size / pitch
    float nowGain;
    float wasGain;
    float corner;   // window corner radius, logical px
    vec2 origin;    // top-left of this item, screen-local logical px
    vec2 size;      // size of this item, logical px
    vec4 now;       // x, y, w, h (screen-local)
    vec4 was;
    vec4 ink;
};

const float TAU = 6.28318530718;

// Signed distance from p to the rounded rect r.
float sdBox(vec2 p, vec4 r, float rad) {
    vec2 b = r.zw * 0.5;
    float k = min(rad, min(b.x, b.y));
    vec2 q = abs(p - (r.xy + b)) - b + k;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - k;
}

// Clockwise distance round the edge of r from its top-left, for a point outside r.
float along(vec2 p, vec4 r) {
    vec2 q = clamp(p, r.xy, r.xy + r.zw);
    vec2 lo = q - r.xy;
    vec2 hi = r.xy + r.zw - q;
    float m = min(min(lo.x, lo.y), min(hi.x, hi.y));
    if (m == lo.y) return lo.x;
    if (m == hi.x) return r.z + lo.y;
    if (m == hi.y) return r.z + r.w + hi.x;
    return 2.0 * r.z + r.w + hi.y;
}

float tone(vec2 p, vec4 r) {
    if (r.z <= 0.0 || r.w <= 0.0) return 0.0;
    float d = sdBox(p, r, corner);
    if (d < 0.0) return 0.0;
    float s = along(p, r);
    // Round the wave counts so the shimmer has no seam at the top-left corner.
    float per = 2.0 * (r.z + r.w);
    float k1 = TAU * max(1.0, floor(0.021 * per / TAU + 0.5)) / per;
    float k2 = TAU * max(1.0, floor(0.057 * per / TAU + 0.5)) / per;
    float w = 0.42 + 0.34 * sin(s * k1 - time * 1.9) + 0.2 * sin(s * k2 + time * 1.1);
    return w * exp(-d / 5.5);
}

void main() {
    vec2 p = origin + qt_TexCoord0 * size;
    vec2 g = p / cell;
    vec2 c = floor(g);
    // Square dots: `fill` of each cell, the rest is gap.
    vec2 f = fract(g);
    if (f.x > fill || f.y > fill) { fragColor = vec4(0.0); return; }

    vec2 centre = (c + 0.5) * cell;
    float t = tone(centre, now) * nowGain + tone(centre, was) * wasGain;
    float order = fract(dot(c, vec2(0.7548776662, 0.5698402910))) * 0.94 + 0.03;
    fragColor = t > order ? vec4(ink.rgb, 1.0) * ink.a * qt_Opacity : vec4(0.0);
}
