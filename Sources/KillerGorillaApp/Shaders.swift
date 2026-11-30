import Foundation
import simd

public struct LitSpriteVertex {
    public var pos: SIMD2<Float>
    public var uv: SIMD2<Float>
    public var color: SIMD4<Float>
    public var emissiveTint: SIMD4<Float> // rgb = HDR emissive color multiplier, w = +1 normal / -1 flip X normal
    public var params: SIMD4<Float>       // x = lightingWeight (0 unlit, 1 lit), y = emissiveGain, z = specPower, w = metallicBoost

    public init(
        pos: SIMD2<Float>,
        uv: SIMD2<Float>,
        color: SIMD4<Float>,
        emissiveTint: SIMD4<Float> = SIMD4<Float>(1, 1, 1, 1),
        params: SIMD4<Float> = SIMD4<Float>(1, 1, 1, 0)
    ) {
        self.pos = pos
        self.uv = uv
        self.color = color
        self.emissiveTint = emissiveTint
        self.params = params
    }
}

public struct SceneLight {
    public var posRadius: SIMD4<Float>      // xy = world pos (720x768), z = Z height above plane, w = radius
    public var colorIntensity: SIMD4<Float> // rgb = color, w = intensity

    public init(pos: SIMD2<Float>, z: Float = 44.0, radius: Float = 150.0, color: SIMD3<Float>, intensity: Float) {
        self.posRadius = SIMD4<Float>(pos.x, pos.y, z, radius)
        self.colorIntensity = SIMD4<Float>(color.x, color.y, color.z, intensity)
    }
}

public struct SceneFrameUniforms {
    public var ambientSky: SIMD4<Float>       // rgb = top ambient, w = time
    public var ambientGround: SIMD4<Float>    // rgb = bottom bounce/city glow, w = shakeX
    public var palettePrimary: SIMD4<Float>   // rgb = stage main hue, w = float(stageIndex)
    public var paletteSecondary: SIMD4<Float> // rgb = stage accent hue, w = roundFloat
    public var keyLightDir: SIMD4<Float>      // xyz = normalized dir, w = lowBonusPulse
    public var keyLightColor: SIMD4<Float>    // rgb = key light color, w = float(lightCount)

    public init(
        ambientSky: SIMD4<Float>,
        ambientGround: SIMD4<Float>,
        palettePrimary: SIMD4<Float>,
        paletteSecondary: SIMD4<Float>,
        keyLightDir: SIMD4<Float>,
        keyLightColor: SIMD4<Float>
    ) {
        self.ambientSky = ambientSky
        self.ambientGround = ambientGround
        self.palettePrimary = palettePrimary
        self.paletteSecondary = paletteSecondary
        self.keyLightDir = keyLightDir
        self.keyLightColor = keyLightColor
    }
}

public struct UIPanelVertex {
    public var pos: SIMD2<Float>
    public var localPos: SIMD2<Float>
    public var sizeRadius: SIMD4<Float> // x = halfW, y = halfH, z = cornerRadius, w = borderThickness
    public var fillColor: SIMD4<Float>
    public var borderColor: SIMD4<Float>

    public init(
        pos: SIMD2<Float>,
        localPos: SIMD2<Float>,
        sizeRadius: SIMD4<Float>,
        fillColor: SIMD4<Float>,
        borderColor: SIMD4<Float>
    ) {
        self.pos = pos
        self.localPos = localPos
        self.sizeRadius = sizeRadius
        self.fillColor = fillColor
        self.borderColor = borderColor
    }
}

public struct TextVertex {
    public var pos: SIMD2<Float>
    public var uv: SIMD2<Float>
    public var color: SIMD4<Float>

    public init(pos: SIMD2<Float>, uv: SIMD2<Float>, color: SIMD4<Float>) {
        self.pos = pos
        self.uv = uv
        self.color = color
    }
}

public struct BlurUniforms {
    public var texelStep: SIMD2<Float>
    public var threshold: Float
    public var knee: Float

    public init(texelStep: SIMD2<Float>, threshold: Float = 0.86, knee: Float = 0.45) {
        self.texelStep = texelStep
        self.threshold = threshold
        self.knee = knee
    }
}

