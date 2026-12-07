// Metal shader source, compiled at launch.
let shaderSource = #"""
#include <metal_stdlib>
using namespace metal;

struct FSOut {
    float4 position [[position]];
    float2 uv;
};

vertex FSOut fullscreenVertex(uint vid [[vertex_id]]) {
    float2 p = float2((vid << 1) & 2, vid & 2);
    FSOut o;
    o.position = float4(p * 2.0 - 1.0, 0.0, 1.0);
    o.uv = float2(p.x, 1.0 - p.y);
    return o;
}

// ---------------------------------------------------------------- noise

float hash21(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

float vnoise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    float a = hash21(i);
    float b = hash21(i + float2(1, 0));
    float c = hash21(i + float2(0, 1));
    float d = hash21(i + float2(1, 1));
    float2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(float2 p) {
    float v = 0.0;
    float a = 0.5;
    for (int i = 0; i < 5; i++) {
        v += a * vnoise(p);
        p = p * 2.03 + float2(17.1, 9.7);
        a *= 0.5;
    }
    return v;
}

// ---------------------------------------------------------------- nocturnal industrial skyline & foundry backdrop

struct TerrainU {
    float4 cam;        // xy centre, zw view size in world units
    float4 params;     // x time, y display mode (0=HD, 1=CRT, 2=BBC Micro), z world units per pixel, w seed
    float4 level;      // xy arena size (720, 768), z stage index (0..3), w low-bonus danger pulse (0..1)
    float4 rockA;      // deep structural steel tint
    float4 rockB;      // skyline / mid-tower tint
    float4 rockC;      // ember / window glow tint
    float4 edge;       // arena rail accent colour
    float4 skyTop;     // zenith sky colour
    float4 skyBottom;  // horizon mist colour
    float4 cave;       // side panel colour
    float4 planet;     // skyline beacon / moon tint
    float4 lightPos[6];
    float4 lightCol[6];
};

fragment float4 terrainFragment(FSOut in [[stage_in]],
                                constant TerrainU& u [[buffer(0)]],
                                texture2d<float> sdfTex [[texture(0)]],
                                sampler s [[sampler(0)]]) {
    float2 w = float2(u.cam.x + (in.uv.x - 0.5) * u.cam.z, u.cam.y + (0.5 - in.uv.y) * u.cam.w);
    float t = u.params.x;
    int mode = int(u.params.y + 0.5);
    float2 arena = u.level.xy;
    float stage = floor(u.level.z + 0.5);
    float2 normP = w / arena;

    float outside = max(max(-w.x, w.x - arena.x), max(-w.y, w.y - arena.y));
    if (mode >= 1) {
        // Arcade CRT & BBC Micro: pure jet-black arena interior, clean grid side panels & neon border rail
        float3 col = float3(0.0);
        if (outside > 0.0) {
            float3 panel = float3(0.012, 0.014, 0.022);
            float2 g = fract(w / 36.0);
            panel += u.edge.rgb * 0.03 * (step(g.x, 0.028) + step(g.y, 0.028));
            col = mix(col, panel, smoothstep(0.0, 5.0, outside));
        }
        float rail = exp(-abs(outside) / 1.3) * 0.78 + exp(-abs(outside) / 6.0) * 0.05;
        col += u.edge.rgb * rail;
        return float4(col, 1.0);
    }

    // 1. Night / Twilight industrial sky gradient + slow drifting atmospheric haze
    float skyH = clamp(normP.y, 0.0, 1.0);
    float haze = fbm(w * 0.004 + float2(t * 0.015, -t * 0.008));
    float3 col = mix(u.skyBottom.rgb, u.skyTop.rgb, pow(skyH, 0.72));
    col += u.skyBottom.rgb * haze * 0.45;

    // 2. Sweeping industrial searchlights from behind the lower skyline
    for (int b = 0; b < 2; b++) {
        float bx = b == 0 ? 190.0 : 540.0;
        float dirAngle = (b == 0 ? 0.28 : -0.32) + sin(t * (b == 0 ? 0.45 : 0.37) + float(b) * 2.0) * 0.24;
        float2 rel = w - float2(bx, 30.0);
        if (rel.y > 0.0) {
            float beamDist = abs(rel.x - rel.y * sin(dirAngle));
            float beamWidth = 28.0 + rel.y * 0.09;
            float beam = smoothstep(beamWidth, 0.0, beamDist) * smoothstep(760.0, 120.0, rel.y);
            col += u.skyTop.rgb * beam * (stage == 1.0 ? 0.16 : 0.26);
        }
    }

    // 3. Stars high above on skyline stages (0, 2, 3)
    if (stage != 1.0 && normP.y > 0.35) {
        float2 starCell = floor(w / 18.0);
        float sh = hash21(starCell + 7.3);
        if (sh < 0.018) {
            float2 so = float2(hash21(starCell + 1.1), hash21(starCell + 5.7)) * 0.7 + 0.15;
            float sd = length(fract(w / 18.0) - so);
            float tw = 0.55 + 0.45 * sin(t * (2.0 + sh * 25.0) + sh * 40.0);
            col += float3(0.85, 0.92, 1.0) * smoothstep(0.11, 0.0, sd) * tw * smoothstep(0.35, 0.75, normP.y) * 0.65;
        }
    }

    // 4. Distant metropolitan skyscrapers + lit windows (or foundry hall columns on stage 1)
    if (stage == 1.0) {
        // 50M Foundry: heavy steel columns, catwalk girders & molten pit glow below
        float pitGlow = exp(-max(0.0, w.y) / 170.0) * (0.85 + 0.15 * sin(t * 5.0 + w.x * 0.02));
        col += u.rockC.rgb * pitGlow * 0.42;

        float colSpacing = 120.0;
        float cx = abs(fract(w.x / colSpacing + 0.5) - 0.5) * colSpacing;
        if (cx < 14.0) {
            float web = smoothstep(14.0, 9.0, cx);
            float flange = smoothstep(14.0, 11.0, cx) - smoothstep(10.0, 7.0, cx);
            col = mix(col, u.rockA.rgb * 0.75, web * 0.75);
            col += u.rockB.rgb * flange * 0.2;
        }
        // Horizontal background cross-truss silhouettes
        float gy = abs(fract(w.y / 145.0) - 0.5) * 145.0;
        if (gy < 6.0) {
            col = mix(col, u.rockA.rgb * 0.6, 0.55);
        }
    } else {
        // Two parallax skyline bands of distant skyscrapers
        for (int band = 0; band < 2; band++) {
            float bw = band == 0 ? 48.0 : 62.0;
            float bx = w.x + float(band) * 23.0;
            float bIdx = floor(bx / bw);
            float bh = (band == 0 ? 250.0 : 165.0) + hash21(float2(bIdx + float(band) * 41.0, stage * 7.0 + 3.0)) * (band == 0 ? 270.0 : 210.0);
            if (w.y < bh && w.y >= 0.0) {
                float3 bldg = u.rockA.rgb * (band == 0 ? 0.42 : 0.62);
                col = mix(col, bldg, band == 0 ? 0.75 : 0.88);
                // Lit skyscraper window matrix
                float lx = fract(bx / bw) * bw;
                float wy = fract(w.y / 14.0);
                float wx = fract(lx / 9.5);
                if (lx > 6.0 && lx < bw - 6.0 && wy > 0.25 && wy < 0.72 && wx > 0.22 && wx < 0.78) {
                    float2 wCell = float2(floor(lx / 9.5) + bIdx * 8.0, floor(w.y / 14.0));
                    float wh = hash21(wCell + stage * 13.0);
                    if (wh > 0.68) {
                        float3 winCol = mix(u.rockC.rgb, float3(0.75, 0.9, 1.0), step(0.89, wh));
                        col += winCol * (band == 0 ? 0.14 : 0.24);
                    }
                }
            }
            // Rooftop aviation beacon on tall foreground buildings
            if (band == 1 && bh > 325.0) {
                float2 mast = float2((bIdx + 0.5) * bw - float(band) * 23.0, bh + 16.0);
                if (abs(w.x - mast.x) < 1.3 && w.y > bh && w.y < mast.y) {
                    col = mix(col, u.rockB.rgb, 0.7);
                }
                float bd = length(w - mast);
                float pulse = pow(max(0.0, sin(t * 2.6 + bIdx * 1.9)), 6.0);
                col += float3(1.0, 0.22, 0.15) * exp(-bd * 0.22) * pulse * 1.1;
            }
        }
        // Background construction crane silhouette in upper sky
        float craneX = 565.0;
        if (abs(w.x - craneX) < 11.0 && w.y > 40.0 && w.y < 645.0) {
            float lattice = step(0.84, fract((w.x + w.y) * 0.08)) + step(0.84, fract((w.x - w.y) * 0.08));
            float rail = step(8.5, abs(w.x - craneX));
            col = mix(col, u.rockA.rgb * 0.45, clamp(lattice + rail, 0.0, 1.0) * 0.65);
        }
        if (w.x > 395.0 && w.x < 680.0 && abs(w.y - 636.0) < 9.0) {
            float jib = step(0.82, fract((w.x + w.y) * 0.09)) + step(6.8, abs(w.y - 636.0));
            col = mix(col, u.rockA.rgb * 0.45, clamp(jib, 0.0, 1.0) * 0.65);
        }
    }

    // 5. Foreground rising sparks / embers in the night air
    float2 sp = float2(w.x + sin(t * 0.7 + w.y * 0.015) * 14.0, w.y - t * (stage == 1.0 ? 28.0 : 16.0)) / 26.0;
    float2 scell = floor(sp);
    float eh = hash21(scell + 31.7);
    if (eh < (stage == 1.0 ? 0.032 : 0.016)) {
        float2 eo = float2(hash21(scell + 4.0), hash21(scell + 9.0)) * 0.8 + 0.1;
        float ed = length(fract(sp) - eo);
        float tw = 0.4 + 0.6 * sin(t * (3.0 + eh * 15.0) + eh * 25.0);
        col += u.rockC.rgb * smoothstep(0.11, 0.0, ed) * tw * 1.45;
    }

    // 6. Dynamic point lights (Oil drum / Furnace fire, Hero hammer, Fireballs, Explosion flashes)
    float3 lit = float3(0);
    for (int i = 0; i < 6; i++) {
        float4 lp = u.lightPos[i];
        if (lp.w <= 0.0) { continue; }
        float dist = length(lp.xy - w);
        if (dist > lp.z) { continue; }
        float att = 1.0 - dist / lp.z;
        lit += u.lightCol[i].rgb * lp.w * att * att;
    }
    col += col * lit * 2.0 + lit * 0.06;

    // Subtle warning pulse around lower rim when bonus is critically low
    float dangerRim = smoothstep(140.0, 0.0, w.y) * u.level.w * (0.5 + 0.5 * sin(t * 9.0));
    col += float3(0.8, 0.08, 0.06) * dangerRim * 0.16;

    // 7. Side HUD panels outside the 720x768 playfield, framed with a glowing steel rail
    if (outside > 0.0) {
        float3 panel = u.cave.rgb * (0.78 + 0.22 * fbm(w * 0.018));
        float2 g = fract(w / 36.0);
        panel += u.edge.rgb * 0.038 * (step(g.x, 0.03) + step(g.y, 0.03));
        col = mix(col * 0.25, panel, smoothstep(0.0, 6.0, outside));
    }
    float rail = exp(-abs(outside) / 1.3) * 0.8 + exp(-abs(outside) / 6.5) * 0.05;
    col += u.edge.rgb * rail;

    return float4(col, 1.0);
}

// ---------------------------------------------------------------- sprites

struct SpriteInst {
    float4 posSize;   // centre xy, size zw (negative w flips horizontally)
    float4 uv;        // u0 vTop u1 vBottom
    float4 color;     // premultiplied; alpha 0 = additive
    float4 extra;     // x rotation
};

struct SpriteU {
    float4 xform;     // xy camera, zw scale to NDC
};

struct SVOut {
    float4 position [[position]];
    float2 uv;
    float4 color;
};

vertex SVOut spriteVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                          const device SpriteInst* inst [[buffer(0)]],
                          constant SpriteU& u [[buffer(1)]]) {
    SpriteInst s = inst[iid];
    float2 corner = float2(vid & 1, vid >> 1);
    float2 local = (corner - 0.5) * s.posSize.zw;
    float c = cos(s.extra.x), sn = sin(s.extra.x);
    float2 p = float2(local.x * c - local.y * sn, local.x * sn + local.y * c) + s.posSize.xy;
    SVOut o;
    o.position = float4((p.x - u.xform.x) * u.xform.z, (p.y - u.xform.y) * u.xform.w, 0.0, 1.0);
    o.uv = float2(mix(s.uv.x, s.uv.z, corner.x), mix(s.uv.w, s.uv.y, corner.y));
    o.color = s.color;
    return o;
}

