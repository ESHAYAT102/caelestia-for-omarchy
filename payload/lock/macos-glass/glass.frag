#version 440
// Liquid glass for the lock screen clock: refracts the backdrop through the
// glyph shapes, with a bright rim, a soft inner shade and a faint drop shadow.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;        // item size in pixels
    float refract_px; // refraction strength in pixels
    float rim;        // rim light strength
    float tint;       // milky tint inside the glass
    vec2 origin;      // item position inside the backdrop, in pixels
    vec2 stage;       // backdrop size in pixels
    float soft;       // smoothing radius of the height field, in pixels
};
layout(binding = 1) uniform sampler2D mask;     // sharp white glyphs
layout(binding = 2) uniform sampler2D backdrop; // what is behind the clock

// Glyph coverage smoothed over a disc, used as the glass height.
float height(vec2 uv, vec2 px) {
    float acc = texture(mask, uv).a;
    for (int i = 0; i < 20; i++) {
        float r = sqrt((float(i) + 0.5) / 20.0);
        float t = float(i) * 2.399963;
        acc += texture(mask, uv + vec2(cos(t), sin(t)) * r * soft * px).a;
    }
    return acc / 21.0;
}

vec3 sampleBackdrop(vec2 uv) {
    return texture(backdrop, (origin + uv * size) / stage).rgb;
}

void main() {
    vec2 uv = qt_TexCoord0;
    vec2 px = 1.0 / size;
    float a = texture(mask, uv).a;

    // Height field from the smoothed mask; its slope is the surface normal.
    float d = 2.0;
    float hx = height(uv + vec2(d * px.x, 0.0), px) - height(uv - vec2(d * px.x, 0.0), px);
    float hy = height(uv + vec2(0.0, d * px.y), px) - height(uv - vec2(0.0, d * px.y), px);
    vec2 g = vec2(hx, hy) / (2.0 * d);          // per pixel
    float edge = clamp(length(g) * 9.0, 0.0, 1.0); // 0 in the flat middle, 1 on the rim
    vec3 n = normalize(vec3(-g * 14.0, 1.0));

    // Soft shadow under the glass.
    float sh = height(uv - vec2(0.0, 7.0 * px.y), px);
    float shadow = sh * (1.0 - a) * 0.05;

    // Refraction: the backdrop is pulled inward at the rim (a lens), with a
    // little dispersion between the colour channels.
    vec2 off = -n.xy * refract_px * px;
    vec3 col;
    col.r = sampleBackdrop(uv + off * 1.00).r;
    col.g = sampleBackdrop(uv + off * 1.12).g;
    col.b = sampleBackdrop(uv + off * 1.24).b;

    // Glass body: slightly lifted and milky, darker toward the lower rim.
    vec3 lightDir = normalize(vec3(-0.55, -0.75, 0.45));
    float facing = dot(normalize(n.xy + vec2(1e-5)), normalize(lightDir.xy));
    col = mix(col, vec3(1.0), tint);
    float lum = dot(col, vec3(0.299, 0.587, 0.114));
    col = mix(vec3(lum), col, 1.25); // keep the backdrop colour from going grey
    col *= 1.0 - 0.03 * edge * clamp(-facing, 0.0, 1.0);

    // Rim: a bright line all around, strongest on the lit (top left) and the
    // opposite (bottom right) edges, as on Apple's glass.
    float lit = pow(clamp(facing, 0.0, 1.0), 1.5);
    float back = pow(clamp(-facing, 0.0, 1.0), 2.0);
    float rimAmt = smoothstep(0.15, 0.9, edge) * (0.30 + 0.70 * lit + 0.35 * back);
    col += vec3(1.0) * rimAmt * rim;
    // Specular glint on the lit edge.
    float spec = pow(max(dot(n, normalize(lightDir + vec3(0.0, 0.0, 1.0))), 0.0), 40.0);
    col += vec3(1.0) * spec * 0.12 * edge;

    vec4 glass = vec4(clamp(col, 0.0, 1.0), 1.0) * a;
    vec4 outside = vec4(0.0, 0.0, 0.0, shadow) * (1.0 - a);
    fragColor = (glass + outside) * qt_Opacity;
}