public struct PostUniforms {
    public var destRect: SIMD4<Float>
    public var paletteTint: SIMD4<Float>
    public var displayMode: Int32
    public var time: Float
    public var flash: Float
    public var bloomStrength: Float

    public init(
        destRect: SIMD4<Float>,
        paletteTint: SIMD4<Float>,
        displayMode: Int32,
        time: Float,
        flash: Float,
        bloomStrength: Float
    ) {
        self.destRect = destRect
        self.paletteTint = paletteTint
        self.displayMode = displayMode
        self.time = time
        self.flash = flash
        self.bloomStrength = bloomStrength
    }
}

public enum MetalShaderSource {
    public static let source = #"""
    #include <metal_stdlib>
    using namespace metal;

    struct LitSpriteVertex {
        float2 pos;
        float2 uv;
        float4 color;
        float4 emissiveTint;
        float4 params;
    };

    struct LitSpriteOut {
        float4 position [[position]];
        float2 worldPos;
        float2 uv;
        float4 color;
        float4 emissiveTint;
        float4 params;
    };

    struct SceneLight {
        float4 posRadius;
        float4 colorIntensity;
    };

    struct SceneFrameUniforms {
        float4 ambientSky;
        float4 ambientGround;
        float4 palettePrimary;
        float4 paletteSecondary;
        float4 keyLightDir;
        float4 keyLightColor;
    };

    struct UIPanelVertex {
        float2 pos;
        float2 localPos;
        float4 sizeRadius;
        float4 fillColor;
        float4 borderColor;
    };

    struct UIPanelOut {
        float4 position [[position]];
        float2 localPos;
        float4 sizeRadius;
        float4 fillColor;
        float4 borderColor;
    };

    struct TextVertex {
        float2 pos;
        float2 uv;
        float4 color;
    };

    struct TextOut {
        float4 position [[position]];
        float2 uv;
        float4 color;
    };

    struct BackdropOut {
        float4 position [[position]];
        float2 uv;
    };

    struct PostOut {
        float4 position [[position]];
        float2 uv;
    };

    struct BlurUniforms {
        float2 texelStep;
        float threshold;
        float knee;
    };

    struct PostUniforms {
        float4 destRect;
        float4 paletteTint;
        int displayMode;
        float time;
        float flash;
        float bloomStrength;
    };

    static float hash21(float2 p) {
        p = fract(p * float2(123.34, 456.21));
        p += dot(p, p + 45.32);
        return fract(p.x * p.y);
    }

    static float noise2D(float2 p) {
        float2 i = floor(p);
        float2 f = fract(p);
        f = f * f * (3.0 - 2.0 * f);
        float a = hash21(i);
        float b = hash21(i + float2(1.0, 0.0));
        float c = hash21(i + float2(0.0, 1.0));
        float d = hash21(i + float2(1.0, 1.0));
        return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
    }

    static float fbm(float2 p) {
        float v = 0.0;
        float amp = 0.5;
        for (int i = 0; i < 4; i++) {
            v += amp * noise2D(p);
            p = p * 2.04 + float2(17.1, 31.7);
            amp *= 0.5;
        }
        return v;
    }

    // ------------------------------------------------------------------
    // 1. Nocturnal Construction Skyline Backdrop
    // ------------------------------------------------------------------

    vertex BackdropOut backdropVertex(uint vid [[vertex_id]]) {
        float2 positions[4] = {
            float2(-1.0,  1.0),
            float2(-1.0, -1.0),
            float2( 1.0,  1.0),
            float2( 1.0, -1.0)
        };
        float2 uvs[4] = {
            float2(0.0, 0.0),
            float2(0.0, 1.0),
            float2(1.0, 0.0),
            float2(1.0, 1.0)
        };
        BackdropOut out;
        out.position = float4(positions[vid], 0.0, 1.0);
        out.uv = uvs[vid];
        return out;
    }

