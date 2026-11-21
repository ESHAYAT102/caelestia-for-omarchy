#version 440
// The storage bar: track, nine ordered-dithered segments, rims, separators, caps, scan head and glows,
// all in ONE fragment pass (no per-cell work on the CPU). Units are the design's own (the bar is 1078 x 160);
// the item is the bar plus a margin that carries the glow, so everything stays sharp at any scale.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;      // design units of the whole item
    vec2 origin;        // where the bar starts inside it
    vec4 s0; vec4 s1; vec4 s2; vec4 s3; vec4 s4; vec4 s5; vec4 s6; vec4 s7; vec4 s8;      // x0, x1, hover, tone factor
    vec4 c0; vec4 c1; vec4 c2; vec4 c3; vec4 c4; vec4 c5; vec4 c6; vec4 c7; vec4 c8;      // rgb, bayer phase (dx*8+dy)
    vec4 g0;            // dim, headAmt, headKind (0 none, 1 scan, 2 caches, 3 trash), headX
    vec4 g1;            // fillW, dotMul, glowIdle, glowHover
    vec4 g2;            // glowScan, scanShadow, headLine, wmRange
    vec4 g3;            // wmPow, headRange, headPow, bgScale
    vec4 g4;            // lit, litA, dotSize, dotA
    vec4 g5;            // litDim, bgDim, rimDim, toneDim
    vec4 g6;            // hoverBg, dotDim, hoverA, hoverB
    vec4 g7;            // time (quantised), jitterMix, changes per second, sparkle share
} u;
layout(binding = 1) uniform sampler2D prof;     // 22 rows x 9 segments, tone 0..1

const float CELL = 7.2;
const float BH = 160.0;
const int ROWS = 22;

float cov(float d, float aa) { return clamp(0.5 - d / aa, 0.0, 1.0); }
vec4 over(vec4 src, vec4 dst) { return src + dst * (1.0 - src.a); }          // premultiplied
vec4 lay(vec3 rgb, float a) { return vec4(rgb * a, a); }

float erfA(float x) {   // Abramowitz-Stegun 7.1.26
    float s = sign(x); x = abs(x);
    float t = 1.0 / (1.0 + 0.3275911 * x);
    float y = 1.0 - (((((1.061405429 * t - 1.453152027) * t) + 1.421413741) * t - 0.284496736) * t + 0.254829592) * t * exp(-x * x);
    return s * y;
}
float gaussEdge(float d, float sigma) { return 0.5 * (1.0 - erfA(d / (sigma * 1.41421356))); }
// box with its left / right corners rounded to rl / rr (0 = square)
float sdRBox(vec2 p, vec2 c, vec2 h, float rl, float rr) {
    float r = p.x < c.x ? rl : rr;
    vec2 q = abs(p - c) - (h - r);
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}
float sdBox(vec2 p, vec2 c, vec2 h) { vec2 q = abs(p - c) - h; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0); }

float bayerThr(int x, int y) {
    x = ((x % 8) + 8) % 8; y = ((y % 8) + 8) % 8;
    int rank = 0;
    for (int bit = 1; bit < 8; bit *= 2) {
        int xb = (x / bit) % 2, yb = (y / bit) % 2;
        rank = rank * 4 + 2 * ((xb + yb) % 2) + yb;
    }
    return (float(rank) + 0.5) / 64.0;
}

float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
// A sparse set of horizontal pairs exchange Bayer ranks on staggered beats.
float shimmerThr(int cx, int cy, int seg, int dx, int dy, float rate) {
    vec2 pairId = vec2(float(cx / 2 + seg * 131), float(cy));
    if (h21(pairId + 17.0) < u.g7.y) {
        float phase = h21(pairId + 31.0);
        if (mod(floor(u.g7.x * rate + phase), 2.0) > 0.5)
            cx = cx ^ 1;
    }
    return bayerThr(cx + dx, cy + dy);
}

float rowTone(int row, int segment, bool armed) {
    if (armed) return 0.62;
    float profile = texelFetch(prof, ivec2(row, segment), 0).r;
    float upperBand = 1.0 - smoothstep(3.0, 9.0, float(row));
    return mix(profile, 1.0, 0.23 * upperBand);
}

