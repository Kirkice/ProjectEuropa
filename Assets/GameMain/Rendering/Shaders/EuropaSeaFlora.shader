Shader "Europa/Sea Flora"
{
    Properties
    {
        _MainTex("Albedo", 2D) = "white" {}
        [Normal] _NormalMap("Normal map (linear RGB, unused for lighting)", 2D) = "bump" {}
        _EmissionMap("Emission map", 2D) = "black" {}
        _Color("Albedo tint", Color) = (1, 1, 1, 1)
        [HDR] _EmissionColor("HDR emission (values above 1 read as raw > 1)", Color) = (0, 0, 0, 1)
        _NormalStrength("Normal micro-contrast", Range(0, 1)) = 1
        _AlbedoBoost("Albedo boost (deep-water readability)", Range(0, 8)) = 4.5
    }
    SubShader
    {
        Tags { "RenderPipeline"="HDRenderPipeline" "RenderType"="Opaque" "Queue"="Geometry" }
        Cull Back
        HLSLINCLUDE
        #pragma target 4.5
        #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Common.hlsl"
        #include "Packages/com.unity.render-pipelines.high-definition/Runtime/ShaderLibrary/ShaderVariables.hlsl"

        CBUFFER_START(UnityPerMaterial)
            float4 _MainTex_ST;
            float4 _Color;
        float4 _EmissionColor;
        float _NormalStrength;
        float _AlbedoBoost;
        CBUFFER_END

        TEXTURE2D(_MainTex);
        SAMPLER(sampler_MainTex);
        TEXTURE2D(_NormalMap);
        SAMPLER(sampler_NormalMap);
        TEXTURE2D(_EmissionMap);
        SAMPLER(sampler_EmissionMap);

        struct Varyings
        {
            float4 positionCS : SV_POSITION;
            float2 uv : TEXCOORD0;
        };

        Varyings Vert(float3 positionOS : POSITION, float2 uv : TEXCOORD0)
        {
            Varyings o;
            o.positionCS = TransformWorldToHClip(TransformObjectToWorld(positionOS));
            o.uv = TRANSFORM_TEX(uv, _MainTex);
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
            void Depth() {}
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
            float4 Frag(Varyings i) : SV_Target
            {
                float3 albedo = SAMPLE_TEXTURE2D(_MainTex, sampler_MainTex, i.uv).rgb * _Color.rgb;
                // The waterscape fog pass shades from the depth-derived geometric normal, so the
                // normal map only adds a subtle crevice contrast to the raw albedo.
                float3 tangentNormal = SAMPLE_TEXTURE2D(_NormalMap, sampler_NormalMap, i.uv).rgb * 2.0 - 1.0;
                float flatness = saturate(tangentNormal.z);
                albedo *= lerp(1.0, 0.80 + 0.20 * flatness, _NormalStrength);
                albedo = saturate(albedo * _AlbedoBoost);

                float3 emission = SAMPLE_TEXTURE2D(_EmissionMap, sampler_EmissionMap, i.uv).rgb * _EmissionColor.rgb;
                // Raw albedo stays <= 1. HDR emission is carried by raw components above 1 so the
                // waterscape fog pass can preserve the excess instead of treating it as albedo.
                return float4(albedo + max(emission, 0.0), 1.0);
            }
            ENDHLSL
        }
    }
    Fallback Off
}