    fragment float4 backdropFragment(BackdropOut in [[stage_in]],
                                     constant SceneFrameUniforms &frame [[buffer(0)]]) {
        float t = frame.ambientSky.w;
        float2 uv = in.uv;
        float3 pMain = frame.palettePrimary.rgb;
        float3 pAcc = frame.paletteSecondary.rgb;

        // Midnight twilight gradient -> urban horizon haze
        float3 zenith = float3(0.010, 0.014, 0.036);
        float3 horizon = mix(float3(0.032, 0.036, 0.075), pMain * 0.24 + float3(0.04, 0.03, 0.06), 0.55);
        float3 col = mix(zenith, horizon, smoothstep(0.08, 0.94, uv.y));

        // Drifting high-altitude night clouds catching city light
        float cloud = fbm(uv * float2(3.6, 5.2) + float2(t * 0.012, 0.0));
        col += mix(pMain, pAcc, 0.35) * smoothstep(0.45, 0.85, cloud) * smoothstep(0.75, 0.15, uv.y) * 0.09;

        // Crisp high-altitude stars above the smog line
        if (uv.y < 0.62) {
            float2 sCell = floor(uv * float2(115.0, 120.0));
            float2 sFrac = fract(uv * float2(115.0, 120.0));
            float sRnd = hash21(sCell);
            if (sRnd > 0.962) {
                float d = length(sFrac - float2(0.5));
                float tw = 0.65 + 0.35 * sin(t * (2.5 + sRnd * 5.0) + sRnd * 30.0);
                col += float3(0.88, 0.94, 1.0) * smoothstep(0.18, 0.0, d) * tw * 0.38 * smoothstep(0.62, 0.18, uv.y);
            }
        }

        // Crescent / Full Night Moon upper right
        float2 moonCenter = float2(0.80, 0.20);
        float2 mDiff = (uv - moonCenter) * float2(720.0 / 768.0, 1.0);
        float mDist = length(mDiff);
        float moonGlow = exp(-mDist * 8.5) * 0.18;
        col += mix(float3(0.85, 0.90, 1.0), pAcc, 0.25) * moonGlow;
        if (mDist < 0.055) {
            float crater = fbm(mDiff * 60.0);
            float rimShade = smoothstep(0.055, 0.048, mDist);
            col = mix(col, float3(0.74, 0.82, 0.95) * (0.72 + 0.28 * crater), rimShade * 0.65);
        }

        // Far Skyscraper Skyline Silhouette + Lit Office Windows
        float bCol = floor(uv.x * 16.0);
        float bRnd = hash21(float2(bCol, 3.1));
        float bTop = 0.38 + bRnd * 0.32;
        if (uv.y > bTop) {
            float3 bldgCol = mix(float3(0.015, 0.020, 0.038), pMain * 0.10, 0.20);
            col = mix(col, bldgCol, 0.86);

            // Subtle skyscraper illuminated windows grid
            float2 winGrid = uv * float2(96.0, 128.0);
            float2 wCell = floor(winGrid);
            float2 wFrac = fract(winGrid);
            float edgeX = smoothstep(0.03, 0.05, fract(uv.x * 16.0)) * smoothstep(0.97, 0.95, fract(uv.x * 16.0));
            if (edgeX > 0.1 && hash21(wCell) > 0.72 && abs(wFrac.x - 0.5) < 0.26 && abs(wFrac.y - 0.5) < 0.28) {
                float warm = hash21(wCell + 19.0);
                float3 wCol = mix(float3(0.95, 0.82, 0.45), pAcc, step(0.65, warm));
                col += wCol * 0.085;
            }
        }
        // Rooftop aviation warning beacons
        float beaconX = (bCol + 0.5) / 16.0;
        if (bRnd < 0.35 && length((uv - float2(beaconX, bTop - 0.008)) * float2(720.0/768.0, 1.0)) < 0.009) {
            float bPulse = 0.4 + 0.6 * sin(t * 3.4 + bCol * 2.1);
            col += float3(1.0, 0.18, 0.22) * bPulse * 0.55;
        }

        // Closer Construction Site Scaffold Silhouettes & Crane Trusses
        float fgCol = floor(uv.x * 9.0 + 0.4);
        float fgRnd = hash21(float2(fgCol, 11.7));
        float fgTop = 0.58 + fgRnd * 0.24;
        if (uv.y > fgTop) {
            float xLocal = fract(uv.x * 9.0 + 0.4);
            float steelRib = smoothstep(0.08, 0.04, abs(xLocal - 0.5)) + smoothstep(0.07, 0.04, abs(fract(uv.y * 12.0) - 0.5)) * 0.65;
            float3 fgTint = float3(0.018, 0.024, 0.042);
            col = mix(col, fgTint * (1.0 + steelRib * 0.35), 0.72);
        }

        // Sweeping Nocturnal Atmospheric Searchlights from City Floor
        float a1 = sin(t * 0.52) * 0.38;
        float a2 = cos(t * 0.41 + 1.4) * 0.35;
        float beam1 = exp(-pow(((uv.x - 0.24) - (0.95 - uv.y) * tan(a1)) * 7.0, 2.0));
        float beam2 = exp(-pow(((uv.x - 0.76) - (0.95 - uv.y) * tan(a2)) * 6.5, 2.0));
        float beamFade = smoothstep(0.98, 0.12, uv.y);
        col += mix(pAcc, float3(0.85, 0.92, 1.0), 0.4) * (beam1 * 0.08 + beam2 * 0.065) * beamFade;

        // City Street / Foundry Heat Haze near bottom
        float floorHaze = smoothstep(0.76, 0.98, uv.y);
        col += mix(frame.ambientGround.rgb, pMain, 0.45) * floorHaze * 0.28;

        // Top HUD Dark Hood
        float topHood = smoothstep(0.135, 0.0, uv.y);
        col = mix(col, float3(0.010, 0.014, 0.024), topHood * 0.76);

        return float4(col, 1.0);
    }

