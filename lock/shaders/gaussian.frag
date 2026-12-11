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
    // Sigma 16, truncated at three standard deviations. Both passes operate
    // on at most a 512-pixel long edge, with RGBA16F between every pass.
    vec4 sum = texture(source, qt_TexCoord0);
    float total = 1.0;
    for (int i = 1; i <= 48; ++i) {
        float weight = exp(-float(i * i) / 512.0);
        vec2 offset = texelStep * float(i);
        sum += weight * (texture(source, clamp(qt_TexCoord0 + offset, 0.0, 1.0))
                       + texture(source, clamp(qt_TexCoord0 - offset, 0.0, 1.0)));
        total += 2.0 * weight;
    }
    fragColor = (sum / total) * qt_Opacity;
}
