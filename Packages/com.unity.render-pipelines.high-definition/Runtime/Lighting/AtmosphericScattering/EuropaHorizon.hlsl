#ifndef HDRP_EUROPA_HORIZON_INCLUDED
#define HDRP_EUROPA_HORIZON_INCLUDED

float4 _EuropaMistDistance; // start, inverse range, opacity, aerial depth

// Sky, fog and distant terrain use the same clear-air and ice-crystal scale heights.
float3 EuropaHorizonRadiance(float elevation)
{
    float air = exp2(-7.8 * max(0.0, elevation));
    float3 fraction = lerp((air * air).xxx, air.xxx, float3(.29, .41, .56));
    return _FogColor.rgb * fraction;
}
#endif
