Shader "Europa/Subnautica Ocean Surface"
{
    Properties
    {
        [NoScaleOffset] _WaterDisplacementMap("Wave displacement", 2D) = "black" {}
        [NoScaleOffset] _NormalsTex("Water normals", 2D) = "gray" {}
        [NoScaleOffset] _Capillaries("Wind ripples", 2D) = "bump" {}
        [NoScaleOffset] _FoamTexture("WaterFoam (Subnautica)", 2D) = "white" {}
        [NoScaleOffset] _FoamMaskTexture("FoamBubbles mask (Subnautica)", 2D) = "black" {}
        [NoScaleOffset] _FoamAmountTexture("Runtime foam accumulation", 2D) = "black" {}

        _WaterPatchLength("Patch length (cm)", Float) = 2000
        _TexelLength2("Normal texel length", Float) = 7.8125
        _Refraction0("Air to water F0", Float) = 0.02004
        _ReflectionColor("Reflection tint", Color) = (0.7069, 0.9559, 1.0, 1.0)
        _RefractionColor("Refraction tint", Color) = (1.0, 1.0, 1.0, 1.0)
        _BackLightTint("Back light tint", Color) = (0.1142, 1.0, 0.0588, 1.0)
        _SunReflectionGloss("Sun reflection gloss", Float) = 400
        _SunReflectionAmount("Sun reflection amount", Float) = 1
        _WaveHeightThicknessScale("Wave height thickness scale", Float) = 0.16
        _FoamScale("Foam UV scale", Float) = 6
        _FoamAmountMultiplier("Foam amount multiplier", Float) = 5
        _SubSurfaceFoamScale("Subsurface foam scale", Float) = 30
        _SubSurfaceFoamColor("Subsurface foam color", Color) = (0.1, 0.2, 0.1, 1.0)
        _WaterIOR("Water refractive index", Float) = 1.33
    }

    SubShader
    {
        Tags { "RenderPipeline"="HDRenderPipeline" "Queue"="Transparent" "RenderType"="Transparent" }

        HLSLINCLUDE
            #pragma target 4.5

            #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Common.hlsl"
            #include "Packages/com.unity.render-pipelines.high-definition/Runtime/ShaderLibrary/ShaderVariables.hlsl"
            #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/BSDF.hlsl"
            #include "SubnauticaWaterCommon.hlsl"
            #include "Packages/com.unity.render-pipelines.high-definition/Runtime/Lighting/AtmosphericScattering/EuropaMist.hlsl"
            #include "EuropaRiftWall.hlsl"

            TEXTURE2D(_WaterDisplacementMap);
            TEXTURE2D(_NormalsTex);
            TEXTURE2D(_Capillaries);
            TEXTURE2D(_FoamTexture);
            TEXTURE2D(_FoamMaskTexture);
            TEXTURE2D(_FoamAmountTexture);
            TEXTURE2D(_FloeMirror);

            CBUFFER_START(UnityPerMaterial)
                float4 _ReflectionColor;
                float4 _RefractionColor;
                float4 _BackLightTint;
                float4 _SubSurfaceFoamColor;
                float _WaterPatchLength;
                float _TexelLength2;
                float _Refraction0;
                float _SunReflectionGloss;
                float _SunReflectionAmount;
                float _WaveHeightThicknessScale;
                float _FoamScale;
                float _FoamAmountMultiplier;
                float _SubSurfaceFoamScale;
                float _WaterIOR;
            CBUFFER_END

            struct Attributes
            {
                float3 positionOS : POSITION;
            };

            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float3 positionRWS : TEXCOORD0;
                float2 uv : TEXCOORD1;
                float4 wave : TEXCOORD2; // swell slope, local crest height, wind exposure
            };

            // Sample progressively wider footprints upwind. Only short chop and
            // whitecaps lose energy in the lee; swells continue beneath the ice.
            float WindExposure(float2 xz)
            {
                float2 field = FloeUV(xz);
                float weight = FloeWeight(field);
                if (_FloeField.z == 0 || weight == 0) return 1;
                float2 d = _OceanWind.xy * _FloeField.z;
                float nearIce = SAMPLE_TEXTURE2D_LOD(_FloeHeights, s_linear_clamp_sampler, field - d * 1.2, 3).b;
                float midIce = SAMPLE_TEXTURE2D_LOD(_FloeHeights, s_linear_clamp_sampler, field - d * 3.6, 4.5).b;
                float farIce = SAMPLE_TEXTURE2D_LOD(_FloeHeights, s_linear_clamp_sampler, field - d * 8, 5.6).b;
                return 1 - weight * saturate(0.64 * nearIce + 0.47 * midIce + 0.32 * farIce);
            }

            float3 Displace(float3 positionOS, out float2 uv, out float4 wave)
            {
                float3 positionRWS = TransformObjectToWorld(positionOS);
                float2 xz = GetAbsolutePositionWS(positionRWS).xz;
                uv = xz * _OceanOptics.x;
                float range = distance(GetCurrentViewPosition().xz, positionRWS.xz);
                float3 disp = OceanChop(TEXTURE2D_ARGS(_WaterDisplacementMap, s_linear_repeat_sampler), uv, range);
                float2 swellSlope;
                float3 swell = OceanSwell(xz, range, swellSlope);
                wave = float4(swellSlope, disp.y, WindExposure(xz));
                return positionRWS + disp + swell;
            }
        ENDHLSL

        Pass
        {
            Name "Subnautica ocean"
            Tags { "LightMode"="ForwardOnly" }
            Cull Off ZWrite On ZTest LEqual Blend Off
            HLSLPROGRAM
            #pragma vertex Vert
            #pragma fragment Frag

            Varyings Vert(Attributes input)
            {
                Varyings output;
                output.positionRWS = Displace(input.positionOS, output.uv, output.wave);
                output.positionCS = TransformWorldToHClip(output.positionRWS);
                return output;
            }

            // Follow the ray into water. Reproject opaque depth twice, rejecting foreground
            // samples and rays which leave the screen instead of stretching the edge pixels.
            float3 WaterBackground(float3 surface, float3 dir, float2 screenUV)
            {
                float3 origin = GetAbsolutePositionWS(surface);
                float3 radiance = 0.0;
                float lengthInWater = 560.0;
                float2 uv = screenUV;
                float z = -TransformWorldToView(surface).z;
                float dz = -TransformWorldToViewDir(dir).z;
                [unroll] for (int i = 0; i < 3; ++i)
                {
                    if (dz <= 0.01 || any(uv <= 0.0) || any(uv >= 1.0)) break;
                    float depth = LoadCameraDepth(uint2(uv * _ScreenSize.xy));
                    if (depth == UNITY_RAW_FAR_CLIP_VALUE) break;
                    float d = (LinearEyeDepth(depth, _ZBufferParams) - z) / dz;
                    if (d <= 0.0 || d > 560.0) break;
                    float3 pointRWS = surface + dir * d;
                    float2 nextUV = ComputeNormalizedDeviceCoordinates(pointRWS, UNITY_MATRIX_VP);
                    if (i == 2 && length(nextUV - uv) < 0.025)
                    {
                        lengthInWater = d;
                        radiance = SampleCameraColor(uv);
                    }
                    uv = nextUV;
                }
                return OceanWaterRay(radiance, origin, dir, lengthInWater);
            }

            float3 SurfaceLight(float3 N, float3 V, float3 L, float roughness, float crest, float3 macroN)
            {
                float3 H = SafeNormalize(V + L);
                float nl = saturate(dot(N, L));
                float nv = max(0.01, saturate(dot(N, V)));
                float dv = DV_SmithJointGGX(saturate(dot(N, H)), nl, nv, roughness);
                float spec = F_Schlick(_Refraction0, saturate(dot(V, H))) * dv * nl;
                // Shorter paths through the raised lip transmit more blue-green light.
                float back = pow(saturate(dot(-V, L)), 3);
                float thin = smoothstep(0.025, 0.38, crest);
                float path = (1.0 - thin) * 2.8 / max(0.25, abs(dot(macroN, L)));
                float3 transmission = exp(-float3(1.8, 0.55, 0.28) * path);
                float3 scatter = transmission * _BackLightTint.rgb * (thin * back * _WaveHeightThicknessScale);
                return _OceanFogLightColor.rgb * (spec * _SunReflectionAmount + scatter * 0.14);
            }

            float3 IceReflection(float3 sky, float2 screenUV, float3 N)
            {
                if (_FloeField.z == 0 || _FloeEye.y < _OceanWaterLevel - 1) return sky;
                float3 slope = mul((float3x3)UNITY_MATRIX_V, float3(N.x,0,N.z));
                float2 uv = screenUV + float2(slope.x,-slope.z) * float2(0.055,0.19);
                float2 border = saturate(min(uv,1-uv) * 38);
                float4 ice = SAMPLE_TEXTURE2D_LOD(_FloeMirror, s_linear_clamp_sampler, uv, 0) * border.x * border.y;
                return sky * (1 - ice.a) + ice.rgb;
            }

            // Mips of the waterline silhouette give a narrow frothy rim and a
            // broader, broken wash outside it, including on the far side of ice.
            float ContactFoam(float3 p, float2 uv, float2 slope, float bubbles, float exposure, float crest)
            {
                float2 field = FloeUV(p.xz);
                float weight = FloeWeight(field);
                if (_FloeField.z == 0 || weight == 0) return 0;
                float2 rim = SAMPLE_TEXTURE2D_LOD(_FloeHeights, s_linear_clamp_sampler, field, 1.35).ba;
                float2 foam = SAMPLE_TEXTURE2D_LOD(_FloeHeights, s_linear_clamp_sampler, field, 2.95).ba;
                float nearIce = min(rim.x, rim.y);
                float wash = min(foam.x, foam.y);
                if (wash + nearIce < 0.005) return 0;
                float2 drift = -_OceanWind.xy * (0.084 * _OceanWind.z);
                float froth = SAMPLE_TEXTURE2D_LOD(_FoamTexture, s_linear_repeat_sampler, uv * 3.7 + drift + slope * 0.12, 1).r;
                float2 downwind = field + _OceanWind.xy * (0.55 * _FloeField.z);
                float facing = SAMPLE_TEXTURE2D_LOD(_FloeHeights, s_linear_clamp_sampler, downwind, 2.5).b;
                float impact = saturate(0.12 + crest * 1.8 + length(slope) * 1.7 + facing * 0.52) * exposure;
                float band = saturate(nearIce * 1.32 + wash * (0.28 + impact * 0.94));
                float breakup = smoothstep(0.42,1.15,0.68 * froth + 0.47 * bubbles + 0.24 * impact);
                return weight * band * (0.09 + 0.88 * breakup) * (0.54 + 0.46 * impact);
            }

            float4 Frag(Varyings input, FRONT_FACE_TYPE face : FRONT_FACE_SEMANTIC) : SV_Target
            {
                bool isFront = IS_FRONT_VFACE(face, true, false);

                float3 positionAbs = GetAbsolutePositionWS(input.positionRWS);
                float3 cameraAbs = GetAbsolutePositionWS(GetCurrentViewPosition());
                float2 uv = input.uv;
                float camDist = distance(input.positionRWS, GetCurrentViewPosition());
                float horiz = length(positionAbs.xz - cameraAbs.xz);

                float3 V = GetWorldSpaceNormalizeViewDir(input.positionRWS); // surface -> camera
                float3 I = -V;                                                // camera -> surface
                float3 L = normalize(_OceanFogSunParams.xyz);                 // surface -> sun

                float fade = saturate((200.0 - horiz) / 192.0);

                float exposure = input.wave.w;
                float2 primary = SAMPLE_TEXTURE2D(_NormalsTex, s_trilinear_repeat_sampler, uv).rg;
                float2 secondary = SAMPLE_TEXTURE2D(_NormalsTex, s_trilinear_repeat_sampler, CrossSeaUV(uv)).rg;
                float2 slope = primary * 0.91 + CrossSeaToWorld(secondary) * (0.42 * 0.617);
                slope = input.wave.xy + slope * (fade * lerp(0.64, 1, exposure) / _TexelLength2);
                float3 macroN = normalize(float3(slope.x, 1, slope.y));
                float2 flow = -_OceanWind.xy * _OceanWind.z;
                // Wind streaks move downwind; small ripples fade in sheltered troughs.
                float2 wind = _OceanWind.xy;
                float2 side = float2(wind.y, -wind.x);
                float2 metres = uv / _OceanOptics.x;
                float2 st = float2(dot(metres, side), dot(metres, wind));
                float2 gustUV = st * float2(0.061,0.021) - float2(0,0.048) * _OceanWind.z;
                float gust = SAMPLE_TEXTURE2D(_Capillaries, s_trilinear_repeat_sampler, gustUV).g;
                float fetch = exposure * smoothstep(0.10, 0.87, gust + 0.26 * input.wave.z);
                float2 fineUV = st * float2(0.21,0.36) - float2(0.016,0.14) * _OceanWind.z;
                float2 fine = SAMPLE_TEXTURE2D(_Capillaries, s_trilinear_repeat_sampler, fineUV + slope * 0.085).rg * 2 - 1;
                float2 ripple = SAMPLE_TEXTURE2D(_Capillaries, s_trilinear_repeat_sampler, fineUV.yx * 2.71 + flow * 0.095).gr * 2 - 1;
                float micro = fetch * (1 - smoothstep(6, 42, horiz));
                float2 chop = fine * (0.105 * fetch * fade) + ripple * (0.052 * micro);
                slope += side * chop.x + wind * chop.y;
                float3 N = normalize(float3(slope.x, 1, slope.y));
                // Broaden the GGX lobe when the pixel footprint loses wave detail.
                float3 dx = ddx(N), dy = ddy(N);
                float variance = min(0.035, 0.18 * (dot(dx,dx) + dot(dy,dy)));
                float alpha = sqrt((0.48 + 0.86 * fetch) * 2.0 / (2.0 + _SunReflectionGloss)
                                   + variance + 0.009 * (1 - fade));
                float2 screenUV = input.positionCS.xy * _ScreenSize.zw;
                float3 R = reflect(I, N);
                float3 color;
                if (isFront)
                {
                    float3 T = refract(I, N, rcp(_WaterIOR));
                    float3 through = WaterBackground(input.positionRWS, T, screenUV) * _RefractionColor.rgb;
                    float3 skyDir = normalize(float3(R.x, max(0.01, R.y), R.z));
                    // EuropaSky bakes without the solar disk; SurfaceLight supplies its GGX lobe.
                    float3 sky = SampleSkyTexture(skyDir, sqrt(alpha) * 6, 0).rgb * GetCurrentExposureMultiplier();
                    float3 reflected = IceReflection(sky, screenUV, N) * _ReflectionColor.rgb;
                    float F = F_Schlick(_Refraction0, saturate(dot(N,V)));
                    // A crest screens part of the sky from the lee face of a trough.
                    float shelter = smoothstep(0.01, 0.34, -input.wave.z) * saturate(1 - 1.8 * skyDir.y);
                    // Scattering in the sunlit upper layer survives even when
                    // a wave reflects deep space instead of a bright sky.
                    float crestLight = smoothstep(-.24, .32, input.wave.z);
                    float wrap = saturate(.46 + .54 * dot(N, L));
                    float3 fill = float3(.024, .135, .185) * _OceanAir.x;
                    fill *= (.36 + .64 * wrap + .54 * crestLight) * (1 - .44 * shelter);
                    through += fill;
                    reflected += fill * (.38 + .38 * skyDir.y);
                    color = lerp(through * (1 - 0.26 * shelter), reflected * (1 - 0.38 * shelter), F);
                    color += SurfaceLight(N, V, L, alpha, input.wave.z, macroN);
                }
                else
                {
                    // A totally reflected ray stays in water, including on a screen-space miss.
                    float cosI = saturate(dot(I, N));
                    float k = 1.0 - _WaterIOR * _WaterIOR * (1.0 - cosI * cosI);
                    R.y = -abs(R.y);
                    float3 reflected = WaterBackground(input.positionRWS, R, screenUV);
                    color = reflected;
                    if (k > 0.0)
                    {
                        float cosT = sqrt(k);
                        float3 T = _WaterIOR * I + (cosT - _WaterIOR * cosI) * N;
                        float F = _Refraction0 + (1.0 - _Refraction0) * pow(1.0 - cosT, 5.0);
                        // Adapt to the bright air window without lifting total internal reflection.
                        float depth = max(0.0, _OceanWaterLevel - cameraAbs.y);
                        float adaptation = 1.45 + 2.5 * smoothstep(0.0, 65.0, depth)
                                                  * (1.0 - smoothstep(95.0, 210.0, depth));
                        float3 window = SampleSkyTexture(T, 0, 0).rgb * GetCurrentExposureMultiplier();
                        color = lerp(window * _RefractionColor.rgb * adaptation, reflected, F);
                    }
                }
                float foamAtten = exp2(-horiz * 0.019);
                float foamAmount = saturate(SAMPLE_TEXTURE2D(_FoamAmountTexture, s_linear_repeat_sampler, uv).r);
                float crest = smoothstep(-0.06, 0.32, input.wave.z);
                foamAmount *= _FoamAmountMultiplier * lerp(0.12, 1, exposure) * (0.38 + 0.82 * crest);
                float2 fuv = uv * _FoamScale + flow * (32.0 * _FoamScale / max(_WaterPatchLength, 1.0));
                // World-space breakup is independent of the repeating breaker atlas.
                float2 washUV = positionAbs.xz * float2(0.071, 0.113) + flow * 0.018;
                float breakup = SAMPLE_TEXTURE2D(_FoamTexture, s_linear_repeat_sampler, washUV).r;
                foamAmount *= lerp(0.24, 1.08, smoothstep(0.12, 0.87, breakup));
                fuv += 0.17 * macroN.xz + 0.08 * breakup + fine * 0.035;
                float3 foamTex = SAMPLE_TEXTURE2D(_FoamTexture, s_linear_repeat_sampler, fuv).rgb;
                float mask = SAMPLE_TEXTURE2D(_FoamMaskTexture, s_linear_repeat_sampler, fuv * 2.0).r;
                float width = max(0.035, fwidth(mask) * 0.5);
                float lo = max(mask - width, 0.0);
                float hi = min(mask + width, 1.0);
                float s = saturate((foamAmount - lo) / max(hi - lo, 1e-4));
                s = s * s * (3.0 - 2.0 * s);
                float whiteFoam = saturate(foamTex.r * s * foamAtten * (0.56 + 0.78 * crest));
                float3 ambient = SampleSkyTexture(float3(0, 1, 0), 6, 0).rgb * GetCurrentExposureMultiplier();
                float3 foamLight = ambient + 0.32 + 0.58 * saturate(dot(macroN,L));
                color = lerp(color, foamLight * (0.7 + 0.3 * foamTex.g), whiteFoam * 0.82);

                // Subsurface foam layer from FoamBubbles sampled at a larger scale.
                float subsurface = saturate(foamAmount * 10.0);
                subsurface = subsurface * subsurface * (3.0 - 2.0 * subsurface);
                float subMask = SAMPLE_TEXTURE2D(_FoamMaskTexture, s_linear_repeat_sampler, uv * _SubSurfaceFoamScale).r;
                color += foamLight * _SubSurfaceFoamColor.rgb * (subsurface * subMask * foamAtten * 0.15);
                float contact = ContactFoam(positionAbs, uv, N.xz, subMask, exposure, input.wave.z);
                color = lerp(color, isFront ? float3(0.76,0.91,1.0) : float3(0.22,0.49,0.61),
                             contact * (isFront ? 1.0 : 0.54));

                // Transparent water misses the opaque ice mist pass.
                if (isFront)
                {
                    float3 specular = 0;
                    ApplyEuropaSurfaceMist(input.positionRWS, GetCurrentExposureMultiplier(), color, specular);
                    color = RiftMist(color, positionAbs);
                }
                else
                    color = OceanWaterRay(color, cameraAbs, I, camDist) + OceanShafts(screenUV, camDist);

                return float4(color, 1.0);
            }
            ENDHLSL
        }
    }
    Fallback Off
}