    // ------------------------------------------------------------------
    // 2. Normal-Mapped 2.5D PBR Sprite & Girder Pipeline + Additive VFX
    // ------------------------------------------------------------------

    vertex LitSpriteOut litSpriteVertex(const device LitSpriteVertex *vertices [[buffer(0)]],
                                        constant SceneFrameUniforms &frame [[buffer(1)]],
                                        uint vid [[vertex_id]]) {
        LitSpriteOut out;
        float2 p = vertices[vid].pos;
        float ndcX = (p.x / 720.0) * 2.0 - 1.0;
        float ndcY = 1.0 - (p.y / 768.0) * 2.0;
        out.position = float4(ndcX, ndcY, 0.0, 1.0);
        out.worldPos = p;
        out.uv = vertices[vid].uv;
        out.color = vertices[vid].color;
        out.emissiveTint = vertices[vid].emissiveTint;
        out.params = vertices[vid].params;
        return out;
    }

    fragment float4 litSpriteFragment(LitSpriteOut in [[stage_in]],
                                      texture2d<float> albedoTex [[texture(0)]],
                                      texture2d<float> normalTex [[texture(1)]],
                                      texture2d<float> emissiveTex [[texture(2)]],
                                      constant SceneFrameUniforms &frame [[buffer(0)]],
                                      const device SceneLight *lights [[buffer(1)]]) {
        constexpr sampler s(address::clamp_to_edge, filter::linear, mip_filter::linear);
        float4 albedoSample = albedoTex.sample(s, in.uv);
        if (albedoSample.a < 0.015) {
            discard_fragment();
        }

        float3 baseAlbedo = (albedoSample.rgb / max(albedoSample.a, 0.001)) * in.color.rgb;
        float alpha = albedoSample.a * in.color.a;

        if (in.params.x < 0.02) {
            return float4(baseAlbedo * alpha, alpha);
        }

        float3 normSample = normalTex.sample(s, in.uv).xyz * 2.0 - 1.0;
        if (in.emissiveTint.w < 0.0) {
            normSample.x = -normSample.x;
        }
        float3 N = normalize(float3(normSample.xy, max(0.15, normSample.z)));

        float4 emSample = emissiveTex.sample(s, in.uv);
        float shininessMask = clamp(emSample.a + in.params.w, 0.05, 1.0);
        float specPower = mix(12.0, 54.0, shininessMask) * max(0.5, in.params.z);

        float hemiMix = clamp(N.y * 0.5 + 0.5, 0.0, 1.0);
        float3 ambient = mix(frame.ambientSky.rgb, frame.ambientGround.rgb, hemiMix);
        float3 lit = baseAlbedo * ambient;

        float3 Lkey = normalize(frame.keyLightDir.xyz);
        float3 V = float3(0.0, 0.0, 1.0);
        float ndotlKey = max(dot(N, Lkey), 0.0);
        float3 Hkey = normalize(Lkey + V);
        float specKey = pow(max(dot(N, Hkey), 0.0), specPower) * shininessMask * 0.40;
        lit += (baseAlbedo * ndotlKey + float3(specKey)) * frame.keyLightColor.rgb;

        float rim = pow(1.0 - max(N.z, 0.0), 2.5) * 0.26;
        lit += rim * mix(frame.paletteSecondary.rgb, float3(0.78, 0.90, 1.0), 0.5);

        int lightCount = min(32, int(frame.keyLightColor.w + 0.5));
        for (int i = 0; i < lightCount; i++) {
            float4 pr = lights[i].posRadius;
            float4 ci = lights[i].colorIntensity;
            float3 delta = float3(pr.xy - in.worldPos, pr.z);
            float dist = length(delta);
            if (dist < pr.w) {
                float3 L = delta / max(dist, 0.001);
                float falloff = 1.0 - dist / pr.w;
                float att = falloff * falloff * ci.w;
                float diff = max(dot(N, L), 0.0);
                float3 H = normalize(L + V);
                float spec = pow(max(dot(N, H), 0.0), specPower * 0.85) * shininessMask * 0.52;
                lit += (baseAlbedo * diff + float3(spec)) * ci.rgb * att;
            }
        }

        // Soft-compress diffuse before adding HDR emissives so only luminous elements bloom
        float3 shaded = mix(baseAlbedo, lit, in.params.x);
        shaded = shaded / (1.0 + max(shaded - 0.65, float3(0.0)) * 0.45);

        float3 emissiveRGB = (emSample.rgb / max(albedoSample.a, 0.001)) * in.emissiveTint.rgb * in.params.y;
        float3 finalRGB = (shaded + emissiveRGB) * alpha;
        return float4(finalRGB, alpha);
    }

