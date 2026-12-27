Shader "Europa/Deep Space"
{
    Properties
    {
        [ToggleUI] _BlackBackground("Black camera background", Float) = 0
        [NoScaleOffset] _Stars("J2000 star atlas", 2D) = "black" {}
        _Starlight("Starlight", Float) = 125000
        _Glare("Solar glare", Range(0, 2)) = 1
        _Diffraction("Solar diffraction", Range(0, 2)) = 1
        _LensGhost("Lens reflections", Range(0, 2)) = 1
        _Horizon("Atmospheric scattering", Range(0, 2)) = 1
    }
    HLSLINCLUDE
    #pragma target 4.5
    #pragma vertex Vert
    #include "Packages/com.unity.render-pipelines.high-definition/Runtime/Sky/SkyUtils.hlsl"
    #include "Packages/com.unity.render-pipelines.high-definition/Runtime/Lighting/AtmosphericScattering/EuropaHorizon.hlsl"

    TEXTURE2D(_Stars);
    SAMPLER(sampler_Stars);
    float4 _EuropaSun; // Direction towards the light, angular radius in radians
    float2 _EuropaSky; // Intensity, rotation in turns
    CBUFFER_START(UnityPerMaterial)
        float _Starlight, _Glare, _Horizon, _Diffraction, _LensGhost;
        float _BlackBackground;
    CBUFFER_END

    float4 Vert(uint id : SV_VertexID) : SV_POSITION
    {
        return GetFullScreenTriangleVertexPosition(id, UNITY_RAW_FAR_CLIP_VALUE);
    }

    // Evaluate only around the sun, in camera space. No lens artifacts in sky probes.
    float3 SolarOptics(float2 p, float2 sunXY, float visibility, float r, float pixel)
    {
        float core = 385000.0 * exp2(-r * 148.0);
        float aureole = 57000.0 * exp2(-r * 43.0);
        float veil = 8500.0 * exp2(-r * 12.0);
        float3 glow = float3(1.0, 0.91, 0.76) * core + float3(1.0, 0.72, 0.45) * aureole
                    + float3(0.75, 0.81, 1.0) * veil;
        if (visibility > 0.0)
        {
            float width = max(0.00058 + r * 0.012, pixel * 0.65);
            float diagonal = abs(abs(p.x) - abs(p.y)) * 0.7071;
            float rays = exp2(-abs(p.y) / width - r * 26.0)
                       + 0.54 * exp2(-abs(p.x) / width - r * 44.0)
                       + 0.37 * exp2(-diagonal / width - r * 50.0);
            glow += _Diffraction * float3(106000, 96500, 84000) * rays * visibility;
            // Two faint internal reflections along the optical axis, fading on axis.
            float2 ghost = p + sunXY * 0.31;
            float2 glint = p + sunXY * 0.43;
            float disk = 1.0 - smoothstep(0.009, 0.024, length(ghost));
            float spot = exp2(-dot(glint, glint) * 17000.0);
            glow += _LensGhost * visibility * smoothstep(0.03, 0.23, length(sunXY))
                  * (float3(370, 950, 1250) * disk + float3(1720, 920, 520) * spot);
        }
        return glow * (1.0 - smoothstep(0.25, 0.42, r));
    }

    float3 Space(float3 ray, bool camera, float2 positionCS)
    {
        // Two optical scale heights: blue upper haze and a denser ice-crystal layer.
        float altitude = max(ray.y, 0.0);
        float haze = exp2(-altitude * 7.8);
        float crystals = haze * haze;
        float mu = dot(ray, _EuropaSun.xyz);
        float rayleigh = 0.75 * (1.0 + mu * mu);
        // Henyey-Greenstein forward lobe, g = 0.72.
        float invD = rsqrt(1.5184 - 1.44 * mu);
        float mie = 0.4816 * invD * invD * invD;
        // The orbital profile has no atmosphere or ground occluding the lower hemisphere.
        float3 deepSpace = lerp(float3(2, 4, 10), float3(340, 410, 680), saturate(_Horizon));
        float3 airLight = float3(7800, 12900, 23800) * rayleigh;
        float3 iceLight = float3(18200, 18800, 19000) + float3(1150, 1050, 920) * mie;
        float3 background = (deepSpace + _Horizon * (airLight * haze + iceLight * crystals)) * _EuropaSky.x;
        if (camera && _FogEnabled)
        {
            // Match the terrain at grazing angles without dimming the solar disk or the stars.
            if (_EuropaMistDistance.y > 0)
                background = lerp(EuropaHorizonRadiance(altitude), background, smoothstep(.025, .22, altitude));
            else
            {
                float3 horizon = (deepSpace + _Horizon * (airLight + iceLight)) * _EuropaSky.x;
                background += (_FogColor.rgb - horizon) * (crystals * crystals);
            }
        }
        float2 uv = float2(atan2(ray.x, ray.z) * INV_TWO_PI + _EuropaSky.y,
                           asin(clamp(ray.y, -1.0, 1.0)) * INV_PI + 0.5);
        float2 dx = ddx(uv), dy = ddy(uv);
        dx.x -= round(dx.x);
        dy.x -= round(dy.x);
        float3 stars = SAMPLE_TEXTURE2D_GRAD(_Stars, sampler_Stars, uv, dx, dy).rgb;
        float starVisibility = lerp(1.0, smoothstep(0.06, 0.34, ray.y), saturate(_Horizon));
        float3 color = stars * stars * _Starlight * starVisibility;

        float3 offset = ray - _EuropaSun.xyz;
        float r = length(offset);
        float pixel = max(length(ddx(ray)), length(ddy(ray)));
        if (_EuropaSun.w > 0)
        {
            float disk = 1.0 - smoothstep(_EuropaSun.w - pixel * 0.55, _EuropaSun.w + pixel * 0.55, r);
            color += float3(1.0, 0.86, 0.70) * (disk * 16000000.0);
            if (camera)
            {
                // Use the sky ray's own pixel mapping, including the render target's Y orientation.
                float3 sun = mul((float3x3)UNITY_MATRIX_V, _EuropaSun.xyz);
                float3 view = mul((float3x3)UNITY_MATRIX_V, ray);
                float2 plane = view.xy / -view.z;
                float2 pitch = float2(ddx(plane.x), ddy(plane.y));
                UNITY_BRANCH
                if (r < 0.45 && sun.z < -0.001)
                {
                    float2 delta = plane - sun.xy / -sun.z;
                    float2 sunPixel = positionCS - delta / pitch;
                    float2 sunUV = sunPixel * _ScreenSize.zw;
                    float2 edge = abs(sunUV * 2.0 - 1.0);
                    float visibility = 1.0 - smoothstep(0.94, 1.0, max(edge.x, edge.y));
                    if (visibility > 0.0)
                        visibility *= LoadCameraDepth(uint2(sunPixel)) == UNITY_RAW_FAR_CLIP_VALUE ? 1.0 : 0.0;
                    color += _Glare * SolarOptics(delta * (sun.z * view.z), sun.xy, visibility, r, pixel);
                }
            }
        }
        return background + color * _EuropaSky.x;
    }

    float4 Bake(float4 pos : SV_POSITION) : SV_Target
    {
        return float4(Space(-GetSkyViewDirWS(pos.xy), false, pos.xy), 1);
    }
    float4 Display(float4 pos : SV_POSITION) : SV_Target
    {
        // Keep the sky cubemap for indirect lighting and reflections.
        if (_BlackBackground > 0.5)
            return float4(0, 0, 0, 1);
        return float4(Space(-GetSkyViewDirWS(pos.xy), true, pos.xy) * GetCurrentExposureMultiplier(), 1);
    }
    ENDHLSL

    SubShader
    {
        Tags { "RenderPipeline" = "HDRenderPipeline" }
        Cull Off ZWrite Off
        Pass
        {
            ZTest Always
            HLSLPROGRAM
            #pragma fragment Bake
            ENDHLSL
        }
        Pass
        {
            ZTest LEqual
            HLSLPROGRAM
            #pragma fragment Display
            ENDHLSL
        }
    }
}