fragment float4 spriteFragment(SVOut in [[stage_in]], texture2d<float> tex [[texture(0)]], sampler s [[sampler(0)]]) {
    return tex.sample(s, in.uv) * in.color;
}

// ---------------------------------------------------------------- bloom

fragment float4 bloomPrefilter(FSOut in [[stage_in]], texture2d<float> src [[texture(0)]],
                               sampler s [[sampler(0)]], constant float4& p [[buffer(0)]]) {
    float2 t = p.zw;
    float3 c = src.sample(s, in.uv + t * float2(-0.5, -0.5)).rgb
             + src.sample(s, in.uv + t * float2(0.5, -0.5)).rgb
             + src.sample(s, in.uv + t * float2(-0.5, 0.5)).rgb
             + src.sample(s, in.uv + t * float2(0.5, 0.5)).rgb;
    c *= 0.25;
    float br = max(c.r, max(c.g, c.b));
    float knee = p.y;
    float soft = clamp(br - p.x + knee, 0.0, 2.0 * knee);
    soft = soft * soft / (4.0 * knee + 1e-4);
    float contrib = max(soft, br - p.x) / max(br, 1e-4);
    return float4(min(c * contrib, float3(60.0)), 1.0);
}

fragment float4 bloomDown(FSOut in [[stage_in]], texture2d<float> src [[texture(0)]],
                          sampler s [[sampler(0)]], constant float4& p [[buffer(0)]]) {
    float2 t = p.zw;
    float3 a = src.sample(s, in.uv + t * float2(-1, -1)).rgb;
    float3 b = src.sample(s, in.uv + t * float2(1, -1)).rgb;
    float3 c = src.sample(s, in.uv + t * float2(-1, 1)).rgb;
    float3 d = src.sample(s, in.uv + t * float2(1, 1)).rgb;
    float3 e = src.sample(s, in.uv).rgb;
    return float4((a + b + c + d) * 0.125 + e * 0.5, 1.0);
}

