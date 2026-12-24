Shader "Europa/Ice Horizon"
{
    Properties { [NoScaleOffset] _Ridges("Ridges: normal XZ, frost, visibility", 2D) = "white" {} }
    SubShader
    {
        Tags { "RenderPipeline"="HDRenderPipeline" "RenderType"="Opaque" "Queue"="Geometry" }
        HLSLINCLUDE
        #pragma target 4.5
        #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Common.hlsl"
        #include "Packages/com.unity.render-pipelines.high-definition/Runtime/ShaderLibrary/ShaderVariables.hlsl"
        #include "Packages/com.unity.render-pipelines.high-definition/Runtime/Lighting/AtmosphericScattering/EuropaMist.hlsl"
        #include "IceSkirt.hlsl"
        TEXTURE2D(_Ridges);
        SAMPLER(sampler_Ridges);
        struct Varyings
        {
            float4 positionCS : SV_POSITION;
            float3 positionRWS : TEXCOORD0;
            float4 uv : TEXCOORD1;
        };
        Varyings Vert(float3 positionOS : POSITION, float4 uv : TEXCOORD0)
        {
            Varyings o;
            o.positionRWS = TransformObjectToWorld(positionOS);
            o.positionCS = TransformWorldToHClip(o.positionRWS);
            o.uv = uv;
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
                float3 world = GetAbsolutePositionWS(i.positionRWS);
                float dist = distance(i.positionRWS, GetCurrentViewPosition());
                float3 horizon = EuropaHorizonRadiance(-GetWorldSpaceNormalizeViewDir(i.positionRWS).y) * GetCurrentExposureMultiplier();
                if (i.uv.z > 1.5)
                    return float4(IceSkirt(world.xz, dist, horizon), 1);
                float4 data = SAMPLE_TEXTURE2D(_Ridges, sampler_Ridges, i.uv.xy);
                float2 slope = data.rg * 2 - 1;
                float3 normal = float3(slope.x, sqrt(saturate(1 - dot(slope, slope))), slope.y);
                float3 frost = lerp(float3(.39, .56, .78), float3(.93, .98, 1.0), data.b);
                float3 light = float3(6200, 8600, 12600) * (.72 + .48 * normal.y);
                if (_DirectionalLightCount > 0)
                    light += .59 * _DirectionalLightDatas[0].color * INV_PI
                           * saturate(dot(normal, -_DirectionalLightDatas[0].forward)) * data.a;
                light *= frost * (.44 + data.b) * GetCurrentExposureMultiplier();
                if (_FogEnabled)
                {
                    float relief = smoothstep(.20, .34, i.uv.w) * lerp(.82, .63, i.uv.z);
                    light = lerp(IceSkirt(world.xz, dist, horizon), light, relief);
                }
                return float4(light, 1);
            }
            ENDHLSL
        }
    }
}
