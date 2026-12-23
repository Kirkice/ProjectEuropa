Shader "Europa/Deep Space"
{
    Properties
    {
        [NoScaleOffset] _Stars("J2000 star atlas", 2D) = "black" {}
        _Starlight("Starlight", Float) = 125000
        _Glare("Solar glare", Range(0, 2)) = 1
        _Horizon("Atmospheric scattering", Range(0, 2)) = 1
    }
    HLSLINCLUDE
    #pragma target 4.5
    #pragma vertex Vert
    #include "Packages/com.unity.render-pipelines.high-definition/Runtime/Sky/SkyUtils.hlsl"

    TEXTURE2D(_Stars);
    SAMPLER(sampler_Stars);
    float4 _EuropaSun; // Direction towards the light, angular radius in radians
    float2 _EuropaSky; // Intensity, rotation in turns
    CBUFFER_START(UnityPerMaterial)
        float _Starlight, _Glare, _Horizon;
    CBUFFER_END

    float4 Vert(uint id : SV_VertexID) : SV_POSITION
    {
        return GetFullScreenTriangleVertexPosition(id, UNITY_RAW_FAR_CLIP_VALUE);
    }

    float3 Space(float3 ray, bool camera)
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
        float3 deepSpace = float3(340, 410, 680);
        float3 airLight = float3(7800, 12900, 23800) * rayleigh;
        float3 iceLight = float3(18200, 18800, 19000) + float3(1150, 1050, 920) * mie;
        float3 color = deepSpace + _Horizon * (airLight * haze + iceLight * crystals);
        float2 uv = float2(atan2(ray.x, ray.z) * INV_TWO_PI + _EuropaSky.y,
                           asin(clamp(ray.y, -1.0, 1.0)) * INV_PI + 0.5);
        // Wrap the longitude derivative too: the meridian must not select the coarsest mip.
        float2 dx = ddx(uv), dy = ddy(uv);
        dx.x -= round(dx.x);
        dy.x -= round(dy.x);
        float3 stars = SAMPLE_TEXTURE2D_GRAD(_Stars, sampler_Stars, uv, dx, dy).rgb;
        color += stars * stars * _Starlight * smoothstep(0.06, 0.34, ray.y);

        float3 offset = ray - _EuropaSun.xyz;
        float r = length(offset);
        float pixel = max(length(ddx(ray)), length(ddy(ray)));
        if (_EuropaSun.w > 0 && r < 0.24)
        {
            float disk = 1.0 - smoothstep(_EuropaSun.w - pixel * 0.55, _EuropaSun.w + pixel * 0.55, r);
            float light = disk * 16000000.0;
            if (camera)
            {
                // Diffraction stays local to the solar image; never bake lens effects into probes.
                float2 p = mul((float3x3)UNITY_MATRIX_V, offset).xy;
                float spike = min(abs(p.x), abs(p.y) * 1.8);
                float rays = exp2(-spike * 1050.0 - r * 80.0);
                float glare = 240000.0 * exp2(-r * 112.0) + 21000.0 * exp2(-r * 27.0);
                light += _Glare * (glare + 23000.0 * rays) * (1.0 - smoothstep(0.16, 0.24, r));
            }
            color += float3(1.0, 0.86, 0.70) * light;
        }
        color *= _EuropaSky.x;
        // Correct only the horizon color mismatch, preserving the sky's scattering gradient.
        if (camera && _FogEnabled)
        {
            float3 horizon = (deepSpace + _Horizon * (airLight + iceLight)) * _EuropaSky.x;
            color += (_FogColor.rgb - horizon) * (crystals * crystals);
        }
        return color;
    }

    float4 Bake(float4 pos : SV_POSITION) : SV_Target
    {
        return float4(Space(-GetSkyViewDirWS(pos.xy), false), 1);
    }
    float4 Display(float4 pos : SV_POSITION) : SV_Target
    {
        return float4(Space(-GetSkyViewDirWS(pos.xy), true) * GetCurrentExposureMultiplier(), 1);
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
