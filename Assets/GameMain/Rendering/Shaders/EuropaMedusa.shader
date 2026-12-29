Shader "Europa/Medusa"
{
    Properties
    {
        _Color("Tissue", Color) = (0.85, 0.38, 0.75, 0.45)
        _Height("Height", Float) = 0.78
    }
    SubShader
    {
        Tags { "RenderPipeline"="HDRenderPipeline" "Queue"="Transparent+5" "RenderType"="Transparent" }
        Pass
        {
            Tags { "LightMode"="ForwardOnly" }
            ZWrite Off Cull Off Blend SrcAlpha OneMinusSrcAlpha
            HLSLPROGRAM
            #pragma target 4.5
            #pragma vertex Vert
            #pragma fragment Frag
            #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Common.hlsl"
            #include "Packages/com.unity.render-pipelines.high-definition/Runtime/ShaderLibrary/ShaderVariables.hlsl"
            #include "SubnauticaWaterCommon.hlsl"
            CBUFFER_START(UnityPerMaterial)
                float4 _Color;
                float _Height;
            CBUFFER_END
            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float3 positionRWS : TEXCOORD0;
                float3 normal : TEXCOORD1;
                float pulse : TEXCOORD2;
            };
            Varyings Vert(float3 p : POSITION, float3 normal : NORMAL)
            {
                Varyings o;
                float3 anchor = GetAbsolutePositionWS(TransformObjectToWorld(float3(0,0,0)));
                float phase = _OceanWind.z * 2.65 + dot(anchor.xz, float2(0.36,0.47));
                float tail = saturate(0.5 - p.y / _Height);
                o.pulse = pow(saturate(0.5 + 0.5 * sin(phase)), 3);
                p.xz *= 1.0 - 0.14 * o.pulse;
                p.x += 0.09 * _Height * tail * tail * sin(phase - 4.0 * tail);
                o.positionRWS = TransformObjectToWorld(p);
                o.positionCS = TransformWorldToHClip(o.positionRWS);
                o.normal = TransformObjectToWorldNormal(normal);
                return o;
            }
            float4 Frag(Varyings i) : SV_Target
            {
                float3 ray = i.positionRWS - GetCurrentViewPosition();
                float3 dir = SafeNormalize(ray);
                float rim = 1.0 - saturate(abs(dot(normalize(i.normal), dir)));
                float3 camera = GetAbsolutePositionWS(GetCurrentViewPosition());
                float3 p = GetAbsolutePositionWS(i.positionRWS);
                float3 light = OceanDaylight(_OceanWaterLevel - p.y, OceanWaterAt(p).extinction.rgb) * IceSunlight(p);
                float edge = rim * rim;
                float through = saturate(dot(dir, UnderwaterSun()));
                float3 glow = _Color.rgb * (0.36 + 0.24 * i.pulse + light * (0.32 + through * through));
                glow += float3(0.16,0.71,0.96) * edge * (0.52 + 0.31 * i.pulse + 0.46 * light);
                float opacity = _Color.a * (0.63 + 0.14 * i.pulse) + 0.48 * edge;
                return float4(EuropaOceanFog(glow, dir, length(ray), camera), saturate(opacity));
            }
            ENDHLSL
        }
    }
}
