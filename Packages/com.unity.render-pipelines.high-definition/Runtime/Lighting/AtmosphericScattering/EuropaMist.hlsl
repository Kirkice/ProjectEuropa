#ifndef HDRP_EUROPA_MIST_INCLUDED
#define HDRP_EUROPA_MIST_INCLUDED

// Additional suspended ice, not HDRP's base atmospheric extinction. Distance.y == 0 disables it.
#include "EuropaHorizon.hlsl"
float4 _EuropaMistLayer;    // base altitude, inverse half-height, crystal opacity, clear radius
TEXTURE2D(_EuropaDrifts);

float2 EuropaDriftUV(float2 worldXZ) { return worldXZ / 224.0; }

float EuropaMistRamp(float distanceWS)
{
    return saturate((distanceWS - _EuropaMistDistance.x) * _EuropaMistDistance.y);
}

// Keep specular separate for HDRP split lighting. Add in-scattering only once, in the caller's exposure space.
void ApplyEuropaMist(float distanceWS, float altitude, float2 drift, float3 horizon,
                     inout float3 diffuse, inout float3 specular)
{
    float clear = _EuropaMistLayer.w;
    float nearWeight = smoothstep(clear, clear + 10.0, distanceWS);
    // The line of sight to a summit leaves the ice layer; keep the low valleys hazy.
    float column = rcp(1.0 + max(altitude - _EuropaMistLayer.x, 0.0) * _EuropaMistLayer.y * .19);
    float aerial = _EuropaMistDistance.w * smoothstep(.4, 2.6, distanceWS / max(1.0, _EuropaMistDistance.x)) * nearWeight * column;
    float2 heights = lerp(_WorldSpaceCameraPos.yy, altitude.xx, float2(.25, .75));
    float2 density = exp2(-abs(heights - _EuropaMistLayer.x) * _EuropaMistLayer.y);
    float pockets = smoothstep(.16, .78, dot(drift, float2(.4, .6)));
    float crystals = dot(density, float2(.35, .65)) * lerp(.48, 1.0, pockets) * _EuropaMistLayer.z;
    crystals *= nearWeight * lerp(.42, 1.0, smoothstep(28.0, 145.0, distanceWS));
    float distanceOpacity = EuropaMistRamp(distanceWS) * _EuropaMistDistance.z * nearWeight * column;
    float luma = dot(diffuse + specular, float3(.2126, .7152, .0722));
    diffuse = lerp(diffuse, luma.xxx, aerial);
    diffuse = lerp(diffuse, horizon * float3(.68, .86, 1.06), aerial * .55);
    diffuse = lerp(diffuse, horizon * float3(.93, 1.02, 1.12), crystals);
    diffuse = lerp(diffuse, horizon, distanceOpacity);
    specular *= (1.0 - aerial) * (1.0 - aerial * .55) * (1.0 - crystals) * (1.0 - distanceOpacity);
}

void ApplyEuropaSurfaceMist(float3 positionRWS, float exposure, inout float3 diffuse, inout float3 specular)
{
    float distanceWS = distance(positionRWS, GetCurrentViewPosition());
    UNITY_BRANCH if (_FogEnabled && _EuropaMistDistance.y > 0 && distanceWS > _EuropaMistLayer.w)
    {
        float3 world = GetAbsolutePositionWS(positionRWS);
        // Deferred lighting is a compute kernel: sample explicitly, without screen derivatives.
        float2 drift = SAMPLE_TEXTURE2D_LOD(_EuropaDrifts, s_linear_repeat_sampler, EuropaDriftUV(world.xz), 0).ba;
        float elevation = (world.y - _WorldSpaceCameraPos.y) / distanceWS;
        ApplyEuropaMist(distanceWS, world.y, drift, EuropaHorizonRadiance(elevation) * exposure, diffuse, specular);
    }
}
#endif