fragment float4 bloomUp(FSOut in [[stage_in]], texture2d<float> src [[texture(0)]],
                        sampler s [[sampler(0)]], constant float4& p [[buffer(0)]]) {
    float2 t = p.zw * p.x;
    float3 c = src.sample(s, in.uv).rgb * 4.0;
    c += (src.sample(s, in.uv + t * float2(-1, 0)).rgb + src.sample(s, in.uv + t * float2(1, 0)).rgb
        + src.sample(s, in.uv + t * float2(0, -1)).rgb + src.sample(s, in.uv + t * float2(0, 1)).rgb) * 2.0;
    c += src.sample(s, in.uv + t * float2(-1, -1)).rgb + src.sample(s, in.uv + t * float2(1, -1)).rgb
       + src.sample(s, in.uv + t * float2(-1, 1)).rgb + src.sample(s, in.uv + t * float2(1, 1)).rgb;
    return float4(c / 16.0 * p.y, 1.0);
}

// ---------------------------------------------------------------- composite

struct CompU {
    float4 a;      // x mode, y bloom strength, z time, w fade (0 = black)
    float4 res;    // xy output pixels, zw unused
    float4 flash;  // rgb flash colour * amount
    float4 shake;  // xy uv offset
};

float3 aces(float3 x) {
    const float a = 2.51, b = 0.03, c = 2.43, d = 0.59, e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), 0.0, 1.0);
}

