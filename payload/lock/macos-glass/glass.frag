#version 440
// Glass lettering for the lock screen clock: translucent white fill, like the
// password field, with a hairline light edge that is brightest top left.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;   // item size in pixels
    float fill;  // body alpha
    float rim;   // edge alpha
    float soft;  // smoothing radius in pixels
};
layout(binding = 1) uniform sampler2D mask; // white glyphs

float height(vec2 uv, vec2 px) {
    float acc = texture(mask, uv).a;
    for (int i = 0; i < 12; i++) {
        float r = sqrt((float(i) + 0.5) / 12.0);
        float t = float(i) * 2.399963;
        acc += texture(mask, uv + vec2(cos(t), sin(t)) * r * soft * px).a;
    }
    return acc / 13.0;
}

void main() {
    vec2 uv = qt_TexCoord0;
    vec2 px = 1.0 / size;
    float a = texture(mask, uv).a;
    float d = 1.5;
    float hx = height(uv + vec2(d * px.x, 0.0), px) - height(uv - vec2(d * px.x, 0.0), px);
    float hy = height(uv + vec2(0.0, d * px.y), px) - height(uv - vec2(0.0, d * px.y), px);
    vec2 g = vec2(hx, hy);
    float edge = smoothstep(0.02, 0.22, length(g));
    // Lit from the top left: edges facing that way glow, the rest keep a faint line.
    float lit = clamp(dot(normalize(-g + vec2(1e-5)), normalize(vec2(-0.6, -0.8))) * 0.5 + 0.5, 0.0, 1.0);
    float alpha = fill + rim * edge * (0.45 + 0.55 * lit);
    alpha = clamp(alpha, 0.0, 1.0) * a;
    fragColor = vec4(vec3(1.0) * alpha, alpha) * qt_Opacity;
}