    fragment float4 additiveVFXFragment(LitSpriteOut in [[stage_in]],
                                        texture2d<float> albedoTex [[texture(0)]]) {
        constexpr sampler s(address::clamp_to_edge, filter::linear);
        float4 tex = albedoTex.sample(s, in.uv);
        float4 outCol = tex * in.color;
        return float4(outCol.rgb * outCol.a, outCol.a);
    }

    // ------------------------------------------------------------------
    // 3. Anti-Aliased Frosted-Glass Rounded-Rect SDF UI Panels
    // ------------------------------------------------------------------

    vertex UIPanelOut uiPanelVertex(const device UIPanelVertex *vertices [[buffer(0)]],
                                    uint vid [[vertex_id]]) {
        UIPanelOut out;
        float2 p = vertices[vid].pos;
        float ndcX = (p.x / 720.0) * 2.0 - 1.0;
        float ndcY = 1.0 - (p.y / 768.0) * 2.0;
        out.position = float4(ndcX, ndcY, 0.0, 1.0);
        out.localPos = vertices[vid].localPos;
        out.sizeRadius = vertices[vid].sizeRadius;
        out.fillColor = vertices[vid].fillColor;
        out.borderColor = vertices[vid].borderColor;
        return out;
    }

    fragment float4 uiPanelFragment(UIPanelOut in [[stage_in]]) {
        float2 halfSize = in.sizeRadius.xy;
        float radius = min(in.sizeRadius.z, min(halfSize.x, halfSize.y));
        float borderW = in.sizeRadius.w;

        float2 q = abs(in.localPos) - halfSize + float2(radius);
        float dist = min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - radius;

        float aa = max(0.7, fwidth(dist));
        float shadow = exp(-max(dist, 0.0) * 0.28) * 0.42;
        float bodyMask = 1.0 - smoothstep(-aa, aa, dist);
        float borderMask = (borderW > 0.01)
            ? (smoothstep(-borderW - aa, -borderW + aa, dist) * bodyMask)
            : 0.0;

        float vNorm = clamp((in.localPos.y / max(halfSize.y, 1.0)) * 0.5 + 0.5, 0.0, 1.0);
        float3 fillRGB = in.fillColor.rgb * mix(1.18, 0.84, vNorm);
        float topSheen = smoothstep(0.14, 0.0, vNorm) * 0.12;
        fillRGB += in.borderColor.rgb * topSheen;

        float3 combinedRGB = mix(fillRGB, in.borderColor.rgb, borderMask);
        float combinedA = clamp(max(bodyMask * in.fillColor.a, shadow * in.fillColor.a), 0.0, 1.0);
        combinedA = max(combinedA, borderMask * in.borderColor.a);

        return float4(combinedRGB * combinedA, combinedA);
    }

