Shader "Europa/Jupiter"
{
    Properties
    {
        [NoScaleOffset] _BaseColorMap("Cloud atlas", 2D) = "white" {}
        _Longitude("Initial longitude", Range(0, 1)) = 0.459
        _RotationSpeed("Rotation (turns per second)", Range(-0.01, 0.01)) = 0.0016
        _Wind("Jet stream strength", Range(0, 2)) = 1
        _Brightness("Cloud brightness", Range(0, 3)) = 1.2
        _Haze("Limb scattering", Range(0, 2)) = 1
        _LightDirection("Distant sun direction (world)", Vector) = (0.88, 0.48, 0.43, 0)
    }
    SubShader
    {
        Tags { "RenderPipeline"="HDRenderPipeline" "Queue"="Transparent-100" "RenderType"="Transparent" }
        Pass
        {
            Name "Jovian clouds"
            Tags { "LightMode"="ForwardOnly" }
            ZWrite Off
            ZTest LEqual
            Cull Back
            Blend One OneMinusSrcAlpha

            HLSLPROGRAM
            #pragma target 4.5
            #pragma vertex Vert
            #pragma fragment Frag
            #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Common.hlsl"
            #include "Packages/com.unity.render-pipelines.high-definition/Runtime/ShaderLibrary/ShaderVariables.hlsl"

            TEXTURE2D(_BaseColorMap);
            SAMPLER(sampler_BaseColorMap);
            CBUFFER_START(UnityPerMaterial)
                float4 _LightDirection;
                float _Longitude, _RotationSpeed, _Wind, _Brightness, _Haze;
            CBUFFER_END

            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float3 rayOS : TEXCOORD0;
                nointerpolation float3 eyeOS : TEXCOORD1;
            };

            Varyings Vert(float3 positionOS : POSITION)
            {
                Varyings o;
                // Unit sphere proxy bounds the entire halo. Work in planet radii.
                o.positionCS = TransformObjectToHClip(positionOS);
                o.eyeOS = TransformWorldToObject(GetCurrentViewPosition()) / 0.48;
                o.rayOS = positionOS / 0.48 - o.eyeOS;
                return o;
            }

            float3 CloudDeck(float3 n, float time)
            {
                float2 uv = float2(atan2(-n.x, n.z) * INV_TWO_PI + _Longitude - time * _RotationSpeed,
                                   asin(clamp(n.y, -1.0, 1.0)) * INV_PI + 0.5);
                // Wrap derivatives at the longitude seam before selecting mip levels.
                float2 dx = ddx(uv), dy = ddy(uv);
                dx.x -= round(dx.x);
                dy.x -= round(dy.x);
                float2 storm = float2(frac(uv.x - 0.364 + 0.5) - 0.5, uv.y - 0.387);
                float2 q = storm * float2(24, 25);
                float vortex = saturate(1.0 - dot(q, q));
                float jets = sin(uv.y * 78.0) + 0.45 * sin(uv.y * 153.0);
                // Bounded shear keeps the bands coherent even after hours of simulation.
                float shear = sin(time * 0.11 + n.y * 6.0);
                uv.x += 0.008 * jets * shear * _Wind * (1.0 - vortex) * (1.0 - n.y * n.y);
                float s, c;
                sincos(0.85 * sin(time * 0.27) * vortex * vortex * _Wind, s, c);
                uv += (c - 1.0) * storm + s * float2(-storm.y, storm.x);
                return SAMPLE_TEXTURE2D_GRAD(_BaseColorMap, sampler_BaseColorMap, uv, dx, dy).rgb;
            }

            float4 Frag(Varyings i) : SV_Target
            {
                float3 ray = normalize(i.rayOS);
                float3 tangent = i.eyeOS - ray * dot(ray, i.eyeOS);
                float r2 = dot(tangent, tangent);
                float mu = sqrt(saturate(1.0 - r2));
                float3 n = normalize(tangent - ray * mu);
                float3 normalWS = TransformObjectToWorldNormal(n);
                float3 rayWS = TransformObjectToWorldDir(ray);
                float sun = dot(normalWS, normalize(_LightDirection.xyz));
                float day = smoothstep(-0.18, 0.32, sun);
                float3 clouds = CloudDeck(n, _Time.y);
                float3 fill = float3(0.045, 0.063, 0.103);
                float3 direct = float3(1.12, 0.98, 0.84) * sqrt(saturate(sun + 0.12)) * day;
                float3 surface = clouds * (fill + direct) * (0.48 + 0.52 * mu) * _Brightness;

                // Thin optical limb and exponential outer falloff, no fullscreen integration.
                float limb = exp2(-8.0 * mu);
                float halo = exp2(-103.0 * max(r2 - 1.0, 0.0));
                float3 scatter = lerp(float3(0.045, 0.09, 0.19), float3(0.48, 0.72, 1.0), day);
                scatter *= _Haze * (0.45 + 0.65 * saturate(sun));
                float disk = 1.0 - smoothstep(1.0 - fwidth(r2), 1.0 + fwidth(r2), r2);
                // Let the atmospheric sky show through the lower limb, not the upper cloud deck.
                float visibility = smoothstep(-0.045, 0.43, rayWS.y);
                float3 color = surface * disk + scatter * limb * halo;
                return float4(color * visibility, disk * visibility);
            }
            ENDHLSL
        }
    }
}
