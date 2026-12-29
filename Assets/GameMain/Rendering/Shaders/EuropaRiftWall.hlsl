#ifndef EUROPA_RIFT_WALL_INCLUDED
#define EUROPA_RIFT_WALL_INCLUDED

// Reuse the IceLand strata across the two cut meshes. Local UVs on the
// submerged shell are scaled with the iceberg and cannot meet the upper rim.
TEXTURE2D(_SeaRiftStrata);
float4 _SeaRiftSpan; // waterline, join elevation, inverse transition height
float4 _OceanAir; // crest scattering, mist strength, waterline

// Additional sea spray stays low in the chasm. Leave nearby silhouettes and
// the sky clear, and use the same wind-swept pockets on the water and walls.
float3 RiftMist(float3 color, float3 world)
{
    float3 eye = _WorldSpaceCameraPos.xyz;
    float range = distance(eye, world);
    if (!_FogEnabled || eye.y < _OceanAir.z || range < 12 || _OceanAir.y <= 0)
        return color;

    float2 heights = max(float2(eye.y, world.y) - _OceanAir.z, 0);
    float column = .22 + .78 * exp2(-dot(heights, float2(.003, .008)));
    float2 sampleXZ = lerp(eye.xz, world.xz, .68) + _Time.y * float2(.75,.24);
    float drift = SAMPLE_TEXTURE2D_LOD(_EuropaDrifts, s_linear_repeat_sampler, EuropaDriftUV(sampleXZ), 2).a;
    float veil = 1 - exp2(-(range - 12) * .0046 * lerp(.74, 1.26, drift));
    float3 haze = _FogColor.rgb * GetCurrentExposureMultiplier() * float3(.46,.60,.70);
    return lerp(color, haze, veil * column * _OceanAir.y);
}

float3 RiftWall(float3 world, float3 normal, float3 light)
{
    float2 uv = float2(world.x + world.z * .79, world.y);
    float4 beds = SAMPLE_TEXTURE2D(_SeaRiftStrata, s_linear_repeat_sampler, uv * float2(.009, .004));
    float4 chips = SAMPLE_TEXTURE2D(_SeaRiftStrata, s_linear_repeat_sampler, uv.yx * .041 + beds.rg * .11);
    float3 n = normalize(normal + float3(chips.r - .5, beds.g - .5, chips.g - .5) * .38);
    float key = saturate(dot(n, light));
    float frost = saturate(.56 * beds.a + .28 * chips.a + .46 * beds.b);
    float3 ice = lerp(float3(.022,.075,.15), float3(.21,.41,.58), frost);
    return ice * (.38 + .52 * key + .28 * beds.g) + float3(.05,.11,.16) * chips.b;
}
#endif
