Shader "Europa/Observation port"
{
    Properties
    {
        [NoScaleOffset] _Surface("Markings / scratches / residue", 2D) = "white" {}
        _Ink("Etched markings", Color) = (0.58, 0.86, 1, 0.55)
        _Reflection("Cabin reflection", Range(0, 2)) = 1
    }
    SubShader
    {
        Tags { "RenderPipeline"="HDRenderPipeline" "Queue"="Transparent+5" "RenderType"="Transparent" }
        Pass
        {
            Tags { "LightMode"="ForwardOnly" }
            ZWrite Off
            Cull Off
            Blend One OneMinusSrcAlpha
            HLSLPROGRAM
            #pragma target 4.5
            #pragma vertex Vert
            #pragma fragment Frag
            #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Common.hlsl"
            #include "Packages/com.unity.render-pipelines.high-definition/Runtime/ShaderLibrary/ShaderVariables.hlsl"
            TEXTURE2D(_Surface);
            SAMPLER(sampler_Surface);
            CBUFFER_START(UnityPerMaterial)
                float4 _Ink;
                float _Reflection;
            CBUFFER_END
            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float2 uv : TEXCOORD0;
                float3 view : TEXCOORD1;
            };
            Varyings Vert(float3 positionOS : POSITION, float2 uv : TEXCOORD0)
            {
                Varyings o;
                o.positionCS = TransformObjectToHClip(positionOS);
                o.view = TransformWorldToObject(GetCurrentViewPosition()) - positionOS;
                o.uv = uv;
                return o;
            }
            float4 Frag(Varyings i) : SV_Target
            {
                float2 p = i.uv * 2.0 - 1.0;
                float radius = length(p);
                clip(1.0 - radius);
                float3 marks = SAMPLE_TEXTURE2D(_Surface, sampler_Surface, i.uv).rgb;
                // 双层玻璃：刻度固定在内表面，窗框反光随视点轻微错位。
                float2 reflected = p - normalize(i.view).xy * 0.105;
                float arc = exp2(-abs(length(reflected) - 0.973) * 165.0);
                float edge = smoothstep(0.65, 1.0, radius);
                float light = saturate(0.28 + 0.55 * p.y + 0.35 * p.x);
                float wear = (1.0 - marks.g) * 0.018 + (1.0 - marks.b) * 0.035;
                float sheen = (0.004 + edge * 0.045 + arc * 0.12 + wear) * light * _Reflection;
                float ink = marks.r * _Ink.a;
                return float4(_Ink.rgb * ink + float3(0.34, 0.71, 1.0) * sheen, ink + edge * 0.08);
            }
            ENDHLSL
        }
    }
}