    // ------------------------------------------------------------------
    // 4. Retina CoreText Typography
    // ------------------------------------------------------------------

    vertex TextOut textVertex(const device TextVertex *vertices [[buffer(0)]],
                              uint vid [[vertex_id]]) {
        TextOut out;
        float2 p = vertices[vid].pos;
        float ndcX = (p.x / 720.0) * 2.0 - 1.0;
        float ndcY = 1.0 - (p.y / 768.0) * 2.0;
        out.position = float4(ndcX, ndcY, 0.0, 1.0);
        out.uv = vertices[vid].uv;
        out.color = vertices[vid].color;
        return out;
    }

    fragment float4 textFragment(TextOut in [[stage_in]],
                                 texture2d<float> textTex [[texture(0)]]) {
        constexpr sampler s(address::clamp_to_edge, filter::linear);
        float4 sample = textTex.sample(s, in.uv);
        float3 straightRGB = sample.rgb / max(sample.a, 0.001);
        float3 tinted = straightRGB * in.color.rgb;
        float a = sample.a * in.color.a;
        return float4(tinted * a, a);
    }

    // ------------------------------------------------------------------
    // 5. Separable HDR Bloom Pyramid + ACES Filmic Composite
    // ------------------------------------------------------------------

    vertex PostOut postVertex(uint vid [[vertex_id]]) {
        float2 positions[4] = {
            float2(-1.0,  1.0),
            float2(-1.0, -1.0),
            float2( 1.0,  1.0),
            float2( 1.0, -1.0)
        };
        float2 uvs[4] = {
            float2(0.0, 0.0),
            float2(0.0, 1.0),
            float2(1.0, 0.0),
            float2(1.0, 1.0)
        };
        PostOut out;
        out.position = float4(positions[vid], 0.0, 1.0);
        out.uv = uvs[vid];
        return out;
    }

    fragment float4 bloomExtractFragment(PostOut in [[stage_in]],
                                         texture2d<float> sceneTex [[texture(0)]],
                                         constant BlurUniforms &u [[buffer(0)]]) {
        constexpr sampler s(address::clamp_to_edge, filter::linear);
        float2 o = u.texelStep;
        float3 c = 0.25 * (
            sceneTex.sample(s, in.uv + float2(-o.x, -o.y)).rgb +
            sceneTex.sample(s, in.uv + float2( o.x, -o.y)).rgb +
            sceneTex.sample(s, in.uv + float2(-o.x,  o.y)).rgb +
            sceneTex.sample(s, in.uv + float2( o.x,  o.y)).rgb
        );

        float br = max(c.r, max(c.g, c.b));
        float soft = clamp(br - u.threshold + u.knee, 0.0, 2.0 * u.knee);
        soft = (soft * soft) / (4.0 * max(u.knee, 0.0001));
        float contrib = max(soft, br - u.threshold) / max(br, 0.0001);
        return float4(c * max(contrib, 0.0), 1.0);
    }