fragment float4 compositeFragment(FSOut in [[stage_in]],
                                  texture2d<float> scene [[texture(0)]],
                                  texture2d<float> bloom [[texture(1)]],
                                  sampler s [[sampler(0)]],
                                  constant CompU& u [[buffer(0)]]) {
    int mode = int(u.a.x + 0.5);
    float2 uv = in.uv;
    float2 res = u.res.xy;
    float t = u.a.z;

    if (mode == 1) {
        // Arcade CRT: barrel curve
        float2 cc = uv * 2.0 - 1.0;
        cc *= 1.0 + dot(cc, cc) * float2(0.035, 0.05);
        uv = cc * 0.5 + 0.5;
        if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) { return float4(0, 0, 0, 1); }
    }

    float2 suv = uv;

    float3 col;
    if (mode == 0) {
        float2 dir = (uv - 0.5);
        float ca = 0.0005 * dot(dir, dir) * 4.0;
        col.r = scene.sample(s, uv - dir * ca).r;
        col.g = scene.sample(s, uv).g;
        col.b = scene.sample(s, uv + dir * ca).b;
    } else {
        col = scene.sample(s, suv).rgb;
    }
    float3 bl = bloom.sample(s, suv).rgb;
    col += bl * u.a.y;
    col += u.flash.rgb;

    if (mode == 2) {
        // BBC Micro: crisp, pure-color 8-bit graphics without Bayer dithering or resolution blur
        col = aces(col * 1.06);
        col *= u.a.w;
        return float4(col, 1.0);
    }

    col = aces(col * 1.05);
    float2 v = uv - 0.5;
    col *= 1.0 - dot(v, v) * (mode == 1 ? 0.9 : 0.55);

    if (mode == 1) {
        float line = sin(uv.y * res.y * 3.14159 / 3.0) * 0.5 + 0.5;
        col *= 0.72 + 0.28 * line;
        int m = int(floor(in.position.x)) % 3;
        float3 mask = m == 0 ? float3(1.0, 0.82, 0.82) : (m == 1 ? float3(0.82, 1.0, 0.82) : float3(0.82, 0.82, 1.0));
        col *= mask * 1.12;
    } else {
        float gr = hash21(in.position.xy + fract(t) * 91.0) - 0.5;
        col += gr * 0.016;
    }
    col *= u.a.w;
    return float4(col, 1.0);
}
"""#
