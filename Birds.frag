// Compile with: /usr/lib64/qt6/bin/qsb --qt6 -o Birds.frag.qsb Birds.frag
// Flying dots for the lean renderer: `src` holds one texel per dot cell.
#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float cell;     // dot pitch, logical px
    float fill;     // dot size / pitch
    vec2 size;      // item size, logical px
    vec2 grid;      // texture size in cells
    vec4 ink;
};
layout(binding = 1) uniform sampler2D src;

void main() {
    vec2 g = qt_TexCoord0 * size / cell;
    vec2 f = fract(g);
    if (f.x > fill || f.y > fill) { fragColor = vec4(0.0); return; }
    float a = texture(src, (floor(g) + 0.5) / grid).a;
    fragColor = vec4(ink.rgb, 1.0) * ink.a * a * qt_Opacity;
}
