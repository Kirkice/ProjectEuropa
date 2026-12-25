Shader "Europa/Orbital ice"
{
    Properties
    {
        [NoScaleOffset] _Mosaic("Voyager / Galileo albedo", 2D) = "gray" {}
        [NoScaleOffset] _Fractures("Local ice fractures", 2D) = "white" {}
        _Longitude("Central meridian offset", Range(0,1)) = 0.25
        _SunDirection("Direction to Sun", Vector) = (0.84, 0.5, -0.4, 0)
        _Intensity("Ice brightness", Range(0, 4)) = 1.25
    }
    SubShader
    {
        Tags { "RenderPipeline"="HDRenderPipeline" "Queue"="Transparent-90" "RenderType"="Transparent" }
        Pass
        {
            Name "Europa globe"
            Tags { "LightMode"="ForwardOnly" }
            // 进近时相机会进入包围球，使用远侧表面生成视线。
            Cull Front
            ZWrite Off
            Blend One OneMinusSrcAlpha
            HLSLPROGRAM
            #pragma target 4.5
            #pragma vertex Vert
            #pragma fragment Frag
            #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Common.hlsl"
            #include "Packages/com.unity.render-pipelines.high-definition/Runtime/ShaderLibrary/ShaderVariables.hlsl"
            TEXTURE2D(_Mosaic);
            SAMPLER(sampler_Mosaic);
            TEXTURE2D(_Fractures);
            SAMPLER(sampler_Fractures);
            CBUFFER_START(UnityPerMaterial)
                float4 _SunDirection;
                float _Longitude, _Intensity;
            CBUFFER_END

            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float3 sight : TEXCOORD0;
                nointerpolation float3 origin : TEXCOORD1;
            };

            Varyings Vert(float3 positionOS : POSITION)
            {
                Varyings o;
                o.positionCS = TransformObjectToHClip(positionOS);
                o.origin = TransformWorldToObject(GetCurrentViewPosition()) / 0.48;
                o.sight = positionOS / 0.48 - o.origin;
                return o;
            }

            float4 Frag(Varyings i) : SV_Target
            {
                // 解析球面与视线的交点，近轨镜头中也不显露代理网格的棱角。
                float3 ray = normalize(i.sight);
                float along = dot(i.origin, ray);
                clip(-along);
                float3 foot = i.origin - ray * along;
                float d = 1.0 - dot(foot, foot);
                float mu = sqrt(saturate(d));
                float3 n = normalize(foot - ray * mu);
                float2 uv = float2(atan2(n.x, -n.z) * INV_TWO_PI + _Longitude,
                                   asin(clamp(n.y, -1.0, 1.0)) * INV_PI + 0.5);
                float2 dx = ddx(uv), dy = ddy(uv);
                dx.x -= round(dx.x);
                dy.x -= round(dy.x);
                float ice = SAMPLE_TEXTURE2D_GRAD(_Mosaic, sampler_Mosaic, uv, dx, dy).r;
                float grain = SAMPLE_TEXTURE2D(_Fractures, sampler_Fractures, n.xz * 19.0).r;
                float close = 1.0 - smoothstep(1.15, 2.8, length(i.origin));
                float3 rock = float3(0.19, 0.12, 0.085);
                float3 frost = float3(0.78, 0.90, 1.0);
                float3 albedo = lerp(rock, frost, smoothstep(0.12, 0.91, ice));
                albedo *= (0.5 + ice * 0.72) * lerp(1.0, 0.84 + 0.36 * grain, close);
                float solar = dot(n, TransformWorldToObjectDir(_SunDirection.xyz));
                float sun = sqrt(saturate(solar)) * smoothstep(0.0, 0.16, solar);
                float3 light = float3(0.018, 0.033, 0.060) + sun * float3(1.0, 0.965, 0.91);
                float3 surface = albedo * light * _Intensity;
                float edge = max(fwidth(d), 0.00001);
                float disk = smoothstep(-edge, edge, d);
                float rim = exp2(-mu * 12.0 + min(0.0, d) * 240.0) * saturate(solar + 0.18);
                return float4(surface * disk + float3(0.34, 0.63, 1.0) * rim, disk);
            }
            ENDHLSL
        }
    }
}
