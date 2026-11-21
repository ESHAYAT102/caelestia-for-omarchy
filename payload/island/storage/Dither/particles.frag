#version 440
// The drain's pixel dust: hash-driven particles that leave the shrinking edge of the Caches / Trash segment.
// Fully procedural from one time uniform, so a QML NumberAnimation is all that drives it.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;      // design units of the item
    vec2 origin;        // where the bar's origin is inside it
    vec4 k0;            // t0, t1, xStart (bar coords), freedPx
    vec4 k1;            // kind (1 caches, 2 trash), rate, alpha, time
    vec4 k2;            // spread, bias, barHeight, unused
} u;

const int LANES = 300;
float hash(float n) { n = sin(n * 127.1 + 311.7) * 43758.5453; return n - floor(n); }

// how far the drain has got at time t (0..1): the reference's curve, as a closed form (a long ease-out)
float frac(float kind, float t) {
    float u = kind < 1.5 ? (t - 11.9) / 2.6 : (t - 15.0) / 2.5;
    return 1.0 - pow(1.0 - clamp(u, 0.0, 1.0), 1.9);
}

void main() {
    vec2 P = qt_TexCoord0 * u.itemSize - u.origin;
    float t0 = u.k0.x, t1 = u.k0.y, xStart = u.k0.z, freedPx = u.k0.w;
    float kind = u.k1.x, rate = u.k1.y, alphaK = u.k1.z, time = u.k1.w;
    float seed = kind < 1.5 ? 1.0 : 7.0, life = 0.9, BH = u.k2.z;
    vec3 pal[4];
    if (kind < 1.5) pal = vec3[4](vec3(255, 166, 92), vec3(255, 214, 170), vec3(255, 255, 255), vec3(249, 115, 22));
    else            pal = vec3[4](vec3(255, 120, 130), vec3(255, 200, 205), vec3(255, 255, 255), vec3(239, 68, 68));
    vec4 acc = vec4(0.0);
    float nmax = floor(min(time, t1) * rate);
    for (int j = 0; j < LANES; j++) {
        float n = nmax - float(j);
        float ts = n / rate;
        if (ts < t0) break;
        float age = time - ts;
        if (age > life) break;
        if (age < 0.0) continue;
        float r1 = hash(n + seed * 1000.0), r2 = hash(n * 1.7 + seed * 13.0), r3 = hash(n * 2.3 + 5.0 + seed), r4 = hash(n * 3.1 + 9.0), r5 = hash(n * 0.7 + seed * 3.0);
        float amp = min(clamp((ts - t0) / 0.25, 0.0, 1.0), clamp((t1 - ts) / 0.7, 0.0, 1.0));
        if (r5 > amp) continue;
        float xf = xStart - freedPx * frac(kind, ts);
        float px0 = xf + (r1 - u.k2.y) * u.k2.x - 5.0, py0 = r2 * BH;
        float vy = -(50.0 + r3 * 240.0 * (0.4 + 0.6 * r4)), vx = (r1 - 0.5) * 36.0 - 8.0;
        float px = px0 + vx * age, py = py0 + vy * age + 260.0 * age * age * 0.18;
        float a = pow(1.0 - age / life, 0.85) * (0.7 + 0.3 * r4) * alphaK;
        float sz = (r3 < 0.7 ? 3.6 : r3 < 0.95 ? 5.4 : 7.2) * (1.0 - 0.2 * age);
        vec2 g = vec2(floor(px / 3.6 + 0.5), floor(py / 3.6 + 0.5)) * 3.6;
        if (P.x >= g.x && P.x < g.x + sz && P.y >= g.y && P.y < g.y + sz) {
            vec3 c = pal[int(floor(r4 * 4.0)) % 4] / 255.0;
            acc = vec4(c * a, a) + acc * (1.0 - a);
        }
    }
    fragColor = acc * u.qt_Opacity;
}
