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
    vec2 uv = qt_TexCoord0;
    vec2 d = texelStep * 0.5;
    vec2 x = vec2(2.0 * d.x, 0.0);
    vec2 y = vec2(0.0, 2.0 * d.y);
    vec4 sum = texture(source, uv + x) + texture(source, uv - x)
             + texture(source, uv + y) + texture(source, uv - y);
    sum += 2.0 * (texture(source, uv + d) + texture(source, uv - d)
                + texture(source, uv + vec2(d.x, -d.y))
                + texture(source, uv + vec2(-d.x, d.y)));
    fragColor = sum * (qt_Opacity / 12.0);
}
