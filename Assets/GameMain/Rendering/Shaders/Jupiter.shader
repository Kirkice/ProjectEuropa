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
        HLSLINCLUDE
            #pragma target 4.5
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

            #include "JupiterClouds.hlsl"

            float4 Clouds(Varyings i, float3 rayWS, float3 lightOS)
            {
                float3 ray = normalize(i.rayOS);
                float3 tangent = i.eyeOS - ray * dot(ray, i.eyeOS);
                float r2 = dot(tangent, tangent);
                float mu = sqrt(saturate(1.0 - r2));
                float3 n = normalize(tangent - ray * mu);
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
                float haze = exp2(-5.0 * mu - 62.0 * outside);
                // A pale sunlit rim over a wider red scattering layer, fading to cool night.
                float3 rim = lerp(float3(0.028, 0.068, 0.145), float3(1.0, 0.57, 0.40), day);
                float3 glow = lerp(float3(0.006, 0.014, 0.046), float3(0.42, 0.055, 0.026), day + twilight);
                float3 scatter = (rim * limb + glow * haze) * _Haze * (0.32 + 0.76 * saturate(sun + 0.14));
                float edge = max(fwidth(r2), 0.00001);
                float disk = 1.0 - smoothstep(1.0 - edge, 1.0 + edge, r2);
                // Let the atmospheric sky show through the lower limb, not the upper cloud deck.
                float visibility = lerp(1.0, smoothstep(-0.045, 0.43, rayWS.y), _SurfaceView);
                float3 color = surface * disk + scatter;
                return float4(color * visibility, disk * visibility);
            }
        ENDHLSL
        Pass
        {
            Name "Jovian clouds"
            Tags { "LightMode"="ForwardOnly" }
            ZWrite Off
            ZTest LEqual
            Cull Back
            Blend One OneMinusSrcAlpha
            HLSLPROGRAM
            #pragma vertex Vert
            #pragma fragment Frag
            float4 Frag(Varyings i) : SV_Target
            {
                return Clouds(i, TransformObjectToWorldDir(i.rayOS), TransformWorldToObjectDir(_LightDirection.xyz));
            }
            ENDHLSL
        }
        Pass
        {
            Name "IceMirror"
            Tags { "LightMode"="IceMirror" }
            Cull Front ZWrite Off ZTest LEqual
            HLSLPROGRAM
            #pragma vertex Mirror
            #pragma fragment MirrorClouds
            float4x4 _MirrorObjectToWorld, _MirrorWorldToObject, _FloeVP;
            float4 _FloeEye;
            float _OceanWaterLevel;
            Varyings Mirror(float3 positionOS : POSITION)
            {
                Varyings o;
                float3 p = mul(_MirrorObjectToWorld, float4(positionOS,1)).xyz;
                p.y = 2 * _OceanWaterLevel - p.y;
                o.positionCS = mul(_FloeVP, float4(p,1));
                float3 eye = _FloeEye.xyz;
                eye.y = 2 * _OceanWaterLevel - eye.y;
                o.eyeOS = mul(_MirrorWorldToObject, float4(eye,1)).xyz / 0.48;
                o.rayOS = positionOS / 0.48 - o.eyeOS;
                return o;
            }
            float4 MirrorClouds(Varyings i) : SV_Target
            {
                float3 ray = normalize(mul((float3x3)_MirrorObjectToWorld, i.rayOS));
                float3 light = normalize(mul((float3x3)_MirrorWorldToObject, _LightDirection.xyz));
                return Clouds(i, ray, light);
            }
            ENDHLSL
        }
    }
}
