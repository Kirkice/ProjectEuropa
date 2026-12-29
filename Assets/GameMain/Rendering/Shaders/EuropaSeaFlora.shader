Shader "Europa/Sea Flora"
{
    Properties
    {
        _MainTex("Albedo", 2D) = "white" {}
        [NoScaleOffset] _NormalMap("Tangent normal (linear RGB)", 2D) = "bump" {}
        [NoScaleOffset] _EmissionMap("Emission", 2D) = "black" {}
        _Color("Albedo tint", Color) = (1,1,1,1)
        [HDR] _EmissionColor("Emission radiance", Color) = (0,0,0,1)
        _NormalStrength("Normal strength", Range(0,1)) = 1
        _AlbedoBoost("Albedo scale", Float) = 2.1
        _Roughness("Roughness", Range(0.1,1)) = 0.66
        [Enum(Standard,0,Scales,1,Skin,2,Leaf,3,Coral,4,Stone,5)] _Habitat("Surface", Float) = 0
        [NoScaleOffset] _Relief("Reef micro slopes (AG)", 2D) = "gray" {}
        [NoScaleOffset] _Sediment("Sediment and cavities", 2D) = "white" {}
        [Enum(UnityEngine.Rendering.CullMode)] _CullMode("Cull", Float) = 2
        _Cutoff("Cutout", Range(0,1)) = 0
        _Motion("Bend: span, frequency, mode, pivot", Vector) = (0,0,0,0)
    }
    SubShader
    {
        Tags { "RenderPipeline"="HDRenderPipeline" "RenderType"="Opaque" "Queue"="Geometry" }
        Cull [_CullMode]
        HLSLINCLUDE
        #pragma target 4.5
        #pragma multi_compile_instancing
        #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Common.hlsl"
        #include "Packages/com.unity.render-pipelines.high-definition/Runtime/ShaderLibrary/ShaderVariables.hlsl"
        #include "SubnauticaWaterCommon.hlsl"
        CBUFFER_START(UnityPerMaterial)
            float4 _MainTex_ST, _Color, _EmissionColor;
            float _NormalStrength, _AlbedoBoost, _Roughness, _Cutoff;
            float _Habitat;
            float4 _Motion;
        CBUFFER_END
        TEXTURE2D(_MainTex); SAMPLER(sampler_MainTex);
        TEXTURE2D(_NormalMap); SAMPLER(sampler_NormalMap);
        TEXTURE2D(_EmissionMap); SAMPLER(sampler_EmissionMap);
        TEXTURE2D(_Relief);
        TEXTURE2D(_Sediment);

        struct Attributes
        {
            float3 positionOS : POSITION;
            float3 normalOS : NORMAL;
            float4 tangentOS : TANGENT;
            float2 uv : TEXCOORD0;
            UNITY_VERTEX_INPUT_INSTANCE_ID
        };
        struct Varyings
        {
            float4 positionCS : SV_POSITION;
            float2 uv : TEXCOORD0;
            float3 positionRWS : TEXCOORD1;
            float3 normal : TEXCOORD2;
            float4 tangent : TEXCOORD3;
            float3 rest : TEXCOORD4;
        };
        // Local coordinates keep adjacent fins and the body on the same wave.
        float3 Bend(float3 p)
        {
            if (_Motion.z == 0) return p;
            float span = _Motion.x;
            float3 anchor = GetAbsolutePositionWS(TransformObjectToWorld(float3(0,0,0)));
            // A leviathan's stroke follows its size, not the distance travelled
            // through the world-space phase used to desynchronise small fry.
            float lengthWS = abs(span) * length(TransformObjectToWorldDir(
                _Motion.z == 2 ? float3(1,0,0) : float3(0,0,1), false));
            float massive = _Motion.z == 1 ? 0 : smoothstep(2.0, 8.0, lengthWS);
            float cadence = lerp(_Motion.y, min(_Motion.y, 5.0 * rsqrt(max(1.0, lengthWS))), massive);
            float clock = _OceanWind.z * cadence + dot(anchor, float3(0.22, 1.65, 0.14)) * (1.0 - massive);
            if (_Motion.z == 1)
            {
                float height = saturate((p.y - _Motion.w) / span);
                p.x += span * 0.064 * height * height * sin(clock - height);
            }
            else if (_Motion.z == 2)
            {
                float wing = saturate(2.0 * abs(p.x - _Motion.w) / span);
                p.y += span * 0.105 * wing * wing * sin(clock - 1.7 * wing);
            }
            else
            {
                float tail = saturate(0.5 - (p.z - _Motion.w) / span);
                float stroke = abs(span) * lerp(0.078, 0.051, massive) * tail * tail * sin(clock - 5.4 * tail);
                if (_Motion.z == 3) p.x += stroke;
                else p.y += stroke;
            }
            return p;
        }

        Varyings Vert(Attributes i)
        {
            UNITY_SETUP_INSTANCE_ID(i);
            Varyings o;
            o.positionRWS = TransformObjectToWorld(Bend(i.positionOS));
            o.rest = i.positionOS;
            o.positionCS = TransformWorldToHClip(o.positionRWS);
            o.normal = TransformObjectToWorldNormal(i.normalOS);
            o.tangent = float4(TransformObjectToWorldDir(i.tangentOS.xyz), i.tangentOS.w * GetOddNegativeScale());
            o.uv = TRANSFORM_TEX(i.uv, _MainTex);
            return o;
        }
        ENDHLSL
        Pass
        {
            Name "DepthForwardOnly"
            Tags { "LightMode"="DepthForwardOnly" }
            ColorMask 0 ZWrite On
            HLSLPROGRAM
            #pragma vertex Vert
            #pragma fragment Depth
            void Depth(Varyings i)
            {
                if (_Cutoff > 0) clip(SAMPLE_TEXTURE2D(_MainTex, sampler_MainTex, i.uv).a - _Cutoff);
            }
            ENDHLSL
        }
        Pass
        {
            Name "ForwardOnly"
            Tags { "LightMode"="ForwardOnly" }
            ZTest Equal ZWrite Off
            HLSLPROGRAM
            #pragma vertex Vert
            #pragma fragment Frag
            float4 Frag(Varyings i, bool front : SV_IsFrontFace) : SV_Target
            {
                float4 sampleColor = SAMPLE_TEXTURE2D(_MainTex, sampler_MainTex, i.uv);
                if (_Cutoff > 0) clip(sampleColor.a - _Cutoff);
                float3 albedo = sampleColor.rgb * _Color.rgb * _AlbedoBoost;
                float3 n = SafeNormalize(i.normal) * (front ? 1 : -1);
                float3 t = SafeNormalize(i.tangent.xyz - n * dot(i.tangent.xyz, n));
                float3 b = cross(n,t) * i.tangent.w;
                float2 xy = (SAMPLE_TEXTURE2D(_NormalMap, sampler_NormalMap, i.uv).rg * 2 - 1) * _NormalStrength;
                n = SafeNormalize(n * sqrt(max(0.001, 1 - dot(xy,xy))) + t * xy.x + b * xy.y);
                float3 emission = SAMPLE_TEXTURE2D(_EmissionMap, sampler_EmissionMap, i.uv).rgb * _EmissionColor.rgb;
                float3 p = GetAbsolutePositionWS(i.positionRWS);
                if (_Habitat == 0)
                    return float4(OceanShadeSurface(albedo, emission, p, n, _Roughness, 1), 1);

                float rough = _Roughness, ao = 1, transmission = 0, sheen = 0;
                if (_Habitat <= 2)
                {
                    // Rest space keeps scales attached through the tail stroke.
                    float3 body = i.rest / max(abs(_Motion.x), 0.001);
                    sheen = 0.36;
                    if (_Habitat == 1)
                    {
                        float2 grid = body.zy * float2(46, 58);
                        float visible = 1.0 - smoothstep(0.22, 0.7, max(fwidth(grid.x), fwidth(grid.y)));
                        grid.x += 0.5 * floor(grid.y);
                        float2 cell = frac(grid) - 0.5;
                        float scale = 1.0 - smoothstep(0.29, 0.5, length(cell));
                        n = SafeNormalize(n + (cell.x*t + cell.y*b) * (0.24 * visible * scale));
                        rough -= 0.065 * visible * scale;
                        float tail = saturate(0.5 - (i.rest.z - _Motion.w) / _Motion.x);
                        float fins = max(smoothstep(0.72, 0.92, tail), smoothstep(0.13, 0.22, abs(body.y)));
                        transmission = 0.58 * max(fins, 1.0 - sampleColor.a);
                    }
                }
                else if (_Habitat == 3)
                {
                    float tip = saturate((i.rest.y - _Motion.w) / _Motion.x);
                    albedo *= lerp(float3(0.43,0.65,0.52), float3(1.28,1.15,0.83), tip);
                    transmission = 0.45 + 0.46 * tip;
                    ao = lerp(0.53, 1.0, smoothstep(0, 0.43, tip));
                    sheen = 0.12;
                }
                else
                {
                    // A second, metre-scale projection complements the baked
                    // tangent normals even on models with very small atlas UVs.
                    bool stone = _Habitat == 5;
                    float2 uv = p.xz + p.y * float2(0.61,-0.79);
                    float2 slope = SAMPLE_TEXTURE2D(_Relief, s_trilinear_repeat_sampler, uv * (stone ? 0.82 : 3.8)).ag * 2 - 1;
                    float4 sand = SAMPLE_TEXTURE2D(_Sediment, s_trilinear_repeat_sampler, uv * 0.65);
                    float fill = stone ? smoothstep(0.54, 0.96, n.y + 0.6 * (sand.a - 0.5)) : 0;
                    albedo = lerp(albedo, sand.rgb * _AlbedoBoost, 0.44 * fill);
                    float3 gradient = float3(slope.x, dot(slope, float2(0.61,-0.79)), slope.y);
                    n = SafeNormalize(n + (gradient - n * dot(n,gradient)) * (stone ? 0.62 : 0.28));
                    ao = lerp(0.72, 1.0, smoothstep(0.04, 0.59, sand.a));
                    rough = clamp(rough + 0.15 * fill + 0.18 * (0.5 - sand.a), 0.2, 0.96);
                    transmission = stone ? 0 : 0.25;
                }
                return float4(OceanShadeSurface(albedo, emission, p, n, rough, ao, 1, true, transmission, sheen), 1);
            }
            ENDHLSL
        }
    }
}