void main() {
    vec2 P = qt_TexCoord0 * u.itemSize - u.origin;
    float aa = max(fwidth(P.x), 1e-4);
    vec4 S[9] = vec4[9](u.s0, u.s1, u.s2, u.s3, u.s4, u.s5, u.s6, u.s7, u.s8);
    vec4 C[9] = vec4[9](u.c0, u.c1, u.c2, u.c3, u.c4, u.c5, u.c6, u.c7, u.c8);
    float dim = u.g0.x, headAmt = u.g0.y, headKind = u.g0.z, headX = u.g0.w;
    bool scanning = headKind > 0.5 && headKind < 1.5;
    float fillW = u.g1.x, dotMul = u.g1.y;
    float lit0 = u.g4.x, litA = u.g4.y, dotSize = u.g4.z, dotA = u.g4.w;
    const vec3 WHITE = vec3(1.0);

    // ---- track: well, faint sub-grid, 1px border
    vec2 th = vec2(539.0, 80.0);
    float sdT = sdBox(P, th, th - 22.0) - 22.0;
    float inTrack = cov(sdT, aa);
    vec4 col = lay(vec3(0x18, 0x19, 0x1c) / 255.0, inTrack);
    vec2 dg = abs(mod(P, 3.6) - 1.8);
    float dgh = 0.45; // half-size of the faint sub-grid dots (design units)
    float dotg = cov(max(dg.x, dg.y) - dgh, aa);
    col = over(lay(WHITE, 0.035 * dotg * inTrack), col);
    col = over(lay(vec3(0x21, 0x22, 0x25) / 255.0, cov(abs(sdT + 0.5) - 0.5, aa) * inTrack), col);

    // ---- the fill
    float R = P.x < fillW * 0.5 ? 22.0 : 9.0;
    float sdF = sdBox(P, vec2(fillW * 0.5, 80.0), vec2(fillW * 0.5, 80.0) - R) - R;
    float inFill = fillW > 1.0 ? cov(sdF, aa) : 0.0;
    if (inFill > 0.0) {
        int k = -1, first = -1, last = -1;
        for (int i = 0; i < 9; i++) {
            if (S[i].y - S[i].x > 0.6) { if (first < 0) first = i; last = i; }
            if (P.x >= S[i].x && P.x < S[i].y && S[i].y - S[i].x > 0.6) k = i;
        }
        vec3 colr = vec3(0x14, 0x15, 0x1a) / 255.0;
        if (k >= 0) {
            float x0 = S[k].x, w = S[k].y - S[k].x, h = S[k].z, f = S[k].w;
            vec3 sc = C[k].rgb;
            float ph = C[k].w; bool armed = ph >= 64.0; if (armed) ph -= 64.0;
            int dx = int(floor(ph / 8.0 + 0.01)), dy = int(ph + 0.01) - dx * 8;
            float lit = 0.86, bgA = 0.11, rimA = 0.9;
            if (dim > 0.0) {
                lit = mix(0.86, u.g5.x, dim); lit = mix(lit, 1.0, h);
                bgA = mix(0.11, u.g5.y, dim); bgA = mix(bgA, u.g6.x, h);
                rimA = mix(0.9, u.g5.z, dim); rimA = mix(rimA, 1.0, h);
            }
            // segment background: a soft vertical gradient of the segment's colour
            float y01 = clamp(P.y / BH, 0.0, 1.0);
            float ga = (y01 < 0.55 ? mix(1.5, 0.8, y01 / 0.55) : mix(0.8, 0.35, (y01 - 0.55) / 0.45)) * bgA * u.g3.w;
            colr = mix(colr, sc, ga);

            // the cell this pixel is in
            float lx = P.x - x0, ry = P.y - 0.8;
            int ci = int(floor(lx / CELL)), r = int(floor(ry / CELL));
            vec2 cl = vec2(lx - float(ci) * CELL, ry - float(r) * CELL);
            float cw = min(CELL, w - float(ci) * CELL);
            float mid = x0 + float(ci) * CELL + cw * 0.5;
            bool rowOk = r >= 0 && r < ROWS;
            bool edge = r == 0 || r == ROWS - 1;

            float tone = 1.0;
            if (rowOk && !edge) {
                float pr = rowTone(r, k, armed);
                int fb = ROWS - 1 - r;
                tone = pr * f;
                tone = tone * (1.0 + h * u.g6.z) + h * u.g6.w;
                if (fb == 1) tone = max(tone, 0.6);
                if (fb == 2) tone = max(tone, 0.28);
                if (r == 1) tone = max(tone, 0.4 * min(1.0, f));
            }
            float wm = 0.0;
            if (headKind > 0.5 && headKind < 1.5) {
                float dd = headX - mid;
                wm = dd < u.g2.w ? pow(clamp(1.0 - dd / u.g2.w, 0.0, 1.0), u.g3.x) * headAmt : 0.0;
                tone = mix(tone, 1.0, wm);
            } else if (headKind > 1.5 && (k == 7 || k == 8)) {
                float dd = abs(headX - mid) * (mid > headX ? 1.4 : 1.0);
                float kk = clamp(1.0 - dd / u.g3.y, 0.0, 1.0);
                wm = pow(kk, u.g3.z);
                tone = mix(tone, 1.0, kk * 0.75);
            }
            float inSq = 0.0;
            if (rowOk) {
                float rate = u.g7.z;
                bool on = tone > shimmerThr(ci, r, k, dx, dy, rate);
                bool spark = on && !edge && h21(vec2(float(ci + k * 17), float(r))) < u.g7.w;
                float xo = (CELL - lit0) * 0.5;
                // lit square, inset in its cell (a short last cell keeps its left part)
                vec2 lo = vec2(xo, xo), hi = vec2(xo + min(lit0, cw), xo + lit0);
                float dsq = max(max(lo.x - cl.x, cl.x - hi.x), max(lo.y - cl.y, cl.y - hi.y));
                float sq = cov(dsq, aa);
                if (on) inSq = sq;
                if (on) {
                    vec3 cc = mix(sc, WHITE, min(1.0, wm));
                    float a = wm > 0.0 ? mix(lit, 1.0, wm) * (edge ? 0.95 : 0.88) : lit * (edge ? min(1.0, litA * 1.08) : litA);
                    if (spark) { cc = mix(sc, WHITE, 0.6); a = max(a, mix(0.9, 1.0, h)); }
                    colr = mix(colr, cc, a * sq);
                } else {
                    if (wm > 0.05) colr = mix(colr, mix(sc, WHITE, 0.7), wm * 0.28 * sq);
                    if (!edge) {   // a small, pale marker where a cell is off
                        vec2 dc = cl - vec2(CELL * 0.5);
                        float dd2 = max(abs(dc.x), abs(dc.y)) - dotSize * 0.5;
                        float inCell = step(cl.x, cw);
                        float da = mix(dotA, u.g6.y, dim * (1.0 - h)) * dotMul;
                        colr = mix(colr, sc, da * cov(dd2, aa) * inCell);   // the segment's own colour, barely there
                    }
                }
            }
            // a soft halo around each lit square: the 3 x 3 cells around this pixel each add a falloff
            // from their lit square's edge (rows 0 and 21 are the solid rims, left out)
            float haloWeight = scanning ? headAmt * (1.0 - smoothstep(0.0, 3.0 * CELL, abs(headX - P.x))) : 1.0;
            if (haloWeight > 0.0 && P.y > 3.0 && P.y < BH - 3.0) {
                float halo = 0.0;
                for (int j = -1; j <= 1; j++) for (int i2 = -1; i2 <= 1; i2++) {
                    int nc = ci + i2, nr = r + j;
                    if (nr < 1 || nr > ROWS - 2) continue;
                    float ncx0 = x0 + float(nc) * CELL;
                    if (ncx0 < x0 - 0.01 || ncx0 + 1.0 > x0 + w) continue;
                    float tn = rowTone(nr, k, armed);
                    int fb2 = ROWS - 1 - nr;
                    tn *= f;
                    tn = tn * (1.0 + h * u.g6.z) + h * u.g6.w;
                    if (fb2 == 1) tn = max(tn, 0.6);
                    if (fb2 == 2) tn = max(tn, 0.28);
                    if (nr == 1) tn = max(tn, 0.4 * min(1.0, f));
                    if (tn > shimmerThr(nc, nr, k, dx, dy, u.g7.z)) {
                        vec2 c0 = vec2(ncx0 + CELL * 0.5, 0.8 + (float(nr) + 0.5) * CELL);
                        float dq = max(abs(P.x - c0.x), abs(P.y - c0.y)) - lit0 * 0.5;
                        halo += exp(-max(dq, 0.0) * 0.55);
                    }
                }
                colr = mix(colr, mix(sc, WHITE, 0.25), haloWeight * clamp(halo * 0.16 * lit, 0.0, 0.55) * (1.0 - inSq));
            }
            // top and bottom rims
            float rim = max(step(P.y, 2.0), step(BH - 2.0, P.y));
            colr = mix(colr, sc, rimA * rim);
            if (k == 6) colr = mix(colr, WHITE, 0.5 * h * step(0.05, h) * rim);
            // separators between neighbouring segments
            if (k > 0 && S[k - 1].y - S[k - 1].x > 0.6) {
                float hh = max(h, S[k - 1].z);
                colr = mix(colr, WHITE, (0.30 + hh * 0.25) * cov(abs(P.x - x0) - 0.5, aa));
            }
        }
        // the head: a soft white edge while draining, a bright flash column while scanning
        if (headKind > 1.5) colr = mix(colr, WHITE, 0.28 * smoothstep(headX - 14.0, headX, P.x) * step(P.x, headX));
        if (headKind > 0.5 && headKind < 1.5 && headAmt > 0.02) {
            float t = smoothstep(headX - 8.0, headX, P.x) * step(P.x, headX) * step(2.0, P.y) * step(P.y, BH - 2.0);
            colr = mix(colr, vec3(1.0, 0.98, 0.96), u.g2.z * 1.55 * headAmt * t);
        }
        // outline caps: the left curve in the first segment's colour, the right in the last's
        float band = cov(abs(sdF + 1.0) - 1.0, aa);
        if (first >= 0) {
            float a1 = dim > 0.0 ? mix(0.9, 0.3, dim) : 0.9;
            if (P.x < 22.0) colr = mix(colr, C[first].rgb, mix(a1, 1.0, S[first].z) * band);
            if (P.x > fillW - 9.0) colr = mix(colr, C[last].rgb, mix(a1, 1.0, S[last].z) * band);
        }
        col = over(lay(colr, inFill), col);
    }

    // ---- glows: light around the bar, never on it
    float outside = fillW > 1.0 ? 1.0 - cov(sdF, aa) : 1.0;   // the clip is the bar's own rounded shape
    int gFirst = -1, gLast = -1;
    for (int i = 0; i < 9; i++) if (S[i].y - S[i].x > 1.0) { if (gFirst < 0) gFirst = i; gLast = i; }
    vec3 gl = vec3(0.0);
    for (int i = 0; i < 9; i++) {
        float w = S[i].y - S[i].x;
        if (w <= 1.0) continue;
        float h = S[i].z;
        if (dim <= 0.001 && !scanning) {
            float d = sdRBox(P, vec2((S[i].x + S[i].y) * 0.5, 80.0), vec2(w * 0.5, 79.0), i == gFirst ? 21.0 : 0.0, i == gLast ? 8.0 : 0.0);
            gl = max(gl, C[i].rgb * u.g1.z * gaussEdge(d, 8.0));
        }
        if (!scanning && h > 0.03 && dim > 0.0) {
            float d = sdRBox(P, vec2((S[i].x + S[i].y) * 0.5, 80.0), vec2(w * 0.5, 80.0), i == gFirst ? 22.0 : 0.0, i == gLast ? 9.0 : 0.0);
            gl = max(gl, C[i].rgb * (i == 6 ? 0.55 : 1.0) * u.g1.w * h * gaussEdge(d, 17.0));
        }
    }
    if (scanning && fillW > 1.0) {
        // only the scan head glows: a narrow column at the front of the fill, a few cells deep
        float d = sdBox(P, vec2(headX - 3.0, 80.0), vec2(3.0, 80.0));
        gl += vec3(1.0, 0.97, 0.94) * 0.9 * headAmt * gaussEdge(d, 7.0);
    }
    float ga = clamp(max(gl.r, max(gl.g, gl.b)), 0.0, 1.0) * outside;
    col.rgb += gl * outside;
    col.a = max(col.a, ga);
    fragColor = col * u.qt_Opacity;
}
