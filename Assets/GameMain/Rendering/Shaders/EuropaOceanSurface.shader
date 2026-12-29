Shader "Europa/Subnautica Ocean Surface"
{
    Properties
    {
        [NoScaleOffset] _WaterDisplacementMap("Wave displacement", 2D) = "black" {}
        [NoScaleOffset] _NormalsTex("Water normals", 2D) = "gray" {}
        [NoScaleOffset] _FoamTexture("WaterFoam (Subnautica)", 2D) = "white" {}
        [NoScaleOffset] _FoamMaskTexture("FoamBubbles mask (Subnautica)", 2D) = "black" {}
        [NoScaleOffset] _FoamAmountTexture("Runtime foam accumulation", 2D) = "black" {}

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
    }

    SubShader
    {
        Tags { "RenderPipeline"="HDRenderPipeline" "Queue"="Transparent" "RenderType"="Transparent" }

        HLSLINCLUDE
            #pragma target 4.5

            #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Common.hlsl"
            #include "Packages/com.unity.render-pipelines.high-definition/Runtime/ShaderLibrary/ShaderVariables.hlsl"
            #include "SubnauticaWaterCommon.hlsl"

            TEXTURE2D(_WaterDisplacementMap);
            TEXTURE2D(_NormalsTex);
            TEXTURE2D(_FoamTexture);
            TEXTURE2D(_FoamMaskTexture);
            TEXTURE2D(_FoamAmountTexture);
            TEXTURE2D(_FloeMirror);
            float4x4 _FloeVP;
            float4 _FloeEye;

            CBUFFER_START(UnityPerMaterial)
                float4 _ReflectionColor;
                float4 _RefractionColor;
                float4 _BackLightTint;
                float4 _SubSurfaceFoamColor;
                float _TexelLength2;
                float _Refraction0;
                float _SunReflectionGloss;
                float _SunReflectionAmount;
                float _WaveHeightThicknessScale;
                float _FoamScale;
                float _FoamAmountMultiplier;
                float _SubSurfaceFoamScale;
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
                float3 p = TransformObjectToWorld(input.positionOS);
                float range = distance(p.xz, GetCurrentViewPosition().xz);
                output.uv = GetAbsolutePositionWS(p).xz * _OceanOptics.x;
                output.positionRWS = p + OceanDisplacement(TEXTURE2D_ARGS(_WaterDisplacementMap, s_linear_repeat_sampler), output.uv, range);
                output.positionCS = TransformWorldToHClip(output.positionRWS);
                return output;
            }

            // The HDRP color pyramid precedes the fog pass. Fog only the distance
            // beyond the interface, and never pull a foreground object into the water.
            float3 Refraction(float3 surface, float3 dir, float2 screenUV, out float gap)
            {
                float z = -TransformWorldToView(surface).z;
                float3 vs = TransformWorldToViewDir(dir);
                float2 offset = float2(-0.1, 0.2) * vs.xy / max(z, _ProjectionParams.y);
                offset.y *= saturate((1 - screenUV.y) * 4);
                float2 uv = screenUV + offset;
                float2 border = saturate(min(uv, 1 - uv) * 44);
                uv = lerp(screenUV, uv, border.x * border.y);
                float raw = LoadCameraDepth(uint2(uv * _ScreenSize.xy));
                float behind = saturate((LinearEyeDepth(raw, _ZBufferParams) - z) * 10);
                uv = lerp(screenUV, uv, behind);
                if (behind < 1) raw = LoadCameraDepth(uint2(uv * _ScreenSize.xy));
                gap = 560;
                float3 color = 0;
                if (raw != UNITY_RAW_FAR_CLIP_VALUE)
                {
                    gap = max(0, LinearEyeDepth(raw, _ZBufferParams) - z) / max(-vs.z, 0.1);
                    color = SampleCameraColor(uv);
                }
                return OceanWaterRay(color, GetAbsolutePositionWS(surface), dir, gap);
            }

            // Hermite interpolation of the three underwater sky exposure keys.
            float SkyBrightness(float depth)
            {
                bool rising = depth < 46.9322815;
                float start = rising ? 0.0029296875 : 46.9322815;
                float span = rising ? 46.9322815 - start : 111.61734 - start;
                float t = saturate((depth - start) / span);
                float2 values = rising ? float2(1.509675, 3.9798403) : float2(3.9798403, 1);
                float2 slopes = rising ? float2(0, 0.007167647) : float2(0.007167647, -0.0460669);
                return lerp(values.x, values.y, t*t*(3 - 2*t))
                     + span*t*(1-t)*dot(slopes, float2(1-t, -t));
            }

            // The reflected hemisphere sees scattered light, not a copy of the
            // colour buffer (which also contains the seabed and the vehicle).
            float3 UnderSurface(float3 origin, float3 I, float3 N, float depth)
            {
                float visible = 1 - smoothstep(43, 110, depth);
                float eta = rcp(_OceanOptics.y);
                float ci = saturate(dot(I, N));
                float k = 1 - eta * eta * (1 - ci * ci);
                float transition = clamp(fwidth(k), .008, .12);
                if (visible <= 0) return 0;

                float3 R = reflect(I, N);
                R.y = -abs(R.y);
                float3 reflected = OceanWaterRay(0, origin, R, 180);
                // Average across the pixel footprint at the critical angle.
                float window = smoothstep(-transition, transition, k);
                if (window <= 0) return reflected * visible;
                float ct = sqrt(max(k, .25 * transition));
                float rs = (eta*ci - ct) / (eta*ci + ct);
                float rp = (ci - eta*ct) / (ci + eta*ct);
                float transmission = window * (1 - .5 * (rs*rs + rp*rp));
                float3 T = normalize(eta * (I - ci * N) + ct * N);
                float3 sky = OceanSky(T) * _RefractionColor.rgb * SkyBrightness(depth);
                return lerp(reflected, sky, transmission) * visible;
            }

            float3 IceReflection(float3 sky, float3 p, float3 eye, float3 N, float metres)
            {
                // The mirror belongs to one camera. Scene views and secondary
                // cameras must never read it using their own screen coordinates.
                float3 delta = eye - _FloeEye.xyz;
                if (metres > 230 || _FloeField.w == 0 || dot(delta,delta) > .0025) return sky;
                float4 clip = mul(_FloeVP, float4(p, 1));
                if (clip.w <= 0) return sky;
                float2 uv = .5 + .5 * clip.xy / clip.w;
                #if UNITY_UV_STARTS_AT_TOP
                    uv.y = 1 - uv.y;
                #endif
                float3 slope = mul((float3x3)UNITY_MATRIX_V, float3(N.x,0,N.z));
                uv += float2(slope.x,-slope.z) * float2(.036,.074);
                float2 border = saturate(min(uv,1-uv) * 38);
                float mip = 1.0 + 2.3 * smoothstep(2, 70, metres);
                float4 ice = SAMPLE_TEXTURE2D_LOD(_FloeMirror, s_trilinear_clamp_sampler, uv, mip) * border.x * border.y;
                return sky * (1 - ice.a) + ice.rgb;
            }

            float IceContact(float2 xz)
            {
                float2 uv = FloeUV(xz);
                if (_FloeField.z == 0 || FloeWeight(uv) == 0) return 0;
                float2 coverage = SAMPLE_TEXTURE2D_LOD(_FloeHeights, s_linear_clamp_sampler, uv, 1.35).ba;
                return min(coverage.x, coverage.y) * FloeWeight(uv);
            }

            float4 Frag(Varyings input, FRONT_FACE_TYPE face : FRONT_FACE_SEMANTIC) : SV_Target
            {
                bool front = IS_FRONT_VFACE(face, true, false);
                float3 p = GetAbsolutePositionWS(input.positionRWS);
                float3 eye = GetAbsolutePositionWS(GetCurrentViewPosition());
                float3 delta = p - eye;
                float metres = length(delta);
                float3 I = delta / metres;
                float range = length(delta.xz);
                float2 uv = input.uv;
                float2 screenUV = input.positionCS.xy * _ScreenSize.zw;
                float fade = WaveFade(range);
                float2 slope = SAMPLE_TEXTURE2D(_NormalsTex, s_trilinear_repeat_sampler, uv).rg * fade;
                float depth = max(0, _OceanWaterLevel - eye.y);
                if (!front) slope *= lerp(.74, .08, smoothstep(4, 67, depth));
                float3 N = normalize(float3(slope.x, _TexelLength2, slope.y));
                float3 light = _OceanFogLightColor.rgb;
                float3 color;
                float gap = 560;
                if (front)
                {
                    float3 R = reflect(I, N);
                    float3 T = refract(I, N, _OceanOptics.y);
                    float3 transmitted = Refraction(input.positionRWS, T, screenUV, gap) * _RefractionColor.rgb;
                    float3 sky = IceReflection(OceanSky(R, 0), p, eye, N, range) * _ReflectionColor.rgb;
                    float fresnel = _Refraction0 + (1 - _Refraction0) * pow(1 - saturate(dot(-I,N)), 5);
                    float horizon = saturate(1 - 2 * range / _ProjectionParams.z);
                    color = lerp(transmitted, sky * horizon, fresnel * horizon);

                    float2 broad = SAMPLE_TEXTURE2D_LOD(_NormalsTex, s_linear_repeat_sampler, uv, 6).rg * fade;
                    float tilt = saturate(1 - _TexelLength2 * rsqrt(dot(broad,broad) + _TexelLength2*_TexelLength2));
                    float alignment = dot(I, _OceanFogSunParams.xyz);
                    float glow = 15 * pow(tilt, 1.2) * pow(max(alignment, -0.55 * alignment), 3)
                               + max(0, p.y - _OceanWaterLevel) * _WaveHeightThicknessScale;
                    float glint = pow(saturate(dot(R, _OceanFogSunParams.xyz)), _SunReflectionGloss);
                    color += light * (glow * _BackLightTint.rgb * _RefractionColor.rgb + glint * _SunReflectionAmount);
                }
                else
                {
                    color = UnderSurface(p, I, N, depth);
                }

                float amount = saturate(SAMPLE_TEXTURE2D(_FoamAmountTexture, s_linear_repeat_sampler, uv).r);
                amount *= exp(-0.02 * range) * _FoamAmountMultiplier;
                float contact = max(saturate(1 - gap / 5), IceContact(p.xz));
                amount = amount * (1 + contact * 30) + contact * 0.25;
                float2 foamUV = uv * _FoamScale;
                float3 foam = SAMPLE_TEXTURE2D(_FoamTexture, s_trilinear_repeat_sampler, foamUV).rgb;
                float mask = SAMPLE_TEXTURE2D(_FoamMaskTexture, s_trilinear_repeat_sampler, foamUV * 2).r;
                if (!front) amount *= .22 * (1 - smoothstep(1, 12, depth));
                float coverage = smoothstep(max(0, mask - 0.025), min(1, mask + 0.025), amount);
                float bubbles = SAMPLE_TEXTURE2D(_FoamMaskTexture, s_trilinear_repeat_sampler, uv * _SubSurfaceFoamScale).r;
                color += light * _SubSurfaceFoamColor.rgb * (bubbles * smoothstep(0, 0.1, amount));
                color = lerp(color, 2 * foam * (light + _OceanFogAmbientColor), foam.r * coverage);
                color = front ? OceanAerial(color, I, metres) : OceanWaterRay(color, eye, I, metres);
                return float4(color, 1.0);
            }
            ENDHLSL
        }
    }
    Fallback Off
}
