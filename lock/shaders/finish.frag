#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 veilColor;
    float veilOpacity;
    float ditherStrength;
};
layout(binding = 1) uniform sampler2D source;
layout(binding = 2) uniform sampler2D noiseSource;

void main() {
    vec4 sampleColor = texture(source, qt_TexCoord0);
    // Resolve transparent image pixels over the same opaque neutral backing.
    vec3 opaque = sampleColor.rgb + veilColor.rgb * (1.0 - sampleColor.a);
    vec3 color = mix(opaque, veilColor.rgb, clamp(veilOpacity, 0.0, 1.0));

    // Independent blue-noise alpha tiles, differenced into zero-mean triangular
    // noise. Fixed physical-pixel coordinates avoid temporal shimmer.
    vec2 coordinate = mod(floor(gl_FragCoord.xy), 64.0) + vec2(0.5);
    coordinate /= vec2(128.0, 64.0);
    float noise = texture(noiseSource, coordinate).a
                - texture(noiseSource, coordinate + vec2(0.5, 0.0)).a;
    float dither = noise * clamp(ditherStrength, 0.0, 3.0) / 255.0;
    fragColor = vec4(clamp(color + vec3(dither), 0.0, 1.0), 1.0) * qt_Opacity;
}
