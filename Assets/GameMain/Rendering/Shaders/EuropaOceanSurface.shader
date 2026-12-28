Shader "Europa/Subnautica Ocean Surface"
{
    Properties
    {
        [NoScaleOffset] _WaterDisplacementMap("Wave displacement", 2D) = "black" {}
        [NoScaleOffset] _NormalsTex("Water normals", 2D) = "gray" {}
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

        Pass
        {
            Name "Subnautica ocean"
            Tags { "LightMode"="ForwardOnly" }
            Cull Off
            ZWrite On
            ZTest LEqual
            Blend Off

            HLSLPROGRAM
            #pragma target 4.5
            #pragma vertex Vert
            #pragma fragment Frag

            #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Common.hlsl"
            #include "Packages/com.unity.render-pipelines.high-definition/Runtime/ShaderLibrary/ShaderVariables.hlsl"
            #include "SubnauticaWaterCommon.hlsl"

            TEXTURE2D(_WaterDisplacementMap);
            TEXTURE2D(_NormalsTex);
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
            };

            Varyings Vert(Attributes input)
            {
                Varyings output;
                float3 positionRWS = TransformObjectToWorld(input.positionOS);
                float3 positionAbs = GetAbsolutePositionWS(positionRWS);
                float3 cameraAbs = GetAbsolutePositionWS(GetCurrentViewPosition());

                float2 uv = positionAbs.xz * 100.0 / max(_WaterPatchLength, 1.0);
                // Original vertex shader fades waves out beyond 200 m from the camera.
                float fade = saturate((200.0 - distance(cameraAbs.xz, positionAbs.xz)) / 192.0);
                float3 disp = SAMPLE_TEXTURE2D_LOD(_WaterDisplacementMap, s_linear_repeat_sampler, uv, 0.0).xyz * 0.01;
                positionRWS += disp * fade;

                output.positionRWS = positionRWS;
                output.positionCS = TransformWorldToHClip(positionRWS);
                output.uv = uv;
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

            float3 IceReflection(float3 sky, float2 screenUV, float3 N, float metres)
            {
                if (metres > 230 || _FloeField.z == 0) return sky;
                float3 slope = mul((float3x3)UNITY_MATRIX_V, float3(N.x,0,N.z));
                float2 uv = screenUV + float2(slope.x,-slope.z) * float2(0.055,0.19);
                float2 border = saturate(min(uv,1-uv) * 38);
                float4 ice = SAMPLE_TEXTURE2D_LOD(_FloeMirror, s_linear_clamp_sampler, uv, 0) * border.x * border.y;
                return sky * (1 - ice.a) + ice.rgb;
            }

            // Mips of the waterline silhouette give a narrow frothy rim and a
            // broader, broken wash outside it, including on the far side of ice.
            float ContactFoam(float3 p, float2 uv, float2 slope, float bubbles)
            {
                float2 field = FloeUV(p.xz);
                float weight = FloeWeight(field);
                if (_FloeField.z == 0 || weight == 0) return 0;
                float2 rim = SAMPLE_TEXTURE2D_LOD(_FloeHeights, s_linear_clamp_sampler, field, 1.35).ba;
                float2 foam = SAMPLE_TEXTURE2D_LOD(_FloeHeights, s_linear_clamp_sampler, field, 2.95).ba;
                float nearIce = min(rim.x, rim.y);
                float wash = min(foam.x, foam.y);
                if (wash + nearIce < 0.005) return 0;
                float2 drift = float2(-0.09,0.064) * _FloeField.w;
                float froth = SAMPLE_TEXTURE2D_LOD(_FoamTexture, s_linear_repeat_sampler, uv * 3.7 + drift + slope * 0.12, 1).r;
                float impact = saturate(0.31 + (p.y - _OceanWaterLevel) * 2.35 + length(slope) * 2.15);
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

                // Use pixel derivatives on both faces. A second, rotated octave breaks up
                // the repeated 20 m pattern without blurring the boundary of Snell's window.
                float2 slope = SAMPLE_TEXTURE2D(_NormalsTex, s_linear_repeat_sampler, uv).rg;
                float2 detail = SAMPLE_TEXTURE2D(_NormalsTex, s_linear_repeat_sampler, float2(-uv.y, uv.x) * 2.73).rg;
                slope += float2(detail.y, -detail.x) * 0.26;
                float3 N = normalize(float3(slope.x * fade, _TexelLength2, slope.y * fade));
                float2 screenUV = input.positionCS.xy * _ScreenSize.zw;
                float3 R = reflect(I, N);
                float3 color;
                if (isFront)
                {
                    float3 T = refract(I, N, rcp(_WaterIOR));
                    float3 through = WaterBackground(input.positionRWS, T, screenUV) * _RefractionColor.rgb;
                    float3 reflected = IceReflection(OceanSky(R), screenUV, N, camDist) * _ReflectionColor.rgb;
                    float F = _Refraction0 + (1.0 - _Refraction0) * pow(1.0 - saturate(dot(N,V)), 5.0);
                    color = lerp(through, reflected, F);
                    float crest = saturate((positionAbs.y - _OceanWaterLevel) * 2.5);
                    color += _BackLightTint.rgb * _WaveHeightThicknessScale * crest * pow(saturate(dot(I,L)), 3.0);
                    float spec = pow(saturate(dot(R,L)), _SunReflectionGloss) * _SunReflectionAmount;
                    color += _OceanFogLightColor.rgb * spec;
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
                        color = lerp(OceanSky(T) * _RefractionColor.rgb * adaptation, reflected, F);
                    }
                }
                float foamAtten = exp2(-horiz * 0.0288539);
                float foamAmount = saturate(SAMPLE_TEXTURE2D(_FoamAmountTexture, s_linear_repeat_sampler, uv).r);
                foamAmount *= _FoamAmountMultiplier;
                float2 fuv = uv * _FoamScale;
                float3 foamTex = SAMPLE_TEXTURE2D(_FoamTexture, s_linear_repeat_sampler, fuv).rgb;
                float mask = SAMPLE_TEXTURE2D(_FoamMaskTexture, s_linear_repeat_sampler, fuv * 2.0).r;
                float lo = max(mask - 0.025, 0.0);
                float hi = min(mask + 0.025, 1.0);
                float s = saturate((foamAmount - lo) / max(hi - lo, 1e-4));
                s = s * s * (3.0 - 2.0 * s);
                float whiteFoam = saturate(foamTex.r * s * foamAtten);
                float3 foamLight = OceanSky(float3(0, 1, 0)) + 0.45;
                color = lerp(color, foamLight * (0.7 + 0.3 * foamTex.g), saturate(whiteFoam * 0.5));

                // Subsurface foam layer from FoamBubbles sampled at a larger scale.
                float subsurface = saturate(foamAmount * 10.0);
                subsurface = subsurface * subsurface * (3.0 - 2.0 * subsurface);
                float subMask = SAMPLE_TEXTURE2D(_FoamMaskTexture, s_linear_repeat_sampler, uv * _SubSurfaceFoamScale).r;
                color += foamLight * _SubSurfaceFoamColor.rgb * (subsurface * subMask * foamAtten * 0.15);
                float contact = ContactFoam(positionAbs, uv, N.xz, subMask);
                color = lerp(color, isFront ? float3(0.76,0.91,1.0) : float3(0.22,0.49,0.61),
                             contact * (isFront ? 1.0 : 0.54));

                // The fullscreen waterscape pass runs before transparents, so the ocean shader
                // integrates the same water fog inline (matching the original pipeline order).
                color = isFront ? OceanAerial(color, I, camDist) : OceanWaterRay(color, cameraAbs, I, camDist);

                return float4(color, 1.0);
            }
            ENDHLSL
        }
    }
    Fallback Off
}