    fragment float4 bloomBlurFragment(PostOut in [[stage_in]],
                                      texture2d<float> srcTex [[texture(0)]],
                                      constant BlurUniforms &u [[buffer(0)]]) {
        constexpr sampler s(address::clamp_to_edge, filter::linear);
        float weights[5] = { 0.227027, 0.1945946, 0.1216216, 0.054054, 0.016216 };
        float3 acc = srcTex.sample(s, in.uv).rgb * weights[0];
        for (int i = 1; i < 5; i++) {
            float2 off = u.texelStep * float(i);
            acc += srcTex.sample(s, in.uv + off).rgb * weights[i];
            acc += srcTex.sample(s, in.uv - off).rgb * weights[i];
        }
        return float4(acc, 1.0);
    }

    static float3 acesFilm(float3 x) {
        float a = 2.51;
        float b = 0.03;
        float c = 2.43;
        float d = 0.59;
        float e = 0.14;
        return clamp((x * (a * x + b)) / (x * (c * x + d) + e), 0.0, 1.0);
    }

    fragment float4 postFragment(PostOut in [[stage_in]],
                               texture2d<float> sceneTex [[texture(0)]],
                               texture2d<float> bloomHalfTex [[texture(1)]],
                               texture2d<float> bloomWideTex [[texture(2)]],
                               constant PostUniforms &u [[buffer(0)]]) {
        constexpr sampler s(address::clamp_to_edge, filter::linear);

        float2 local = (in.uv - u.destRect.xy) / u.destRect.zw;
        if (local.x < 0.0 || local.x > 1.0 || local.y < 0.0 || local.y > 1.0) {
            float edgeDist = max(max(-local.x, local.x - 1.0), max(-local.y, local.y - 1.0));
            float bezelGlow = smoothstep(0.010, 0.0, abs(edgeDist - 0.002));
            float sideShade = exp(-edgeDist * 5.0);
            float3 wing = mix(float3(0.008, 0.011, 0.020), u.paletteTint.rgb * 0.07, sideShade);
            wing += mix(u.paletteTint.rgb, float3(0.75, 0.88, 1.0), 0.4) * bezelGlow * 0.42;
            return float4(wing, 1.0);
        }

        float2 uv = local;
        if (u.displayMode == 1) {
            float2 centered = uv * 2.0 - 1.0;
            float r2 = dot(centered, centered);
            centered *= (1.0 + 0.042 * r2);
            uv = centered * 0.5 + 0.5;
            if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
                return float4(0.005, 0.007, 0.012, 1.0);
            }
        }

        float3 base = sceneTex.sample(s, uv).rgb;
        float3 bloomTight = bloomHalfTex.sample(s, uv).rgb;
        float3 bloomWide = bloomWideTex.sample(s, uv).rgb;
        float3 bloom = bloomTight * 0.42 + bloomWide * 0.58;

        float3 color = base + bloom * u.bloomStrength;

        if (u.displayMode == 1) {
            float scan = sin(uv.y * 1920.0 * 3.14159265) * 0.5 + 0.5;
            color *= mix(0.86, 1.04, scan);
            float triad = sin(uv.x * 1800.0 * 3.14159265) * 0.032;
            color *= float3(1.0 + triad, 1.0 - triad * 0.5, 1.0 + triad * 0.5);
        }

        if (u.displayMode != 2) {
            float2 v = (uv - 0.5) * 2.0;
            float vig = 1.0 - dot(v, v) * (u.displayMode == 1 ? 0.13 : 0.055);
            color *= clamp(vig, 0.78, 1.0);
        }

        if (u.flash > 0.01) {
            float2 d = abs(uv - 0.5) * 2.0;
            float edge = smoothstep(0.55, 1.0, max(d.x, d.y));
            color += float3(1.0, 0.14, 0.12) * u.flash * (0.14 + 0.55 * edge);
        }

        color = acesFilm(color * 1.08);
        float dither = (hash21(in.uv * float2(1920.0, 1920.0) + u.time) - 0.5) / 255.0;
        return float4(clamp(color + dither, 0.0, 1.0), 1.0);
    }
    """#
}
