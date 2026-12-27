Shader "Europa/Orbital Jupiter"
{
    Properties
    {
        [NoScaleOffset] _BaseColorMap("Cloud atlas", 2D) = "white" {}
        _Longitude("Initial longitude", Range(0, 1)) = 0.459
        _RotationSpeed("Rotation (turns per second)", Range(-0.01, 0.01)) = 0.0016
        _Wind("Jet stream strength", Range(0, 2)) = 1
        _Brightness("Cloud brightness", Range(0, 3)) = 1.2
        [NoScaleOffset] _Transmittance("Transmittance LUT", 2D) = "white" {}
        [NoScaleOffset] _Inscatter("Inscatter LUT", 3D) = "" {}
        _Haze("Atmosphere strength", Range(0, 1)) = 1
        _AtmosphereHeight("Atmosphere height / cloud radius", Range(0.024, 0.2)) = 0.105
        _BetaR("Rayleigh RGB (per km)", Vector) = (0.0058, 0.0135, 0.0331, 0)
        _MieG("Mie asymmetry", Range(0, 0.95)) = 0.75
        _SunIntensity("Atmosphere sunlight", Range(0, 100)) = 45
        _CloudRelief("Cloud self shadow", Range(0, 2)) = 1
        _NightFill("Night cloud detail", Range(0, 2)) = 1
        _LightDirection("Distant sun direction (world)", Vector) = (0.88, 0.48, 0.43, 0)
    }
    SubShader
    {
        Tags { "RenderPipeline"="HDRenderPipeline" }
        Pass
        {
            Name "Jovian atmosphere"
            ZWrite Off
            ZTest Always
            Cull Off
            Blend One OneMinusSrcAlpha
            ColorMask RGB

            HLSLPROGRAM
            #pragma target 4.5
            #pragma vertex Vert
            #pragma fragment Frag
            #include "Packages/com.unity.render-pipelines.high-definition/Runtime/RenderPipeline/RenderPass/CustomPass/CustomPassCommon.hlsl"

            TEXTURE2D(_BaseColorMap);
            SAMPLER(sampler_BaseColorMap);
            CBUFFER_START(UnityPerMaterial)
                float4 _LightDirection, _BetaR;
                float _MieG, _SunIntensity, _AtmosphereHeight;
                float _Longitude, _RotationSpeed, _Wind, _Brightness, _Haze;
                float _CloudRelief, _NightFill;
            CBUFFER_END

            float4x4 _WorldToPlanet;
            float3 _EyeInCloudRadii;
            float _CloudRadius;
            #include "JupiterScattering.hlsl"

            #include "JupiterClouds.hlsl"

            float4 Frag(Varyings i) : SV_Target
            {
                UNITY_SETUP_STEREO_EYE_INDEX_POST_VERTEX(i);
                float2 uv = i.positionCS.xy * _ScreenSize.zw;
                float3 nearWS = ComputeWorldSpacePosition(uv, UNITY_NEAR_CLIP_VALUE, UNITY_MATRIX_I_VP);
                float3 ray = -GetWorldSpaceNormalizeViewDir(nearWS);
                float along = -dot(ray, _EyeInCloudRadii);
                float3 tangent = _EyeInCloudRadii + ray * along;
                float r2 = dot(tangent, tangent);
                float top = 1.0 + _AtmosphereHeight;
                float edge = max(fwidth(r2), 1e-5);
                if (along <= 0 || r2 >= top * top) discard;

                // Jupiter is a transparent sky object, so camera depth contains the foreground,
                // not the cloud deck. Intersect the actual disk instead of the old proxy mesh.
                float halfChord = sqrt(top * top - r2);
                float entry = max(along - halfChord, 0.0);
                float depth = LoadCameraDepth(uint2(i.positionCS.xy));
                float viewDepth = LinearEyeDepth(depth, _ZBufferParams);
                if (viewDepth < entry * _CloudRadius * dot(ray, GetViewForwardDir())) discard;

                float mu = sqrt(saturate(1.0 - r2));
                float3 normal = normalize(tangent - ray * mu);
                float3 light = normalize(_LightDirection.xyz);
                float sun = dot(normal, light);
                // Remap the impact parameter, not the texture dimensions: the LUT is baked
                // for one shell. Match both sides of the tangent and leave central rays alone.
                const float lutTop = Rt / CloudKm;
                float scale = (lutTop * lutTop - 1.0) / (top * top - 1.0);
                float grazing = 1.0 - smoothstep(0.0, 0.7, mu);
                float lutR2 = 1.0 + (r2 - 1.0) * lerp(1.0, scale, grazing);
                float3 lutTangent = tangent * sqrt(lutR2 / max(r2, 1e-8));
                float lutChord = min(along, sqrt(max(lutTop * lutTop - lutR2, 0.0)));
                float distanceKm = (lutChord - sqrt(saturate(1.0 - lutR2))) * CloudKm;
                float3 transmission;
                float3 haze = InscatteredLight((lutTangent - ray * lutChord) * CloudKm, ray,
                    light, distanceKm, r2 <= 1.0, transmission);
                float disk = 1.0 - smoothstep(1.0 - edge, 1.0 + edge, r2);
                float opacity = 1.0 - dot(transmission, float3(0.213, 0.715, 0.072));
                float alpha = lerp(_Haze * saturate(opacity), 1.0, disk);
                float3 localNormal = mul((float3x3)_WorldToPlanet, normal);
                float3 localLight = mul((float3x3)_WorldToPlanet, light);
                float relief;
                float3 clouds = CloudDeck(localNormal, localLight, sun, _Time.y, relief);
                // Use the same daylight cloud deck and thin limb through the porthole and in flight.
                float albedo = dot(clouds, float3(0.213, 0.715, 0.072));
                float3 bands = sqrt(lerp(albedo.xxx, clouds, 0.46) * 0.8);
                float daylight = sqrt(saturate(0.72 * sun + 0.28)) * smoothstep(-0.5, 0.08, sun);
                float3 direct = bands * relief * daylight * (0.75 + 0.25 * mu) * _Brightness;
                float3 indirect = bands * float3(0.013, 0.019, 0.028) * _NightFill;
                float3 scatter = haze * float3(1.0, 0.75, 0.48) * 0.045 * _Haze;
                return float4((direct * float3(1.04, 1.0, 0.91) + indirect) * disk + scatter, alpha);
            }
            ENDHLSL
        }
    }
}
