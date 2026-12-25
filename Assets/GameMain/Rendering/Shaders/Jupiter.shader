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
        _CloudRelief("Cloud self shadow", Range(0, 2)) = 1
        _NightFill("Night cloud detail", Range(0, 2)) = 1
        [ToggleUI] _SurfaceView("Fade into surface atmosphere", Float) = 1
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
                float _CloudRelief, _NightFill, _SurfaceView;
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

            float CloudHeight(float3 albedo)
            {
                // Bright ammonia plumes above the darker belts; compress the bright zones.
                return sqrt(saturate(dot(albedo, float3(0.25, 0.6, 0.15))));
            }

            float3 CloudDeck(float3 n, float3 lightOS, float sun, float time, out float relief)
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
                // Alternate jet directions with latitude, keeping the storm core coherent.
                float equator = saturate(1.0 - n.y * n.y);
                float jets = sin(uv.y * 78.0) + 0.4 * sin(uv.y * 153.0);
                // Blend fixed frequencies so latitude gradients stay bounded over long sessions.
                float shear = lerp(sin(time * 0.065 + n.y * 6.0), sin(time * 0.12 + n.y * 6.0), equator);
                float drift = sin(time * 0.048 + n.y * 3.0);
                uv.x += (0.007 * jets * shear + 0.011 * equator * drift) * _Wind * (1.0 - vortex) * equator;
                float s, c;
                sincos(0.85 * sin(time * 0.27) * vortex * vortex * _Wind, s, c);
                uv += (c - 1.0) * storm + s * float2(-storm.y, storm.x);
                float3 clouds = SAMPLE_TEXTURE2D_GRAD(_BaseColorMap, sampler_BaseColorMap, uv, dx, dy).rgb;
                relief = 1.0;
                UNITY_BRANCH
                if (sun > -0.16 && _CloudRelief > 0.0)
                {
                    // Convert the light tangent to longitude/latitude, damping pole distortion.
                    float invLat = rsqrt(max(equator, 0.025));
                    float3 east = float3(-n.z, 0, n.x) * invLat;
                    float2 toward = float2(dot(east, lightOS) * (0.5 * invLat),
                                           dot(cross(east, n), lightOS));
                    toward *= 0.0012 + 0.0024 * (1.0 - saturate(sun));
                    float height = CloudHeight(clouds);
                    float nearH = CloudHeight(SAMPLE_TEXTURE2D_GRAD(_BaseColorMap, sampler_BaseColorMap, uv + toward, dx, dy).rgb);
                    float farH = CloudHeight(SAMPLE_TEXTURE2D_GRAD(_BaseColorMap, sampler_BaseColorMap, uv + toward * 3.2, dx * 2, dy * 2).rgb);
                    float shade = max(nearH - height, (farH - height) * 0.72 - 0.04 * saturate(sun));
                    relief += clamp((height - nearH) * 0.65 - max(shade, 0.0) * 1.4, -0.46, 0.18) * _CloudRelief;
                }
                return clouds;
            }

            float4 Frag(Varyings i) : SV_Target
            {
                float3 ray = normalize(i.rayOS);
                float3 tangent = i.eyeOS - ray * dot(ray, i.eyeOS);
                float r2 = dot(tangent, tangent);
                float mu = sqrt(saturate(1.0 - r2));
                float3 n = normalize(tangent - ray * mu);
                float3 rayWS = TransformObjectToWorldDir(ray);
                float3 lightOS = TransformWorldToObjectDir(_LightDirection.xyz);
                float sun = dot(n, lightOS);
                float relief;
                float3 clouds = CloudDeck(n, lightOS, sun, _Time.y, relief);
                float day = smoothstep(-0.16, 0.34, sun);
                float twilight = smoothstep(-0.38, 0.08, sun) * (1.0 - day);
                float3 fill = lerp(float3(0.070, 0.096, 0.154) * _NightFill, float3(0.045, 0.063, 0.103), day);
                float3 warm = lerp(float3(1.38, 0.83, 0.56), float3(1.12, 0.98, 0.86), smoothstep(0.0, 0.54, sun));
                float3 direct = warm * sqrt(saturate(sun + 0.16)) * day * relief;
                float3 surface = clouds * (fill + direct + twilight * float3(0.115, 0.068, 0.055))
                               * (0.36 + 0.64 * mu) * _Brightness;

                // Thin optical limb and exponential outer falloff, no fullscreen integration.
                float outside = max(r2 - 1.0, 0.0);
                float limb = exp2(-9.5 * mu - 130.0 * outside);
                float haze = exp2(-4.0 * mu - 65.0 * outside);
                float3 scatter = lerp(float3(0.028, 0.068, 0.145), float3(0.55, 0.79, 1.0), day);
                scatter *= _Haze * (0.32 + 0.76 * saturate(sun + 0.14));
                float edge = max(fwidth(r2), 0.00001);
                float disk = 1.0 - smoothstep(1.0 - edge, 1.0 + edge, r2);
                // Let the atmospheric sky show through the lower limb, not the upper cloud deck.
                float visibility = lerp(1.0, smoothstep(-0.045, 0.43, rayWS.y), _SurfaceView);
                float3 color = surface * disk + scatter * (limb + float3(0.12, 0.20, 0.34) * haze);
                return float4(color * visibility, disk * visibility);
            }
            ENDHLSL
        }
    }
}
