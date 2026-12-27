Shader "Europa/Prorok Exhaust"
{
    Properties
    {
        [HDR] _Core("Plasma core", Color) = (1.5, 3.6, 5.8, 1)
        [HDR] _Sheath("Ion sheath", Color) = (0.025, 0.22, 0.85, 1)
    }
    SubShader
    {
        Tags { "RenderPipeline"="HDRenderPipeline" "Queue"="Transparent+10" "RenderType"="Transparent" }
        Pass
        {
            Name "Cruise plasma"
            Tags { "LightMode"="ForwardOnly" }
            Cull Back
            ZWrite Off
            ZTest LEqual
            Blend One One
            ColorMask RGB
            HLSLPROGRAM
            #pragma target 4.5
            #pragma vertex Vert
            #pragma fragment Frag
            #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Common.hlsl"
            #include "Packages/com.unity.render-pipelines.high-definition/Runtime/ShaderLibrary/ShaderVariables.hlsl"

            CBUFFER_START(UnityPerMaterial)
                float4 _Core, _Sheath;
            CBUFFER_END

            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float3 entry : TEXCOORD0;
                nointerpolation float3 eye : TEXCOORD1;
            };

            Varyings Vert(float3 positionOS : POSITION)
            {
                Varyings o;
                o.positionCS = TransformObjectToHClip(positionOS);
                o.entry = positionOS;
                o.eye = TransformWorldToObject(GetCurrentViewPosition());
                return o;
            }

            float4 Frag(Varyings i) : SV_Target
            {
                // Each nozzle owns a unit box, with its mouth at +Z. Integrate
                // across the visible chord so even an axial view has a bright core.
                float3 ray = normalize(i.entry - i.eye);
                float3 exitDist = (0.5 - sign(ray) * i.entry) / max(abs(ray), 1e-6);
                float lengthOS = min(exitDist.x, min(exitDist.y, exitDist.z));
                const int steps = 16;
                float3 stepOS = ray * (lengthOS / steps);
                float3 p = i.entry + 0.5 * stepOS;
                float2 radiance = 0;
                float time = _Time.y;
                [unroll]
                for (int j = 0; j < steps; ++j, p += stepOS)
                {
                    float t = 0.5 - p.z;
                    float wave = sin(38.0 * t - 15.0 * time) + 0.45 * sin(71.0 * t - 23.0 * time);
                    float width = 0.155 + t * (0.085 + 0.012 * wave);
                    float r2 = dot(p.xy, p.xy) / (width * width);
                    float falloff = (1.0 - t) * (1.0 - t);
                    float2 density = exp2(-r2 * float2(2.5, 0.95));
                    radiance += density * float2(falloff * falloff, falloff) * (1.0 + 0.085 * wave);
                }
                radiance *= (lengthOS / steps) * 5.0;
                return float4(_Core.rgb * radiance.x + _Sheath.rgb * radiance.y, 0);
            }
            ENDHLSL
        }
    }
}
