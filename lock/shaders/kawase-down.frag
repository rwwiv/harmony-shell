#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 texelStep;
};
layout(binding = 1) uniform sampler2D source;

void main() {
    // Bilinear taps around the center blend a wider area at each smaller level.
    vec2 uv = qt_TexCoord0;
    vec2 d = texelStep * 0.5;
    vec4 sum = 4.0 * texture(source, uv);
    sum += texture(source, uv + d);
    sum += texture(source, uv - d);
    sum += texture(source, uv + vec2(d.x, -d.y));
    sum += texture(source, uv + vec2(-d.x, d.y));
    fragColor = sum * (qt_Opacity / 8.0);
}
