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
    }
    SubShader
    {
        Tags { "RenderPipeline"="HDRenderPipeline" "RenderType"="Opaque" "Queue"="Geometry" }
        HLSLINCLUDE
        #pragma target 4.5
        #pragma multi_compile_instancing
        #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Common.hlsl"
        #include "Packages/com.unity.render-pipelines.high-definition/Runtime/ShaderLibrary/ShaderVariables.hlsl"
        #include "SubnauticaWaterCommon.hlsl"
        CBUFFER_START(UnityPerMaterial)
            float4 _MainTex_ST, _Color, _EmissionColor;
            float _NormalStrength, _AlbedoBoost, _Roughness;
        CBUFFER_END
        TEXTURE2D(_MainTex); SAMPLER(sampler_MainTex);
        TEXTURE2D(_NormalMap); SAMPLER(sampler_NormalMap);
        TEXTURE2D(_EmissionMap); SAMPLER(sampler_EmissionMap);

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
        };
        Varyings Vert(Attributes i)
        {
            UNITY_SETUP_INSTANCE_ID(i);
            Varyings o;
            o.positionRWS = TransformObjectToWorld(i.positionOS);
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
                float3 albedo = SAMPLE_TEXTURE2D(_MainTex, sampler_MainTex, i.uv).rgb * _Color.rgb * _AlbedoBoost;
                float3 n = SafeNormalize(i.normal);
                float3 t = SafeNormalize(i.tangent.xyz - n * dot(i.tangent.xyz, n));
                float3 b = cross(n,t) * i.tangent.w;
                float2 xy = (SAMPLE_TEXTURE2D(_NormalMap, sampler_NormalMap, i.uv).rg * 2 - 1) * _NormalStrength;
                n = SafeNormalize(n * sqrt(max(0.001, 1 - dot(xy,xy))) + t * xy.x + b * xy.y);
                float3 emission = SAMPLE_TEXTURE2D(_EmissionMap, sampler_EmissionMap, i.uv).rgb * _EmissionColor.rgb;
                return float4(OceanShadeSurface(albedo, emission, GetAbsolutePositionWS(i.positionRWS), n, _Roughness, 1), 1);
            }
            ENDHLSL
        }
    }
}
